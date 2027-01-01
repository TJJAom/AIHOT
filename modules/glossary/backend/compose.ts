// 替一篇文章挑出讀者多半看不懂的名詞，詞庫還沒有的就查證並寫一句解釋。
//
// 一篇文章呼叫一次「挑詞」（industry/prompts/glossary-pick.md）；詞庫沒有的詞，各查一次維基與官網，再呼叫
// 「解釋」（glossary-explain.md）和「查核」（glossary-check.md）。解釋進共用詞庫，之後的文章直接用，所以詞庫
// 越滿花費越少。這裡只產生結果，存檔在 store.ts。模型只在 worker 的排程裡呼叫，讀者開頁只讀存好的結果。
import { z } from "zod";
import { WELL_KNOWN } from "@aihot/industry/taxonomy";
import { modelFor } from "@aihot/backend/editorial/models";
import { promptText, promptVersion } from "@aihot/backend/editorial/prompts";
import { looksZh } from "@aihot/backend/editorial/writing";
import { taiwanText } from "@aihot/backend/lib/taiwan";
import { chatJson } from "@aihot/backend/providers/llm";
import { ModelOutputError } from "@aihot/backend/providers/receipts";
import { homepage, lookUp, officialSite, siteHost, taiwanTitle, type Entry, type Homepage } from "./lookup.ts";
import { find, quoted, sentencesWith, squash } from "./text.ts";
import { KINDS, type Kind } from "../types.ts";

/** 一篇最多標幾個。 */
export const MAX_MARKS = 5;

export interface Article {
  id: string;
  title: string;
  summary: string;
  sections: Array<{ heading: string; paragraphs: string[] }>;
  /** 媒體來源的名字（官方來源是空字串）：導讀常以「某媒體報導」開頭，媒體自己不必解釋。 */
  media: string;
  /** 導讀與整理的指紋：文字變了才重做。 */
  fingerprint: string;
}

/** 詞庫裡的一個詞，除了編號。`aliases` 是文章裡出現過的寫法（小寫）。 */
export interface Draft {
  name: string;
  kind: Kind;
  gloss: string;
  aliases: string[];
  qid: string | null;
  wikiLang: "zh" | "en" | null;
  wikiTitle: string | null;
  /** 條目名稱給讀者看的寫法。 */
  wikiLabel: string | null;
  siteUrl: string | null;
  /** 解釋所根據的一段原文，給後台核對。 */
  evidence: string;
  /** auto 自動寫的；edited 人改過；hidden 不標；unclear 查不到可靠依據，暫時不標。 */
  status: "auto" | "edited" | "hidden" | "unclear";
}
export interface Term extends Draft { id: number; updatedAt: Date }

/** `note` 是「這篇裡：」後面的一句；空的表示這篇只是提到它。 */
export interface Mark { term: Term | Draft; surface: string; note: string }
export interface Annotation {
  marks: Mark[];
  /** 查了但沒有可靠依據的詞，記下來避免每篇都重查。 */
  unclear: Draft[];
  receipts: number[];
}

/** 站上其他文章提到一個詞的句子，和那些文章連到的網站（store.ts）。 */
export interface SiteEvidence { sentences: string[]; hosts: string[] }
export type EvidenceFor = (name: string, articleId: string) => Promise<SiteEvidence>;

/** 查不到依據的詞隔這麼久才再查一次。 */
const RETRY_UNCLEAR_MS = 30 * 86400_000;

/** 讀者看到的文字，一段一個：導讀，然後是整理的各段（小標不標名詞）。 */
export const passagesOf = (a: Pick<Article, "summary" | "sections">) => [a.summary, ...a.sections.flatMap((s) => s.paragraphs)].filter(Boolean);

const text = (max: number) => z.string().trim().max(max).catch("");
const kindOf = z.enum(Object.keys(KINDS) as [Kind, ...Kind[]]).catch("term");
const Picks = z.object({ terms: z.array(z.unknown()), same: z.array(z.coerce.number().int().catch(0)).catch([]) });
/** 名詞本身：去掉外面的書名號、引號，和後面括號裡的縮寫。 */
const bare = (s: string) => s.trim().replace(/^[《〈「『“"']+|[》〉」』”"']+$/g, "").replace(/^(.{2,}?)\s*[（(][^（）()]+[）)]$/, "$1").trim();
const Choice = z.object({
  text: z.string().transform(bare).pipe(z.string().min(1).max(60)), known: z.coerce.number().int().catch(0), kind: kindOf, about: text(300),
  note: z.string().trim().min(4).max(160), en: text(80), zh: text(120), site: text(120),
});
type Choice = z.infer<typeof Choice>;

const PICK_VERSION = promptVersion("glossary-pick");
const EXPLAIN_VERSION = promptVersion("glossary-explain");
const CHECK_VERSION = promptVersion("glossary-check");

/** 讀者都認得的名字，或它的某一版。 */
const wellKnown = new RegExp(`^(?:${WELL_KNOWN.map((w) => w.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")).join("|")})(?:[ -]?v?\\d[\\w.]*)?$`, "i");

const sentence = (s: string) => (/[。！？」）]$/.test(s) ? s : `${s.replace(/[.,，、；;]+$/, "")}。`);
/** 小卡在這一句前面已經寫了「這篇裡：」，不再用「文章」「這篇」開頭。 */
const noteOf = (note: string) => taiwanText(sentence(note.replace(/^(?:這篇|本篇|本文|文章|文中|原文)(?:文章)?[中裡的]?(?:指出)?[，、：]?\s*/, "")));

interface Picked { picks: Choice[]; same: number[]; receiptId: number }

async function pickTerms(article: Article, inText: readonly Term[], attemptTag?: string): Promise<Picked> {
  const known = inText.filter((t) => t.status !== "hidden").slice(0, 40);
  const hidden = inText.filter((t) => t.status === "hidden");
  const user = [
    `【標題】${article.title}`, `【導讀】${article.summary}`,
    "【內文】", ...article.sections.map((s) => [`## ${s.heading}`, ...s.paragraphs].join("\n")),
    ...(known.length ? ["【已有解釋的詞】編號｜名稱｜類型｜解釋", ...known.map((t) => `${t.id}｜${t.name}｜${KINDS[t.kind]}｜${t.gloss}`)] : []),
    ...(hidden.length ? [`【不要挑的詞】${hidden.map((t) => t.name).join("、")}`] : []),
  ].join("\n");
  const { data, receiptId } = await chatJson({
    model: await modelFor("glossary"), purpose: "glossary_pick", subject: `article:${article.id}:${article.fingerprint}`,
    promptVersion: PICK_VERSION, system: promptText("glossary-pick", { wellKnown: WELL_KNOWN.join("、") }), user, schema: Picks, temperature: 0.2, maxTokens: 4000, attemptTag,
  });
  // 一個詞格式不對，不影響其他的。
  const picks = data.terms.flatMap((t) => Choice.safeParse(t).data ?? []);
  return { picks: picks.filter((p) => !wellKnown.test(p.text) && !squash(article.media).includes(squash(p.text))), same: data.same, receiptId };
}

const Explained = z.object({
  entry: z.coerce.number().int().catch(0), fit: z.enum(["same", "series"]).catch("same"), site: text(4),
  name: text(80), kind: kindOf, gloss: text(200), quote: text(400),
});

const LETTERS = "ABCD";
const entryLine = (e: Entry) => [[...new Set([e.label, e.zh?.shown, e.en].filter(Boolean))].join("／"), e.description, e.extract].filter(Boolean).join("｜");
/** 有名字的東西，條目名稱或開頭要看得到這個名字；只在後面順帶提到的（評測的總論）不是它的條目。概念常換一個說法（諂媚、過度迎合），不這樣查。 */
const isAbout = (entry: Entry, names: string) => {
  const line = squash([entry.label, entry.zh?.title, entry.zh?.shown, entry.en, ...entry.extract.split("／").map((text) => text.slice(0, 80))].join(" "));
  return (names.match(/[\p{Script=Latin}\p{N}]{3,}|\p{Script=Han}{2,}/gu) ?? []).some((word) => line.includes(squash(word)));
};
const siteLine = (h: Homepage) => [h.host, h.title, h.description].filter(Boolean).join("｜");

const Checked = z.object({ verdict: z.enum(["ok", "fix", "drop"]).catch("ok"), entry: z.enum(["same", "other"]).catch("same"), problem: text(300), quote: text(400) });

/** 小卡全站共用，不能講到某一篇文章（「文中提到的是……」「業務內容文章未詳述」）。 */
const ABOUT_ARTICLE = /(?<![中英日論])文中(?:提|指|的是|說|稱)|本文|這篇|文章(?:未|沒有|稱|指出|提到)|報導(?:未|稱|指出|提到)/;

/** 引文至少要有這個比例真的在材料裡。 */
const QUOTED = 0.8;

/** 去掉「某某是」「它是」這種開頭：小卡的標題就是它的名字。 */
const definition = (gloss: string, names: string[]) => {
  const name = ["它", "這", ...names].find((n) => n && gloss.toLowerCase().startsWith(n.toLowerCase())) ?? "";
  const is = /^\s*(?:[（(][^（）()]*[）)])?\s*(?:是指|指的是|是|指|：|:|，)\s*/.exec(gloss.slice(name.length));
  return sentence(name && is ? gloss.slice(name.length + is[0].length) : gloss);
};

/** 查證並解釋一個詞。`draft.status` 是 unclear 時沒有可靠的解釋，原因在 `draft.evidence`。 */
async function explain(pick: Choice, article: Article, evidenceFor: EvidenceFor, attemptTag?: string): Promise<{ draft: Draft; receipts: number[] }> {
  const receipts: number[] = [];
  const unclear = (why: string) => ({
    draft: { name: pick.text, kind: pick.kind, gloss: "", aliases: [pick.text.toLowerCase()], qid: null, wikiLang: null, wikiTitle: null, wikiLabel: null, siteUrl: null, evidence: why, status: "unclear" as const },
    receipts,
  });
  const here = sentencesWith(passagesOf(article).join("\n"), pick.text, 4);
  const elsewhere = await evidenceFor(pick.text, article.id);
  const entries = await lookUp({ name: pick.text, en: pick.en, zh: pick.zh.split(/[|｜、]/).map((s) => s.trim()).filter(Boolean) });
  const sites: Homepage[] = [];
  if (["company", "org", "product", "model"].includes(pick.kind)) {
    for (const host of [...new Set([...elsewhere.hosts, siteHost(pick.site)])].filter((h): h is string => !!h).slice(0, 3)) {
      const page = await homepage(host, pick.text);
      if (page) sites.push(page);
    }
  }
  const context = [
    "【這篇文章裡的句子】", ...here.map((s) => `- ${s}`),
    ...(elsewhere.sentences.length ? ["【站上其他文章的句子】", ...elsewhere.sentences.map((s) => `- ${s}`)] : []),
  ];
  const common = { model: await modelFor("glossary"), subject: `article:${article.id}:${pick.text}`, temperature: 0.2, attemptTag };
  const write = async (review: string[] = []) => {
    const { data, receiptId } = await chatJson({
      ...common, purpose: "glossary_explain", promptVersion: EXPLAIN_VERSION, system: promptText("glossary-explain"), schema: Explained, maxTokens: 1200,
      user: [
        `【要解釋的名詞】${pick.text}（初步判斷：${KINDS[pick.kind]}）`, `在這篇文章裡指的是：${pick.about || "（沒有說明）"}`, `文章標題：${article.title}`, ...context,
        "【候選條目】", ...(entries.length ? entries.map((e, i) => `${i + 1}. ${entryLine(e)}`) : ["（沒有查到）"]),
        ...(sites.length ? ["【官網候選】", ...sites.map((h, i) => `${LETTERS[i]}. ${siteLine(h)}`)] : []), ...review,
      ].join("\n"),
    });
    receipts.push(receiptId);
    const chosen = entries[data.entry - 1];
    const entry = chosen && (data.kind === "term" || isAbout(chosen, `${pick.text} ${data.name}`)) ? chosen : null;
    const site = sites[LETTERS.indexOf(data.site.toUpperCase().slice(0, 1) || "-")] ?? null;
    return { ...data, entry, site };
  };
  type Card = Awaited<ReturnType<typeof write>>;
  // 依據只算它採用的材料，沒選的條目不能當依據。
  const materialOf = ({ entry, site }: Pick<Card, "entry" | "site">) => [...context, ...(entry ? [`【採用的條目】${entryLine(entry)}`] : []), ...(site ? [`【官網】${siteLine(site)}`] : [])].join("\n");
  try {
    let card = await write();
    if (!card.gloss) return unclear("材料不足以確定它是什麼");
    // 換一個角度只查對錯；有問題就交回去重寫一次。
    const { data: checked, receiptId } = await chatJson({
      ...common, purpose: "glossary_check", promptVersion: CHECK_VERSION, system: promptText("glossary-check"), schema: Checked, maxTokens: 700,
      user: [`【名詞】${card.name || pick.text}（${KINDS[card.kind]}）`, `【小卡上的解釋】${card.gloss}`, materialOf(card)].join("\n"),
    });
    receipts.push(receiptId);
    if (checked.verdict === "drop") return unclear("查核認為材料不足，或說的是另一個東西");
    const quotes = [checked.quote, card.quote], wrong = checked.entry === "other" ? card.entry : null;
    const problems = [checked.verdict === "fix" ? checked.problem : "", ABOUT_ARTICLE.test(card.gloss) ? "這張小卡全站共用，不能提到某一篇文章，只寫它本身是什麼。" : ""].filter(Boolean);
    if (problems.length) {
      card = await write([`【上一稿】${card.gloss}`, `【查核意見】${problems.join("")}`, "照查核意見改掉不對的地方，其他照原來的寫法。"]);
      quotes.push(card.quote);
    }
    // 條目講的是別的東西時，解釋可以留，但不連過去，也不能拿它當依據。
    const entry = card.entry === wrong ? null : card.entry, { site } = card;
    const material = materialOf({ entry, site });
    const wiki = entry?.zh ? { lang: "zh" as const, ...entry.zh } : entry?.en ? { lang: "en" as const, title: entry.en, shown: entry.en } : null;
    if (card.kind === "person" && !wiki) return unclear("人物沒有維基條目，不列");
    const gloss = taiwanText(definition(card.gloss, [pick.text, card.name]));
    if (gloss.length < 6 || gloss.length > 90 || !looksZh(gloss)) return unclear("解釋的長度或語言不對");
    if (ABOUT_ARTICLE.test(gloss)) return unclear("解釋講的是某一篇文章，不是它本身");
    const evidence = quotes.find((q) => quoted(q, material) >= QUOTED);
    if (!evidence) return unclear(`引用的依據不在材料裡：${checked.quote.slice(0, 120)}`);
    const official = wiki ? null : site?.url ?? (entry?.qid && card.fit === "same" ? await officialSite(entry.qid) : null);
    return {
      draft: {
        name: taiwanText(card.name || pick.text), kind: card.kind, gloss, aliases: [pick.text.toLowerCase()],
        // 只對到產品系列時不記編號：同系列的不同產品不是同一個詞。
        qid: entry && card.fit === "same" ? entry.qid : null, wikiLang: wiki?.lang ?? null, wikiTitle: wiki?.title ?? null,
        wikiLabel: wiki?.lang === "zh" && wiki.shown === wiki.title ? await taiwanTitle(wiki.title) : wiki?.shown ?? null,
        siteUrl: official, evidence, status: "auto",
      },
      receipts,
    };
  } catch (error) {
    if (!(error instanceof ModelOutputError)) throw error;
    if (error.receiptId !== null) receipts.push(error.receiptId);
    return unclear("模型的回覆不能用");
  }
}

/** 兩個寫法說的是同一個詞：對到同一個 Wikidata 項目，或名稱（不看括號裡的英文）與類型都相同。 */
const sameTerm = (a: Draft, b: Draft) => (!!a.qid && a.qid === b.qid) || (a.kind === b.kind && squash(bare(a.name)) === squash(bare(b.name)));

const isGroup = (t: Draft) => t.kind === "company" || t.kind === "org";

/** 這個詞在文章裡第一次出現時的寫法。 */
function surfaceOf(term: Term, passages: string[], lower: string[]): string | null {
  for (const [i, p] of lower.entries()) {
    for (const alias of term.aliases) {
      const at = find(p, alias);
      if (at >= 0) return passages[i]!.slice(at, at + alias.length);
    }
  }
  return null;
}

/** 這篇文章要標的名詞。`terms` 是目前的詞庫。 */
export async function annotate(article: Article, terms: readonly Term[], evidenceFor: EvidenceFor, attemptTag?: string): Promise<Annotation> {
  const passages = passagesOf(article);
  const lower = passages.map((p) => p.toLowerCase());
  const inText = terms.filter((t) => t.aliases.some((a) => lower.some((p) => find(p, a) >= 0)));
  const picked = await pickTerms(article, inText.filter((t) => t.status !== "unclear"), attemptTag).catch((error: unknown): Picked => {
    // 回覆不能用就當作沒有要標的：同一版文字不再重送付費請求。
    if (error instanceof ModelOutputError && error.receiptId !== null) return { picks: [], same: [], receiptId: error.receiptId };
    throw error;
  });
  const result: Annotation = { marks: [], unclear: [], receipts: [picked.receiptId] };
  const mark = (term: Term | Draft, surface: string, note: string) => {
    if (term.status === "hidden" || result.marks.length === MAX_MARKS || result.marks.some((m) => m.term === term)) return;
    result.marks.push({ term, surface, note });
  };
  const seen = new Set<string>();
  for (const pick of picked.picks) {
    if (result.marks.length === MAX_MARKS) break;
    const alias = pick.text.toLowerCase();
    // 模型給的字串必須真的在讀者看得到的段落裡；同一個寫法只算一次。
    if (seen.has(alias) || !passages.some((p) => find(p, pick.text) >= 0)) continue;
    seen.add(alias);
    const known = inText.find((t) => t.id === pick.known && t.status !== "unclear") ?? inText.find((t) => t.kind === pick.kind && t.aliases.includes(alias));
    // 模型有時把詞和後面的字連在一起（「AI 智慧體市場」）；詞庫認得的寫法就在文章裡，標那一個。
    if (known && known.status !== "unclear") { mark(known, known.aliases.includes(alias) ? pick.text : surfaceOf(known, passages, lower) ?? pick.text, noteOf(pick.note)); continue; }
    if (known && Date.now() - known.updatedAt.getTime() < RETRY_UNCLEAR_MS) continue;
    const { draft, receipts } = await explain(pick, article, evidenceFor, attemptTag);
    result.receipts.push(...receipts);
    if (draft.status === "unclear") { result.unclear.push(draft); continue; }
    const twin = [...terms, ...result.marks.map((m) => m.term)].find((t) => t.status !== "unclear" && sameTerm(t, draft));
    mark(twin ?? draft, pick.text, noteOf(pick.note));
  }
  // 詞庫已經有、模型確認是同一個意思的，也標出來（這篇只是提到，沒有「這篇裡」），公司與機構先。
  const mentioned = inText.filter((t) => picked.same.includes(t.id) && t.status !== "unclear").sort((a, b) => Number(isGroup(b)) - Number(isGroup(a)));
  for (const term of mentioned) {
    const surface = surfaceOf(term, passages, lower);
    if (surface) mark(term, surface, "");
  }
  return result;
}
