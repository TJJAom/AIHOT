// 後台的詞庫：列出、改寫與隱藏一個詞。改了所有文章一起變，不必重做任何一篇。
import { z } from "zod";
import { audit, Conflict } from "@aihot/backend/audit";
import { sql } from "@aihot/backend/db";
import { linkOf, waiting } from "./store.ts";
import { KINDS, type AdminGlossary, type AdminTerm, type Kind } from "../types.ts";

const PAGE_SIZE = 50;

interface Row {
  id: number; name: string; kind: Kind; gloss: string; aliases: string[]; wiki_lang: "zh" | "en" | null; wiki_title: string | null; wiki_label: string | null; site_url: string | null;
  evidence: string; status: AdminTerm["status"]; updated_at: Date; marks: number; latest_id: string | null; latest_title: string | null;
}

const rowOf = (r: Row): AdminTerm => ({
  id: r.id, name: r.name, kind: r.kind, gloss: r.gloss, aliases: r.aliases, link: linkOf(r), evidence: r.evidence, status: r.status,
  updatedAt: r.updated_at.toISOString(), marks: r.marks, latest: r.latest_id ? { id: r.latest_id, title: r.latest_title ?? "" } : null,
});

const terms = (where: ReturnType<typeof sql>) => sql<Row[]>`
  SELECT t.id, t.name, t.kind, t.gloss, t.aliases, t.wiki_lang, t.wiki_title, t.wiki_label, t.site_url, t.evidence, t.status, t.updated_at,
    (SELECT count(*)::int FROM glossary_marks m WHERE m.term_id = t.id) AS marks, latest.id AS latest_id, latest.title AS latest_title
  FROM glossary_terms t LEFT JOIN LATERAL (
    SELECT p.article_id AS id, p.title FROM glossary_marks m JOIN publications p ON p.article_id = m.article_id WHERE m.term_id = t.id ORDER BY p.timeline_at DESC LIMIT 1) latest ON true
  ${where}`;

export async function listTerms(f: { q?: string; status?: string; page: number }): Promise<AdminGlossary> {
  const like = f.q?.trim() ? `%${f.q.trim().replace(/[\\%_]/g, "\\$&")}%` : null;
  const status = ["auto", "edited", "hidden", "unclear"].includes(f.status ?? "") ? f.status! : null;
  const rows = await terms(sql`
    WHERE (${like}::text IS NULL OR t.name ILIKE ${like} OR t.gloss ILIKE ${like} OR EXISTS (SELECT 1 FROM unnest(t.aliases) a WHERE a ILIKE ${like}))
      AND (${status}::text IS NULL OR t.status = ${status})
    ORDER BY t.updated_at DESC, t.id DESC LIMIT ${PAGE_SIZE} OFFSET ${(f.page - 1) * PAGE_SIZE}`);
  const counts = await sql<{ status: AdminTerm["status"]; n: number }[]>`SELECT status, count(*)::int AS n FROM glossary_terms GROUP BY 1`;
  return {
    rows: rows.map(rowOf), page: f.page, waiting: (await waiting()).articles,
    counts: { auto: 0, edited: 0, hidden: 0, unclear: 0, ...Object.fromEntries(counts.map((c) => [c.status, c.n])) },
  };
}

const Update = z.object({
  name: z.string().trim().min(1).max(80).optional(), kind: z.enum(Object.keys(KINDS) as [Kind, ...Kind[]]).optional(), gloss: z.string().trim().min(1).max(200).optional(),
  url: z.url({ protocol: /^https?$/ }).nullable().optional(), hidden: z.boolean().optional(), reason: z.string().trim().min(1), version: z.string(),
});

/** 維基百科的網址記成條目，其他的當官方網站。 */
function linkFields(url: string | null) {
  const wiki = url && /^https?:\/\/(zh|en)(?:\.m)?\.wikipedia\.org\/(?:wiki|zh(?:-[a-z]+)?)\/([^?#]+)/.exec(url);
  if (!wiki) return { wiki_lang: null, wiki_title: null, wiki_label: null, site_url: url };
  const title = decodeURIComponent(wiki[2]!).replaceAll("_", " ");
  return { wiki_lang: wiki[1]!, wiki_title: title, wiki_label: title, site_url: null };
}

/** 改一個詞；沒有這個詞時是 null。 */
export async function updateTerm(id: number, input: unknown, actor: string): Promise<AdminTerm | null> {
  const change = Update.parse(input);
  await sql.begin(async (tx) => {
    const [before] = await tx<Row[]>`SELECT * FROM glossary_terms WHERE id = ${id} FOR UPDATE`;
    if (!before) return;
    if (before.updated_at.toISOString() !== change.version) throw new Conflict("這個詞在你開啟之後已經變了，請重新整理再改");
    const gloss = change.gloss ?? before.gloss;
    const status = (change.hidden ?? before.status === "hidden") ? "hidden" : gloss ? "edited" : "unclear";
    const next = { name: change.name ?? before.name, kind: change.kind ?? before.kind, gloss, status, ...(change.url === undefined || change.url === linkOf(before)?.url ? {} : linkFields(change.url)) };
    await tx`UPDATE glossary_terms SET ${tx(next)}, updated_at = now() WHERE id = ${id}`;
    const shown = ({ name, kind, gloss, status, wiki_lang, wiki_title, site_url }: Pick<Row, "name" | "kind" | "gloss" | "status" | "wiki_lang" | "wiki_title" | "site_url">) => ({ name, kind, gloss, status, wiki_lang, wiki_title, site_url });
    await audit(actor, "glossary.update", `glossary:${id}`, change.reason, shown(before), shown({ ...before, ...next } as Row), { db: tx });
  });
  const [row] = await terms(sql`WHERE t.id = ${id}`);
  return row ? rowOf(row) : null;
}
