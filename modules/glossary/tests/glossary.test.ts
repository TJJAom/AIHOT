// 名詞解釋：挑詞、查證、共用詞庫，到讀者看到的名詞。模型是本機替身，維基百科與官網由 MockAgent 回答。
import { createHmac } from "node:crypto";
import { once } from "node:events";
import http from "node:http";
import { stub, tag, Reply } from "../../../tests/setup.ts";
import assert from "node:assert/strict";
import { after, test } from "node:test";
import { MockAgent, getGlobalDispatcher, setGlobalDispatcher } from "undici";
import { SERVER_MODULES } from "@aihot/site/modules/server";
import { overrideFields, setVisibility } from "@aihot/backend/admin/content";
import { config } from "@aihot/backend/config";
import { upsertMaterial } from "@aihot/backend/content/materials";
import { closeDb, sql } from "@aihot/backend/db";
import { stopBoss } from "@aihot/backend/jobs/queue";
import { sha256 } from "@aihot/backend/lib/ids";
import { installModules } from "@aihot/backend/modules";
import { publishArticle } from "@aihot/backend/publication/publish";
import { buildApp } from "../../../apps/api/src/app.ts";
import { markPending } from "../backend/run.ts";
import { find, quoted } from "../backend/text.ts";
import type { AdminGlossary, AdminTerm, ArticleTerm } from "../types.ts";

installModules(SERVER_MODULES);

// 模型：三個步驟各有一份答案，依提示詞分辨。

type Answer = (user: string) => unknown;
const model: { pick: Answer; explain: Answer; check: Answer } = { pick: () => ({ terms: [], same: [] }), explain: () => ({}), check: () => ({}) };
const calls: Array<{ step: keyof typeof model; user: string }> = [];
let refuse: Reply | null = null;
const provider = await stub((_hit, req) => {
  if (refuse) return refuse;
  const { messages } = JSON.parse(req.body) as { messages: Array<{ role: string; content: string }> };
  const system = messages.find((m) => m.role === "system")!.content, user = messages.find((m) => m.role === "user")!.content;
  const step = system.includes("查核編輯") ? "check" : system.includes("寫小卡片上的解釋") ? "explain" : "pick";
  calls.push({ step, user });
  return { choices: [{ message: { content: JSON.stringify(model[step](user)) } }], usage: { prompt_tokens: 10, completion_tokens: 10 } };
});
process.env.GLOSSARY_MODEL = "default";
process.env.LLM_BASE_URL = `${provider.url}/v1`;
process.env.LLM_API_KEY = "test-key";
process.env.LLM_MODEL = "local-glossary-stub";

// 維基：一份小資料，照查詢參數回答。

/** `tw` 是中文條目名稱的台灣正體寫法。 */
interface Topic { qid: string; zh?: string; tw?: string; en?: string; label: string; description: string; zhText?: string; enText?: string; site?: string }
const TOPICS: Topic[] = [
  { qid: "Q1", zh: "困惑度 (信息论)", tw: "困惑度 (資訊理論)", en: "Perplexity", label: "困惑度", description: "concept in information theory", zhText: "困惑度是度量概率分布或模型好壞的一種方法。", enText: "Perplexity is a measurement of uncertainty." },
  { qid: "Q2", zh: "Perplexity AI", en: "Perplexity AI", label: "Perplexity AI", description: "American software company", zhText: "Perplexity AI是一家提供AI搜尋引擎的美國公司。" },
  { qid: "Q3", label: "Etched", description: "American semiconductor company", site: "https://www.etched.example/" },
];
let wikiStatus = 200;
/** 接下來這麼多次查詢回「搜尋太忙」。 */
let wikiBusy = 0;
let lookups = 0;
function wiki(host: string, q: URLSearchParams): unknown {
  if (host === "www.wikidata.org") {
    const [topic] = TOPICS.filter((t) => t.qid === q.get("entity"));
    if (q.get("action") === "wbsearchentities") return { search: TOPICS.filter((t) => t.label.toLowerCase().startsWith(q.get("search")!.toLowerCase())).map((t) => ({ id: t.qid, description: t.description })) };
    if (q.get("action") === "wbgetclaims") return { claims: topic?.site ? { P856: [{ rank: "normal", mainsnak: { datavalue: { value: topic.site } } }] } : {} };
    return { entities: Object.fromEntries(q.get("ids")!.split("|").flatMap((id) => TOPICS.filter((t) => t.qid === id)).map((t) => [t.qid, {
      labels: { en: { value: t.label } }, descriptions: { en: { value: t.description } }, sitelinks: { ...(t.zh ? { zhwiki: { title: t.zh } } : {}), ...(t.en ? { enwiki: { title: t.en } } : {}) } }])) };
  }
  const lang = host.startsWith("zh") ? "zh" : "en";
  const wanted = (q.get("titles") ?? q.get("gsrsearch") ?? "").toLowerCase().split("|");
  return { query: { pages: TOPICS.filter((t) => t[lang] && wanted.some((w) => t[lang]!.toLowerCase().includes(w))).map((t, index) => ({
    ns: 0, index, title: t[lang], description: t.description, extract: lang === "zh" ? t.zhText : t.enText, pageprops: { wikibase_item: t.qid }, ...(lang === "zh" ? { varianttitles: { "zh-tw": t.tw ?? t.zh } } : {}) })) } };
}
const previous = getGlobalDispatcher();
const network = new MockAgent();
network.disableNetConnect();
network.enableNetConnect(/^(127\.0\.0\.1|localhost):/);
for (const host of ["zh.wikipedia.org", "en.wikipedia.org", "www.wikidata.org"]) {
  network.get(`https://${host}`).intercept({ path: () => true }).reply(({ path }) => {
    lookups += 1;
    if (wikiBusy) { wikiBusy -= 1; return { statusCode: 200, data: JSON.stringify({ error: { code: "cirrussearch-too-busy-error" } }) }; }
    return { statusCode: wikiStatus, data: JSON.stringify(wiki(host, new URL(path, `https://${host}`).searchParams)) };
  }).persist();
}
setGlobalDispatcher(network);
config.allowPrivateNetworkFetch = true;

const app = await buildApp();
after(async () => { setGlobalDispatcher(previous); await network.close(); await app.close(); await provider.close(); await stopBoss(); await closeDb(); });

// 文章與答案

const source = `glossary-${tag()}`;
async function article(suffix: string, summary: string, paragraph: string) {
  await sql`INSERT INTO sources (id, name, kind, tier, participation_mode, site_fulltext, syndicate_fulltext, next_fetch_at) VALUES (${source}, '測試媒體', 'rss', 'T2', 'editorial', false, false, '2100-01-01') ON CONFLICT DO NOTHING`;
  const { articleId } = await upsertMaterial({ sourceId: source, url: `https://example.org/${source}/${suffix}`, title: suffix, bodyText: "Full text.", bodyHtml: "<p>Full text.</p>", bodyStatus: "ok", via: "test", publishedAt: new Date() });
  const [analysis] = await sql`INSERT INTO analyses (article_id, input_revision, origin, relevance, title_zh, summary_zh, score, selected) VALUES (${articleId}, 1, 'rule', 'pass', ${`標題 ${suffix}`}, ${summary}, 90, true) RETURNING id`;
  await sql`UPDATE articles SET grouping_status = 'complete' WHERE id = ${articleId}`;
  await publishArticle(articleId);
  await sql`INSERT INTO article_readings (article_id, input_revision, analysis_id, override_version, input_hash, prompt_version, sections)
    VALUES (${articleId}, 1, ${analysis!.id}, 0, 'fixture', 'fixture', ${sql.json([{ heading: "重點", paragraphs: [paragraph] }])})`;
  return articleId;
}
const pick = (text: string, kind: string, more: Record<string, unknown> = {}) => ({ text, known: 0, kind, about: "", note: `${text} 在這篇文章裡的角色`, en: text, zh: "", site: "", ...more });
/** 解釋的答案：從候選裡選含有 `choose` 的那一條，引用 `quote`。 */
const explained = (choose: string, answer: Record<string, unknown>): Answer => (user) => ({
  entry: Number(/^(\d+)\. .*$/m.exec(user.split("\n").find((l) => /^\d+\. /.test(l) && l.includes(choose)) ?? "")?.[1] ?? 0), fit: "same", site: "", ...answer,
});
async function terms(id: string): Promise<ArticleTerm[] | undefined> {
  const page = await app.inject({ url: `/api/site/items/${id}` });
  assert.equal(page.statusCode, 200);
  return page.json().modules.glossary;
}
const steps = () => calls.splice(0).map((c) => c.step).sort();

test("挑出的名詞查證後才標：同名的不會認錯，讀者都認得的、文章裡沒有的不標", async () => {
  const id = await article("metric", "研究者認為 perplexity 不能代表 OpenAI 模型的能力。", "Etched 用自家晶片重做了同一個測試，perplexity 沒有變。");
  model.pick = () => ({ terms: [pick("perplexity", "term", { zh: "困惑度" }), pick("Etched", "company"), pick("OpenAI", "company"), pick("沒有出現的詞", "term")], same: [] });
  model.explain = (user) => (user.includes("【要解釋的名詞】Etched")
    ? explained("Etched", { name: "Etched", kind: "company", gloss: "Etched 是設計 AI 專用晶片的美國公司", quote: "American semiconductor company" })
    : explained("困惑度", { name: "困惑度（perplexity）", kind: "term", gloss: "衡量模型猜下一個字有多準的分數。", quote: "困惑度是度量概率分布或模型好壞的一種方法" }))(user);
  model.check = (user) => ({ verdict: "ok", problem: "", quote: user.includes("【名詞】Etched") ? "American semiconductor company" : "困惑度是度量概率分布或模型好壞的一種方法" });
  assert.deepEqual(await markPending(), { marked: 1, terms: 2 });
  const found = (await terms(id))!;
  assert.deepEqual(found.map(({ surface, name, kindLabel, gloss, note, link, articles }) => ({ surface, name, kindLabel, gloss, note, link, articles })), [
    { surface: "perplexity", name: "困惑度（perplexity）", kindLabel: "術語", gloss: "衡量模型猜下一個字有多準的分數。", note: "perplexity 在這篇文章裡的角色。", articles: 1,
      link: { type: "wiki", label: "維基百科", detail: "困惑度 (資訊理論)", url: `https://zh.wikipedia.org/zh-tw/${encodeURIComponent("困惑度_(信息论)")}` } },
    { surface: "Etched", name: "Etched", kindLabel: "公司", gloss: "設計 AI 專用晶片的美國公司。", note: "Etched 在這篇文章裡的角色。", articles: 0,
      link: { type: "site", label: "官方網站", detail: "etched.example", url: "https://www.etched.example/" } },
  ]);
  assert.deepEqual(steps(), ["check", "check", "explain", "explain", "pick"]);
});

test("解釋過的詞整站共用：下一篇只挑詞，不再查證；同一個寫法的另一個意思另外解釋", async () => {
  const [metric] = await sql`SELECT id FROM glossary_terms WHERE name LIKE '困惑度%'`;
  const same = await article("metric-again", "新模型的 perplexity 又降低了。", "研究者用 perplexity 比較了兩個版本。");
  model.pick = (user) => {
    assert.match(user, new RegExp(`${metric!.id}｜困惑度（perplexity）｜術語｜`));
    return { terms: [pick("perplexity", "term", { known: metric!.id, note: "這篇用它比較兩個版本" })], same: [] };
  };
  const before = lookups;
  await markPending();
  assert.equal(lookups, before);
  assert.deepEqual(steps(), ["pick"]);
  // 小卡前面已經有「這篇裡：」，開頭不再重複。
  assert.equal((await terms(same))![0]!.note, "用它比較兩個版本。");

  const company = await article("company", "Perplexity 推出新的瀏覽器。", "Perplexity 說會先開放給付費用戶。");
  model.pick = () => ({ terms: [pick("Perplexity", "company")], same: [] });
  model.explain = explained("Perplexity AI", { name: "Perplexity", kind: "company", gloss: "提供 AI 搜尋引擎的美國公司。", quote: "一家提供AI搜尋引擎的美國公司" });
  model.check = () => ({ verdict: "ok", problem: "", quote: "一家提供AI搜尋引擎的美國公司" });
  await markPending();
  assert.deepEqual((await terms(company))!.map((t) => [t.name, t.link!.detail]), [["Perplexity", "Perplexity AI"]]);

  // 換一個寫法、名稱少了括號裡的英文，還是同一個詞。
  const zh = await article("metric-zh", "這次困惑度又降低了。", "全文只寫中文。");
  model.pick = () => ({ terms: [pick("困惑度", "term")], same: [] });
  model.explain = () => ({ entry: 0, fit: "same", site: "", name: "困惑度", kind: "term", gloss: "衡量模型猜得準不準的分數。", quote: "這次困惑度又降低了" });
  model.check = () => ({ verdict: "ok", problem: "", quote: "這次困惑度又降低了" });
  await markPending();
  assert.equal((await terms(zh))![0]!.id, Number(metric!.id));

  const listed = (await app.inject({ url: `/api/glossary/terms/${metric!.id}/items` })).json();
  assert.equal(listed.name, "困惑度（perplexity）");
  assert.ok(listed.items.some((i: { id: string }) => i.id === same));
  assert.equal((await app.inject({ url: "/api/glossary/terms/999999/items" })).statusCode, 404);
  calls.length = 0;
});

test("寫不出依據的解釋不採用，也不會每篇重查；查核挑出問題就重寫一次，認不出是什麼就不標，條目講的是別的東西就不連過去", async () => {
  const id = await article("evidence", "Fable 與 Voyager 都參加了測試，Helium 也在名單上。", "三個模型的分數都沒有公開。");
  model.pick = () => ({ terms: [pick("Fable", "model"), pick("Voyager", "model"), pick("Helium", "model")], same: [] });
  model.explain = (user) => ({ entry: 0, fit: "same", site: "", name: "", kind: "model", gloss: user.includes("【查核意見】參加測試不是它的用途") ? "一家公司開發的 AI 模型。" : "用來參加測試的 AI 模型。", quote: "這句話不在任何材料裡，完全是模型自己編出來的內容" });
  model.check = (user) => (user.includes("【名詞】Fable") ? { verdict: "ok", problem: "", quote: "同樣是編造的句子，材料裡從來沒有出現過這些字" }
    : user.includes("【名詞】Voyager") ? { verdict: "drop", problem: "", quote: "" } : { verdict: "fix", problem: "參加測試不是它的用途", quote: "Helium 也在名單上" });
  await markPending();
  assert.deepEqual((await terms(id))!.map((t) => [t.surface, t.gloss, t.link]), [["Helium", "一家公司開發的 AI 模型。", null]]);
  calls.length = 0;
  await article("evidence-again", "Fable 這次也沒有公開分數。", "主辦方說會再補上。");
  model.pick = () => ({ terms: [pick("Fable", "model")], same: [] });
  await markPending();
  assert.deepEqual(steps(), ["pick"]);
  const other = await article("other-entry", "推理的成本比訓練低。", "模型在推理時才會回答問題。");
  model.pick = () => ({ terms: [pick("推理", "term", { zh: "困惑度" })], same: [] });
  model.explain = explained("困惑度", { name: "推理（inference）", kind: "term", gloss: "模型學會之後，產生回答的過程。", quote: "模型在推理時才會回答問題" });
  model.check = () => ({ verdict: "ok", entry: "other", problem: "", quote: "困惑度是度量概率分布或模型好壞的一種方法" });
  await markPending();
  assert.deepEqual((await terms(other))!.map((t) => [t.surface, t.link]), [["推理", null]]);
  calls.length = 0;
  // 小卡全站共用：講到某一篇文章的，就算查核說沒問題也重寫。
  const shared = await article("shared", "Orbit 這次拿下第一。", "Orbit 由一間新公司開發。");
  model.pick = () => ({ terms: [pick("Orbit", "model")], same: [] });
  model.explain = (user) => ({ entry: 0, fit: "same", site: "", name: "", kind: "model", gloss: `一間新公司開發的 AI 模型${user.includes("【查核意見】這張小卡全站共用") ? "" : "，用途文章未詳述"}。`, quote: "Orbit 由一間新公司開發" });
  model.check = () => ({ verdict: "ok", problem: "", quote: "Orbit 由一間新公司開發" });
  await markPending();
  assert.deepEqual((await terms(shared))!.map((t) => t.gloss), ["一間新公司開發的 AI 模型。"]);
  calls.length = 0;
  // 挑詞的回覆不能用：這一版當作沒有要標的，不重送。
  const broken = await article("broken", "Etched 又出現一次。", "這篇的回覆壞掉了。");
  model.pick = () => "不是清單";
  assert.equal((await markPending()).marked, 1);
  assert.equal((await markPending()).marked, 0);
  assert.equal(await terms(broken), undefined);
  assert.deepEqual(steps(), ["pick"]);
});

test("模型或維基停掉時文章照常公開，恢復後接著標；結果不明的那一篇先等，不擋其他文章", async () => {
  model.pick = () => ({ terms: [pick("Etched", "company"), pick("Transformer", "term")], same: [] });
  model.explain = explained("Etched", { name: "Transformer", kind: "term", gloss: "", quote: "" });
  const id = await article("outage", "Etched 把 Transformer 做進晶片。", "晶片只能跑 Transformer。");
  refuse = new Reply(429, { error: { message: "slow down" } });
  assert.ok((await markPending()).stopped);
  refuse = null;
  assert.equal(await terms(id), undefined);
  wikiStatus = 429;
  assert.match((await markPending()).stopped!, /429/);
  wikiStatus = 200;
  assert.equal(await terms(id), undefined);
  // 維基的搜尋只是一時排滿：等一下再問，這一輪不必停。
  wikiBusy = 1;
  assert.deepEqual(await markPending().then(({ marked, stopped }) => ({ marked, stopped })), { marked: 1, stopped: undefined });
  assert.equal(wikiBusy, 0);
  assert.deepEqual((await terms(id))!.map((t) => t.surface), ["Etched"]);

  const unsure = await article("unsure", "Etched 的這篇在送出後斷線。", "模型可能已經收到，也可能沒有。");
  const cut = http.createServer((req) => req.socket.destroy()).listen(0, "127.0.0.1");
  await once(cut, "listening");
  process.env.LLM_BASE_URL = `http://127.0.0.1:${(cut.address() as { port: number }).port}/v1`;
  assert.ok((await markPending()).stopped);
  process.env.LLM_BASE_URL = `${provider.url}/v1`;
  cut.close();
  const next = await article("next", "Etched 的下一篇。", "照常處理。");
  assert.equal((await markPending()).marked, 1);
  assert.equal((await terms(next))!.length, 1);
  assert.equal(await terms(unsure), undefined);
  calls.length = 0;
});

test("補舊文只用每日用量的一半，新文章照常標", async () => {
  model.pick = () => ({ terms: [pick("Etched", "company")], same: [] });
  const old = await article("old", "Etched 的舊文章。", "三天前的事。");
  await sql`UPDATE publications SET timeline_at = now() - interval '3 days' WHERE article_id = ${old}`;
  const fresh = await article("fresh", "Etched 的新文章。", "今天的事。");
  const [limit] = await sql<{ per_day: number }[]>`SELECT per_day FROM budgets WHERE service = 'llm'`;
  await sql`UPDATE budgets SET per_day = 2 * (SELECT count(*) FROM receipt_attempts WHERE service = 'llm') WHERE service = 'llm'`;
  assert.equal((await markPending()).marked, 1);
  assert.equal((await terms(fresh))!.length, 1);
  assert.equal(await terms(old), undefined);
  await sql`UPDATE budgets SET per_day = ${limit!.per_day} WHERE service = 'llm'`;
  await markPending();
  assert.equal((await terms(old))!.length, 1);
  calls.length = 0;
});

test("還有新文章等著整理時，名詞解釋整輪先讓", async () => {
  model.pick = () => ({ terms: [pick("Etched", "company")], same: [] });
  const id = await article("yields", "Etched 的這篇先等。", "額度留給新文章。");
  const waiting = await article("queued", "Etched 還在排隊。", "還沒整理。");
  await sql`UPDATE articles SET processing_state = 'new', discovered_at = now() - interval '1 hour', created_at = now() - interval '1 hour' WHERE id = ${waiting}`;
  calls.length = 0;
  assert.match((await markPending()).stopped!, /新文章/);
  assert.equal(calls.length, 0);
  await sql`UPDATE articles SET processing_state = 'analyzed' WHERE id = ${waiting}`;
  await markPending();
  assert.equal((await terms(id))!.length, 1);
  calls.length = 0;
});

test("預設模型被拒絕、由備援接手時，補舊文看的是備援的用量", async () => {
  model.pick = () => ({ terms: [pick("Etched", "company")], same: [] });
  const old = await article("old-backup", "Etched 的另一篇舊文章。", "三天前的事。");
  await sql`UPDATE publications SET timeline_at = now() - interval '3 days' WHERE article_id = ${old}`;
  const [budget] = await sql<{ service: string }[]>`INSERT INTO budgets (service, per_minute, per_hour, per_day, note) VALUES ('llm-backup', 0, 0, 0, '') ON CONFLICT (service) DO UPDATE SET per_day = 0 RETURNING service`;
  assert.ok(budget);
  await sql`INSERT INTO receipts (logical_key, service, purpose, status) VALUES ('t-backup', 'llm-backup', 'glossary_pick', 'completed'), ('t-refused', 'llm', 'prefilter_article', 'failed')`;
  await markPending();
  assert.equal(await terms(old), undefined);
  await sql`DELETE FROM receipts WHERE logical_key IN ('t-backup', 't-refused')`;
  await markPending();
  assert.equal((await terms(old))!.length, 1);
  calls.length = 0;
});

test("文章改了字，舊的標記先收起來，下一輪照新的文字重標；撤回或只給摘要的文章不給名詞", async () => {
  const id = await article("revised", "Etched 發表新晶片。", "Etched 沒有公布價格。");
  model.pick = () => ({ terms: [pick("Etched", "company")], same: [] });
  await markPending();
  assert.equal((await terms(id))!.length, 1);
  await overrideFields(id, { fields: { summary: "這家公司發表新晶片，Etched 沒有公布價格。" }, reason: "改導讀", version: 0 }, "test");
  assert.equal(await terms(id), undefined);
  await sql`UPDATE article_readings SET override_version = 1 WHERE article_id = ${id}`;
  await markPending();
  assert.equal((await terms(id))!.length, 1);
  await setVisibility(id, { visibility: "summary-only", reason: "測試", version: 1 }, "test");
  assert.equal(await terms(id), undefined);
  await setVisibility(id, { visibility: "withdrawn", reason: "測試", version: 2 }, "test");
  assert.equal((await app.inject({ url: `/api/site/items/${id}` })).statusCode, 404);
  calls.length = 0;
});

test("後台改一次，所有文章一起變；不再標註的詞從文章和清單消失，之後也不再挑", async () => {
  const token = `glossary-${tag()}`, claims = { appId: "test-app", unionId: "test-user", email: null };
  Object.assign(process.env, { FEISHU_LOGIN_APP_ID: claims.appId, FEISHU_LOGIN_APP_SECRET: "test-secret" });
  config.adminUnionIds = [claims.unionId];
  const [user] = await sql`INSERT INTO admin_users (display_name) VALUES ('詞庫測試') RETURNING id`;
  const binding = createHmac("sha256", process.env.SESSION_SECRET!).update(JSON.stringify(["admin-session-v1", "feishu", claims])).digest("hex");
  await sql`INSERT INTO admin_sessions (id_hash, user_id, csrf_token, expires_at, auth_method, auth_binding, auth_claims) VALUES (${sha256(token)}, ${user!.id}, 'csrf', now() + interval '1 hour', 'feishu', ${binding}, ${sql.json(claims)})`;
  const headers = { cookie: `aihot_admin=${token}`, "x-csrf-token": "csrf" };
  const patch = (term: AdminTerm, change: Record<string, unknown>) => app.inject({ method: "PATCH", url: `/api/admin/glossary/${term.id}`, headers, payload: { reason: "測試", version: term.updatedAt, ...change } });

  assert.equal((await app.inject({ url: "/api/admin/glossary" })).statusCode, 401);
  const list = (await app.inject({ url: "/api/admin/glossary?q=etched", headers })).json() as AdminGlossary;
  const [etched] = list.rows;
  assert.equal(etched!.name, "Etched");
  const one = await article("admin-one", "Etched 又有新消息。", "細節還沒公開。");
  model.pick = () => ({ terms: [pick("Etched", "company")], same: [] });
  await markPending();

  const edited = await patch(etched!, { gloss: "做 AI 晶片的新創公司。", url: "https://en.wikipedia.org/wiki/Etched_(company)" });
  assert.equal(edited.statusCode, 200);
  const [shown] = (await terms(one))!;
  assert.deepEqual([shown!.gloss, shown!.link], ["做 AI 晶片的新創公司。", { type: "wiki", label: "維基百科（英文）", detail: "Etched (company)", url: "https://en.wikipedia.org/wiki/Etched_(company)" }]);
  assert.equal((await patch(etched!, { gloss: "晚到的修改。" })).statusCode, 409);

  assert.equal((await patch(edited.json(), { hidden: true })).statusCode, 200);
  assert.equal(await terms(one), undefined);
  assert.equal((await app.inject({ url: `/api/glossary/terms/${etched!.id}/items` })).statusCode, 404);
  const two = await article("admin-two", "Etched 再有新消息。", "細節還是沒公開。");
  await markPending();
  assert.equal(await terms(two), undefined);
});

test("標記的位置：英文與數字要單獨出現，中文不必；引文要真的在材料裡", () => {
  assert.equal(find("GPT-6.2 比 GPT-6 快", "GPT-6"), 10);
  assert.equal(find("Search 與 Arc", "Arc"), 9);
  assert.equal(find("採用強化學習訓練", "強化學習"), 2);
  assert.equal(find("OpenAI的 API", "API"), 8);
  assert.equal(find("Kimi-K3", "Kimi"), 0);
  assert.equal(quoted("困惑度是度量模型好壞的方法", "困惑度（perplexity）是度量概率分布或模型好壞的方法。") > 0.8, true);
  assert.equal(quoted("這家公司成立於倫敦並開發語音技術", "困惑度是度量概率分布或模型好壞的方法。") < 0.5, true);
});
