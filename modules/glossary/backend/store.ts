// 名詞的存取：哪些文章等著標、詞庫、每篇的標記，以及文章頁和後台讀的資料。
import type { FeedItemSummary } from "@aihot/contracts/site";
import { sql, type Db } from "@aihot/backend/db";
import { cachedByKey } from "@aihot/backend/lib/cache";
import { completeReceipt } from "@aihot/backend/providers/receipts";
import { ITEM_COLUMNS, ITEM_FROM, toFeedItemSummary, type ItemRow } from "@aihot/backend/publication/items";
import { listedCondition } from "@aihot/backend/publication/scope";
import { passagesOf, type Annotation, type Article, type Draft, type SiteEvidence, type Term } from "./compose.ts";
import { siteHost } from "./lookup.ts";
import { sentencesWith, squash } from "./text.ts";
import { KINDS, type ArticleTerm, type Kind } from "../types.ts";

/**
 * 可以標名詞的文章：公開，而且這一版的重點整理已經做完（沒有正文可整理的，只標導讀）。整理的版本條件和
 * publication/reading.ts 相同。指紋是讀者看到的導讀與整理，文字變了就重做，舊的標記也不再顯示。
 */
const readyFrom = () => sql`
  FROM publications p JOIN articles a ON a.id = p.article_id JOIN sources s ON s.id = p.source_id
  LEFT JOIN editorial_overrides e ON e.article_id = a.id
  LEFT JOIN article_readings r ON r.article_id = a.id AND r.input_revision = a.revision AND r.analysis_id = p.analysis_id AND r.override_version = coalesce(e.version, 0)`;
const ready = () => sql`p.eligible AND p.visibility = 'public' AND s.participation_mode = 'editorial' AND coalesce(p.summary, '') <> ''
  AND (r.article_id IS NOT NULL OR a.body_status IN ('none', 'unconfirmed'))`;
const fingerprint = () => sql`md5(p.summary || coalesce(r.sections::text, ''))`;
const pending = () => sql`${readyFrom()} LEFT JOIN glossary_articles g ON g.article_id = a.id WHERE ${ready()} AND g.fingerprint IS DISTINCT FROM ${fingerprint()}`;

export async function loadArticle(id: string, db: Db = sql): Promise<Article | null> {
  const [row] = await db<Article[]>`SELECT p.article_id AS id, p.title, p.summary, coalesce(r.sections, '[]'::jsonb) AS sections,
      CASE WHEN s.tier = 'T2' THEN s.name ELSE '' END AS media, ${fingerprint()} AS fingerprint
    ${readyFrom()} WHERE a.id = ${id} AND ${ready()}`;
  return row ?? null;
}

/** 還沒標、或文字變了的文章，新的在前面：讀者先看到的先補。超過一天的算舊文。 */
export async function pendingArticles(limit: number): Promise<Array<{ id: string; old: boolean }>> {
  return sql<{ id: string; old: boolean }[]>`SELECT p.article_id AS id, p.timeline_at < now() - interval '1 day' AS old ${pending()} ORDER BY p.timeline_at DESC, p.article_id DESC LIMIT ${limit}`;
}

/** 還有新文章等著模型整理（多半是模型額度不夠）：名詞解釋先讓，額度留給它們。 */
export async function articlesQueued(): Promise<boolean> {
  const [row] = await sql<{ queued: boolean }[]>`SELECT EXISTS (SELECT 1 FROM articles WHERE processing_state = 'new'
    AND discovered_at > now() - interval '1 day' AND created_at < now() - interval '10 minutes') AS queued`;
  return row!.queued;
}

/** 現在接得了請求的那個模型帳號，每日用量上限還剩一半以上。被拒絕的不算：預設模型停掉時每 15 分鐘會試一次，實際在用的是備援。 */
export async function halfQuotaLeft(): Promise<boolean> {
  const [row] = await sql<{ left: boolean }[]>`
    SELECT (SELECT count(*) FROM receipt_attempts WHERE service = b.service AND origin = 'live' AND started_at > now() - interval '1 day') < b.per_day / 2 AS left
    FROM budgets b WHERE b.service = (SELECT service FROM receipts WHERE service LIKE 'llm%' AND status <> 'failed' ORDER BY id DESC LIMIT 1)`;
  return row?.left ?? true;
}

/** 等著標的篇數，和最近一次標好文章的時間。 */
export async function waiting(): Promise<{ articles: number; last: Date | null }> {
  const [row] = await sql<{ articles: number; last: Date | null }[]>`SELECT count(*)::int AS articles, (SELECT max(updated_at) FROM glossary_articles) AS last ${pending()}`;
  return row!;
}

// 詞庫

interface TermRow {
  id: number; name: string; kind: Kind; gloss: string; aliases: string[]; qid: string | null;
  wiki_lang: "zh" | "en" | null; wiki_title: string | null; wiki_label: string | null; site_url: string | null; evidence: string; status: Draft["status"]; updated_at: Date;
}
const termOf = (r: TermRow): Term => ({
  id: r.id, name: r.name, kind: r.kind, gloss: r.gloss, aliases: r.aliases, qid: r.qid, wikiLang: r.wiki_lang, wikiTitle: r.wiki_title, wikiLabel: r.wiki_label,
  siteUrl: r.site_url, evidence: r.evidence, status: r.status, updatedAt: r.updated_at,
});
const TERM = sql`t.id, t.name, t.kind, t.gloss, t.aliases, t.qid, t.wiki_lang, t.wiki_title, t.wiki_label, t.site_url, t.evidence, t.status, t.updated_at`;

export async function loadTerms(): Promise<Term[]> {
  return (await sql<TermRow[]>`SELECT ${TERM} FROM glossary_terms t ORDER BY t.id`).map(termOf);
}

/**
 * 存一篇的標記和新詞，並結清回執。讀的這段時間文章改了版就不存（stale），下一輪照新的文字重做。
 */
export async function save(article: Article, found: Annotation): Promise<"written" | "stale"> {
  return sql.begin(async (tx) => {
    await tx`SELECT id FROM articles WHERE id = ${article.id} FOR UPDATE`;
    for (const id of found.receipts) await completeReceipt(tx, id);
    if ((await loadArticle(article.id, tx))?.fingerprint !== article.fingerprint) return "stale" as const;
    const insert = async (d: Draft) => {
      const [row] = await tx<{ id: number }[]>`
        INSERT INTO glossary_terms (name, kind, gloss, aliases, qid, wiki_lang, wiki_title, wiki_label, site_url, evidence, status)
        VALUES (${d.name}, ${d.kind}, ${d.gloss}, ${d.aliases}, ${d.qid}, ${d.wikiLang}, ${d.wikiTitle}, ${d.wikiLabel}, ${d.siteUrl}, ${d.evidence}, ${d.status}) RETURNING id`;
      return row!.id;
    };
    for (const d of found.unclear) {
      const again = await tx`UPDATE glossary_terms SET evidence = ${d.evidence}, updated_at = now() WHERE status = 'unclear' AND kind = ${d.kind} AND aliases && ${d.aliases}`;
      if (!again.count) await insert(d);
    }
    await tx`INSERT INTO glossary_articles (article_id, fingerprint) VALUES (${article.id}, ${article.fingerprint})
      ON CONFLICT (article_id) DO UPDATE SET fingerprint = EXCLUDED.fingerprint, updated_at = now()`;
    await tx`DELETE FROM glossary_marks WHERE article_id = ${article.id}`;
    for (const [position, m] of found.marks.entries()) {
      const id = "id" in m.term ? m.term.id : await insert(m.term);
      const alias = m.surface.toLowerCase();
      await tx`UPDATE glossary_terms SET aliases = array_append(aliases, ${alias}) WHERE id = ${id} AND NOT (${alias} = ANY (aliases))`;
      await tx`INSERT INTO glossary_marks (article_id, term_id, surface, note, position) VALUES (${article.id}, ${id}, ${m.surface}, ${m.note}, ${position})`;
    }
    return "written" as const;
  });
}

// 解釋一個詞的依據：站上文章怎麼提到它

const likeEscape = (s: string) => s.replace(/[\\%_]/g, "\\$&");

/** 正文裡以這個名字為文字的連結，指向它自己網站的那些網域。 */
export function linkedHosts(html: string, name: string): string[] {
  const want = squash(name);
  const out: string[] = [];
  for (const [, href, label] of html.matchAll(/<a\b[^>]*\bhref="(https?:[^"]+)"[^>]*>([\s\S]{1,200}?)<\/a>/gi)) {
    if (squash(label!.replace(/<[^>]+>/g, "")) !== want) continue;
    const host = siteHost(href!);
    if (host && (new URL(href!).pathname === "/" || squash(host).includes(want))) out.push(host);
  }
  return out;
}

/** 其他文章裡提到這個名字的句子（整理過的中文與原文各取一些），以及文章連到的官方網站。 */
export async function siteEvidence(name: string, articleId: string): Promise<SiteEvidence> {
  const like = `%${likeEscape(name.toLowerCase())}%`;
  const rows = await sql<(Omit<Article, "fingerprint" | "media"> & { body_text: string | null; body_html: string | null })[]>`
    SELECT p.article_id AS id, p.title, coalesce(p.summary, '') AS summary, coalesce(r.sections, '[]'::jsonb) AS sections, a.body_text, a.body_html
    FROM publications p JOIN articles a ON a.id = p.article_id LEFT JOIN article_readings r ON r.article_id = p.article_id
    WHERE p.article_id = ${articleId} OR (${listedCondition(new Date())} AND (p.search_text LIKE ${like} OR r.sections::text ILIKE ${like}))
    ORDER BY p.article_id = ${articleId} DESC, p.timeline_at DESC LIMIT 14`;
  const sentences: string[] = [];
  for (const row of rows) {
    const own = row.id === articleId;
    // 原文常在第一次提到公司時順手介紹一句，整理時會被省掉。
    if (row.body_text) sentences.push(...sentencesWith(row.body_text, name, own ? 3 : 1).map((s) => `（原文）${s}`));
    if (!own) sentences.push(...sentencesWith([row.title, ...passagesOf(row)].join("\n"), name, 1));
  }
  const hosts = rows.flatMap((row) => linkedHosts(row.body_html ?? "", name));
  return { sentences: [...new Set(sentences)].slice(0, 10), hosts: [...new Set(hosts)] };
}

// 文章頁

/** 在 search_text（標題、導讀，已轉小寫）裡單獨出現任一種寫法；規則同 text.ts 的 find。 */
const pattern = (aliases: string[]) => aliases.map((a) => {
  const body = a.replace(/[\\^$.*+?()[\]{}|]/g, "\\$&");
  return `${/^[a-z0-9]/.test(a) ? "(^|[^a-z0-9])" : ""}${body}${/[a-z0-9]$/.test(a) ? "([^a-z0-9]|$)" : ""}`;
}).join("|");

/** 站上標題或導讀提到這個詞的文章數；每個詞十分鐘內共用一次查詢。 */
const articleCount = cachedByKey((t: Pick<TermRow, "id" | "aliases">) => `${t.id}:${t.aliases.length}`, async (t) => {
  const [row] = await sql<{ n: number }[]>`SELECT count(*)::int AS n FROM publications p WHERE ${listedCondition(new Date())} AND p.search_text ~ ${pattern(t.aliases)}`;
  return row!.n;
}, { freshMs: 600_000, maxStaleMs: 3600_000, maxKeys: 5000 });

export function linkOf(t: Pick<TermRow, "wiki_lang" | "wiki_title" | "wiki_label" | "site_url">): ArticleTerm["link"] {
  if (t.wiki_lang && t.wiki_title) {
    const path = encodeURIComponent(t.wiki_title.replaceAll(" ", "_")), detail = t.wiki_label ?? t.wiki_title;
    return t.wiki_lang === "zh"
      ? { type: "wiki", label: "維基百科", detail, url: `https://zh.wikipedia.org/zh-tw/${path}` }
      : { type: "wiki", label: "維基百科（英文）", detail, url: `https://en.wikipedia.org/wiki/${path}` };
  }
  return t.site_url ? { type: "site", label: "官方網站", detail: new URL(t.site_url).hostname.replace(/^www\./, ""), url: t.site_url } : null;
}

/** 一篇文章的名詞，照重要的順序。文章改版後、重新標好以前是空的。 */
export async function articleTerms(articleId: string): Promise<ArticleTerm[]> {
  const rows = await sql<(TermRow & { surface: string; note: string })[]>`
    SELECT ${TERM}, m.surface, m.note ${readyFrom()}
    JOIN glossary_articles g ON g.article_id = a.id JOIN glossary_marks m ON m.article_id = a.id JOIN glossary_terms t ON t.id = m.term_id
    WHERE a.id = ${articleId} AND ${ready()} AND g.fingerprint = ${fingerprint()} AND t.status IN ('auto', 'edited') ORDER BY m.position`;
  return Promise.all(rows.map(async (t) => ({
    id: t.id, surface: t.surface, name: t.name, kind: t.kind, kindLabel: KINDS[t.kind], gloss: t.gloss, note: t.note, link: linkOf(t), articles: await articleCount(t),
  })));
}

export const TERM_PAGE_SIZE = 40;
export interface TermArticles { id: number; name: string; items: FeedItemSummary[]; page: number; pageCount: number; total: number }

/** 站上提到一個詞的文章，新的在前面；沒有這個詞或已經隱藏時是 null。 */
export async function termArticles(id: number, page: number, now = new Date()): Promise<TermArticles | null> {
  const [term] = await sql<TermRow[]>`SELECT ${TERM} FROM glossary_terms t WHERE t.id = ${id} AND t.status IN ('auto', 'edited')`;
  if (!term) return null;
  const matching = sql`${listedCondition(now)} AND p.search_text ~ ${pattern(term.aliases)}`;
  const [{ total }] = await sql<[{ total: number }]>`SELECT count(*)::int AS total FROM publications p WHERE ${matching}`;
  const rows = await sql<ItemRow[]>`
    WITH page AS (SELECT p.article_id FROM publications p WHERE ${matching}
      ORDER BY p.timeline_at DESC, p.article_id DESC LIMIT ${TERM_PAGE_SIZE} OFFSET ${(page - 1) * TERM_PAGE_SIZE})
    SELECT ${ITEM_COLUMNS} ${ITEM_FROM} WHERE p.article_id IN (SELECT article_id FROM page) ORDER BY p.timeline_at DESC, p.article_id DESC`;
  return { id: term.id, name: term.name, items: rows.map(toFeedItemSummary), page, pageCount: Math.max(1, Math.ceil(total / TERM_PAGE_SIZE)), total };
}
