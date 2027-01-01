// 查一個名詞可能是什麼：中文與英文維基百科、Wikidata，以及官方網站的首頁。這裡只列出候選，
// 是不是同一個東西由 compose.ts 的模型看上下文判斷。
//
// 維基媒體的限額（2026）：帶聯絡方式的 User-Agent 每分鐘 200 次，收到 429 要停一下。查詢一次送一個、隔開
// PAUSE_MS；被拒絕就丟 LookupError，這一輪先停，下一輪再查。搜尋排隊排滿的多半幾秒就好，先等一下再問。
import { setTimeout as sleep } from "node:timers/promises";
import * as cheerio from "cheerio";
import { SITE } from "@aihot/site";
import { config } from "@aihot/backend/config";
import { guardedFetch } from "@aihot/backend/lib/http-fetch";
import { collapseWhitespace, truncate } from "@aihot/backend/lib/text";
import { squash } from "./text.ts";

const USER_AGENT = `${SITE.crawlerName} (${config.siteUrl}/about)`;
const PAUSE_MS = 350;
/** 維基的搜尋一時排滿時的代碼。上線頭一天半，388 輪裡有 96 輪因為它提早停。 */
const BUSY = "cirrussearch-too-busy-error";
const BUSY_PAUSE_MS = 3000;

/** 維基百科或 Wikidata 暫時查不了（限流、連線失敗）。 */
export class LookupError extends Error {}

/** 一個查得到的東西。同一個東西的中、英文條目合在一起。 */
export interface Entry {
  qid: string | null;
  /** 中文條目：`title` 是網址用的原名，`shown` 是台灣正體的寫法。 */
  zh: { title: string; shown: string } | null;
  en: string | null;
  /** 名稱、簡介與開頭幾句，給模型判斷用。 */
  label: string;
  description: string;
  extract: string;
}

export interface Homepage { host: string; url: string; title: string; description: string }

type Json = Record<string, any>;
let last = 0;

async function ask(host: string, params: Record<string, string>, tries = 3): Promise<Json> {
  const wait = last + PAUSE_MS - Date.now();
  if (wait > 0) await sleep(wait);
  last = Date.now();
  let status: number, text: string;
  try {
    const res = await guardedFetch(`https://${host}/w/api.php?${new URLSearchParams({ format: "json", formatversion: "2", ...params })}`,
      { headers: { "user-agent": USER_AGENT, "accept-language": "zh-TW,zh;q=0.9,en;q=0.8" }, timeoutMs: 20_000 });
    status = res.status;
    text = res.text();
  } catch (error) {
    throw new LookupError(`${host}: ${String((error as Error).message)}`, { cause: error });
  }
  if (status !== 200) throw new LookupError(`${host}: HTTP ${status}`);
  const json = JSON.parse(text) as Json;
  if (json.error?.code === BUSY && tries > 1) {
    await sleep(BUSY_PAUSE_MS);
    return ask(host, params, tries - 1);
  }
  if (json.error) throw new LookupError(`${host}: ${json.error.code}`);
  return json;
}

interface Page { lang: "zh" | "en"; title: string; shown: string; qid: string | null; description: string; extract: string }

/** 一個語言版本裡符合的條目；消歧義頁不算。 */
async function pages(lang: "zh" | "en", what: Record<string, string>): Promise<Page[]> {
  const json = await ask(`${lang}.wikipedia.org`, {
    action: "query", redirects: "1", prop: `extracts|description|pageprops${lang === "zh" ? "|info" : ""}`,
    exintro: "1", explaintext: "1", exchars: "260", ppprop: "disambiguation|wikibase_item",
    ...(lang === "zh" ? { inprop: "varianttitles", variant: "zh-tw", converttitles: "1" } : {}), ...what,
  });
  const found = (json.query?.pages ?? []) as Json[];
  return found.filter((p) => p.ns === 0 && !p.missing && !p.invalid && p.pageprops?.disambiguation === undefined)
    .sort((a, b) => (a.index ?? 0) - (b.index ?? 0))
    .map((p) => ({
      lang, title: String(p.title), shown: String(p.varianttitles?.["zh-tw"] ?? p.title), qid: p.pageprops?.wikibase_item ?? null,
      description: String(p.description ?? ""), extract: collapseWhitespace(String(p.extract ?? "")),
    }));
}

const search = (lang: "zh" | "en", words: string) => pages(lang, { generator: "search", gsrsearch: words, gsrnamespace: "0", gsrlimit: "4" });
const named = (lang: "zh" | "en", titles: string[]) => (titles.length ? pages(lang, { titles: titles.join("|") }) : Promise.resolve([]));

/** Wikidata 上叫這個名字的項目；論文、姓氏這類不會是文章裡的名詞，不列。 */
async function items(name: string): Promise<string[]> {
  const json = await ask("www.wikidata.org", { action: "wbsearchentities", search: name, language: "en", uselang: "en", type: "item", limit: "6" });
  return ((json.search ?? []) as Json[]).filter((e) => e.description && !/\b(?:article|name|disambiguation|episode|surname)\b/i.test(e.description)).map((e) => String(e.id));
}

/** 名詞可能對到的東西，最像的在前面。`en` 是英文搜尋詞，`zh` 是中文條目可能的名字。 */
export async function lookUp(term: { name: string; en: string; zh: string[] }): Promise<Entry[]> {
  const latin = /[a-z]/i.test(term.name);
  const zhNames = [...new Set([...term.zh, term.name])].slice(0, 3);
  const found = [
    await named("zh", zhNames),
    latin ? await named("en", [term.name]) : [],
    term.en ? await search("en", term.en) : [],
    await search("zh", term.zh[0] ?? term.name),
  ];
  const qids = new Set(found.flat().flatMap((p) => p.qid ?? []));
  if (latin) for (const id of await items(term.name)) qids.add(id);

  const known = new Map<string, Json>();
  if (qids.size) {
    const json = await ask("www.wikidata.org", { action: "wbgetentities", ids: [...qids].slice(0, 40).join("|"), props: "sitelinks|labels|descriptions", sitefilter: "zhwiki|enwiki", languages: "zh-tw|zh|en" });
    for (const [id, e] of Object.entries((json.entities ?? {}) as Record<string, Json>)) known.set(id, e);
  }

  const entries = new Map<string, Entry>();
  const add = (key: string, qid: string | null, page: Page | null) => {
    const item = qid ? known.get(qid) : undefined;
    const zhTitle = item?.sitelinks?.zhwiki?.title as string | undefined;
    const entry = entries.get(key) ?? {
      qid, zh: zhTitle ? { title: zhTitle, shown: zhTitle } : null, en: item?.sitelinks?.enwiki?.title ?? null,
      label: item?.labels?.["zh-tw"]?.value ?? item?.labels?.zh?.value ?? item?.labels?.en?.value ?? page?.shown ?? "",
      description: item?.descriptions?.en?.value ?? page?.description ?? "", extract: "",
    };
    if (page?.lang === "zh") entry.zh = { title: page.title, shown: page.shown };
    if (page?.lang === "en") entry.en = page.title;
    if (page && !entry.extract.includes(page.extract)) entry.extract = [entry.extract, page.extract].filter(Boolean).join("／");
    entries.set(key, entry);
  };
  // 先列名字完全相同的，再輪流列兩種語言搜到的。
  const [zhNamed, enNamed, enFound, zhFound] = found as [Page[], Page[], Page[], Page[]];
  const turns = Array.from({ length: 4 }, (_, i) => [enFound[i], zhFound[i]]).flat().filter((p): p is Page => !!p);
  for (const p of [...zhNamed, ...enNamed, ...turns]) add(p.qid ?? `${p.lang}:${p.title}`, p.qid, p);
  for (const id of qids) if (!entries.has(id) && known.get(id)?.descriptions?.en) add(id, id, null);
  return [...entries.values()].slice(0, 12);
}

/** 中文條目名稱的台灣正體寫法。 */
export async function taiwanTitle(title: string): Promise<string> {
  const [page] = await pages("zh", { titles: title });
  return page?.shown ?? title;
}

/** Wikidata 記載的官方網站。 */
export async function officialSite(qid: string): Promise<string | null> {
  const json = await ask("www.wikidata.org", { action: "wbgetclaims", entity: qid, property: "P856" });
  const claims = (json.claims?.P856 ?? []) as Json[];
  const url = (claims.find((c) => c.rank === "preferred") ?? claims[0])?.mainsnak?.datavalue?.value;
  return typeof url === "string" && /^https?:\/\//.test(url) ? url : null;
}

/** 別人的平台不是誰的官方網站。 */
const PLATFORM = /(?:^|\.)(?:x|twitter|linkedin|youtube|youtu|facebook|instagram|threads|reddit|medium|substack|github|gitlab|huggingface|arxiv|wikipedia|techcrunch|theverge|bloomberg|reuters|nytimes|producthunt|crunchbase|notion|apple|apps|google)\.[a-z.]+$/i;

export function siteHost(value: string): string | null {
  try {
    const host = new URL(/^https?:\/\//i.test(value) ? value : `https://${value}`).hostname.toLowerCase().replace(/^www\./, "");
    return /^[a-z0-9-]+(?:\.[a-z0-9-]+)+$/.test(host) && !PLATFORM.test(host) ? host : null;
  } catch {
    return null;
  }
}

/** 官方網站首頁自己怎麼介紹；開不了、或頁面上沒有這個名字，就不算候選。 */
export async function homepage(host: string, name: string): Promise<Homepage | null> {
  try {
    const res = await guardedFetch(`https://${host}/`, { timeoutMs: 12_000, maxBytes: 1024 * 1024, truncate: true, headers: { "accept-language": "en,zh-TW;q=0.8" } });
    if (res.status !== 200) return null;
    const $ = cheerio.load(res.text());
    const title = truncate(collapseWhitespace($("title").first().text()), 120);
    const description = truncate(collapseWhitespace($('meta[name="description"]').attr("content") ?? $('meta[property="og:description"]').attr("content") ?? ""), 240);
    const known = squash([title, description, $('meta[property="og:site_name"]').attr("content") ?? "", host].join(" "));
    return known.includes(squash(name)) ? { host, url: new URL("/", res.url).toString(), title, description } : null;
  } catch {
    return null;
  }
}
