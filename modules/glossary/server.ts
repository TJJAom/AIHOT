// 名詞解釋的後端：替文章標名詞的排程、文章頁的名詞、站上提到它的文章，以及後台的詞庫。
import { defineServerModule } from "@aihot/backend/modules";
import { registerGlossary } from "./api/routes.ts";
import { markPending } from "./backend/run.ts";
import { articleTerms, waiting } from "./backend/store.ts";

const DAY = 86400_000;

export default defineServerModule({
  name: "glossary",
  models: { glossary: { label: "名詞解釋（挑出文章裡難懂的名詞，查證後寫一句解釋）", env: "GLOSSARY_MODEL", purposes: ["glossary_pick", "glossary_explain", "glossary_check"] } },
  // 重點整理在每個整 5 分做，隔兩分鐘再標名詞，新文章剛好接得上。
  schedules: [{ name: "glossary.mark", cron: "2-59/5 * * * *", when: () => process.env.MODEL_CALLS_ENABLED === "true", run: () => markPending() }],
  itemPage: async (id) => {
    const terms = await articleTerms(id);
    return terms.length ? terms : null;
  },
  http: registerGlossary,
  // 模型或維基一時不能用會自己接著做；停了一整天才需要有人看。
  followUps: async (now) => {
    if (process.env.MODEL_CALLS_ENABLED !== "true") return [];
    const { articles, last } = await waiting();
    if (!articles || !last || now - last.getTime() < DAY) return [];
    return [{ key: "glossary.stalled", level: "later", title: "名詞解釋超過一天沒有進度", detail: `${articles} 篇文章還沒標名詞；看 glossary.mark 的執行紀錄（模型額度、維基百科連線）` }];
  },
});
