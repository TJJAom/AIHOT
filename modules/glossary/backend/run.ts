// 排程的一輪：替等著的文章標名詞，一次一篇，標好就存。
import { shutdownSignal } from "@aihot/backend/lib/shutdown";
import { failureKind, quotaSpent } from "@aihot/backend/providers/receipts";
import { annotate } from "./compose.ts";
import { LookupError } from "./lookup.ts";
import { articlesQueued, halfQuotaLeft, loadArticle, loadTerms, pendingArticles, save, siteEvidence } from "./store.ts";

/** 一輪最多做這麼久就收工，下一輪再從最新的文章做起。 */
const ROUND_MS = 4 * 60_000;
/** 一輪最多補幾篇舊文。補舊文和新文章的整理共用同一個帳號的每日用量上限，慢慢補，而且用到一半就停，另一半留給新文章。 */
const OLD_PER_ROUND = 3;

/** 模型或維基現在不能用，換一篇也一樣。結果不明的付費請求剛發生時帶著原因（cause），之前留下的沒有。 */
const unavailable = (error: unknown) => error instanceof LookupError || quotaSpent(error) || ["off", "budget", "busy", "outage"].includes(failureKind(error))
  || (failureKind(error) === "unknown" && !!(error as Error).cause);

/**
 * 模型或維基暫時不能用時這一輪先停（`stopped`），文章照常公開，只是還沒有名詞；下一輪再接著做。
 * 個別文章的錯誤不影響其他文章，最後一起丟出來，留在執行紀錄裡。
 */
export async function markPending(limit = 40): Promise<{ marked: number; terms: number; stopped?: string }> {
  if (await articlesQueued()) return { marked: 0, terms: 0, stopped: "還有新文章等著整理，名詞解釋先讓" };
  const until = Date.now() + ROUND_MS;
  let marked = 0, added = 0, olds = 0;
  const errors: Error[] = [];
  for (const { id, old } of await pendingArticles(limit)) {
    if (Date.now() > until || shutdownSignal.signal.aborted || (old && (++olds > OLD_PER_ROUND || !(await halfQuotaLeft())))) break;
    try {
      const article = await loadArticle(id);
      if (!article) continue;
      const found = await annotate(article, await loadTerms(), siteEvidence);
      if ((await save(article, found)) === "stale") continue;
      marked += 1;
      added += found.marks.filter((m) => !("id" in m.term)).length;
    } catch (error) {
      if (shutdownSignal.signal.aborted) break;
      if (unavailable(error)) return { marked, terms: added, stopped: String((error as Error).message).slice(0, 200) };
      // 先前結果不明的付費請求，等 ops.recover 放行再做這一篇。
      if (failureKind(error) === "unknown") continue;
      errors.push(new Error(`${id}: ${String(error).slice(0, 300)}`, { cause: error }));
    }
  }
  if (errors.length) throw new AggregateError(errors, `名詞解釋 ${errors.length} 篇失敗，其餘 ${marked} 篇已標好。${errors.map((e) => e.message).join("；")}`);
  return { marked, terms: added };
}
