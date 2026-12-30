// 試跑：拿真文章走一遍挑詞與解釋，只印結果、不寫詞庫也不寫標記。模型呼叫照樣記回執並算進用量上限。
// 要在 worker 停著的時候跑（docs/RTX-使用方式.md：不同時另開付費單批）。
//   node modules/glossary/scripts/trial.ts <批次名稱> <文章 id…>
import { closeDb, sql } from "@aihot/backend/db";
import { installModules } from "@aihot/backend/modules";
import { completeReceipt } from "@aihot/backend/providers/receipts";
import { annotate, type Term } from "../backend/compose.ts";
import { loadArticle, siteEvidence } from "../backend/store.ts";
import glossary from "../server.ts";

const [batch, ...ids] = process.argv.slice(2);
if (!/^[a-z0-9-]{1,40}$/.test(batch ?? "") || !ids.length) throw new Error("用法：trial.ts <批次名稱> <文章 id…>");
installModules([glossary]);
const terms: Term[] = [];
for (const id of ids) {
  const started = Date.now();
  try {
    const article = await loadArticle(id);
    if (!article) { console.log("SKIP " + id); continue; }
    const found = await annotate(article, terms, siteEvidence, `trial-${batch}`);
    for (const receipt of found.receipts) await completeReceipt(sql, receipt);
    const marks = found.marks.map((m) => {
      const fresh = !("id" in m.term);
      const term = fresh ? { ...m.term, id: terms.length + 1, updatedAt: new Date() } : m.term as Term;
      if (fresh) terms.push(term);
      if (!term.aliases.includes(m.surface.toLowerCase())) term.aliases.push(m.surface.toLowerCase());
      return { fresh, surface: m.surface, note: m.note, ...term };
    });
    for (const d of found.unclear) terms.push({ ...d, id: terms.length + 1, updatedAt: new Date() });
    console.log("ARTICLE " + JSON.stringify({ id, title: article.title, ms: Date.now() - started, marks, unclear: found.unclear.map((d) => ({ name: d.name, kind: d.kind, why: d.evidence })) }));
  } catch (error) {
    console.log("ERROR " + JSON.stringify({ id, error: String((error as Error).message).slice(0, 300) }));
  }
}
await closeDb();
process.exit(0);
