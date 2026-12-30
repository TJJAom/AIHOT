// 名詞在文章文字裡的位置。後端驗證、網頁與 App 標記都用同一條規則，標出來的才會是同一個地方。

const LETTER = /[\p{Script=Latin}\p{N}]/u;

/**
 * `term` 在 `text` 裡第一次單獨出現的位置，沒有就回 -1。英文與數字不能是更長的字的一部分
 * （Arc 不在 Search 裡，GPT-6 不在 GPT-6.2 裡）；中文沒有這個限制。
 */
export function find(text: string, term: string): number {
  if (!term) return -1;
  const open = LETTER.test(term[0]!), close = LETTER.test(term.at(-1)!);
  for (let at = text.indexOf(term); at >= 0; at = text.indexOf(term, at + 1)) {
    const before = text[at - 1] ?? "", after = text.slice(at + term.length, at + term.length + 2);
    if (open && LETTER.test(before)) continue;
    if (close && (LETTER.test(after[0] ?? "") || /^\.\d/.test(after))) continue;
    return at;
  }
  return -1;
}

/** 含有 `term` 的句子，最多 `limit` 句；太長的句子只留它前後的一段。 */
export function sentencesWith(text: string, term: string, limit: number): string[] {
  const out: string[] = [];
  const want = term.toLowerCase();
  for (const sentence of text.split(/(?<=[。！？!?；])|(?<=\.)\s+(?=[A-Z])|\n+/)) {
    const at = find(sentence.toLowerCase(), want);
    if (at < 0) continue;
    const from = Math.max(0, at - 90);
    out.push(`${from ? "…" : ""}${sentence.slice(from, at + term.length + 140).trim()}`);
    if (out.length === limit) break;
  }
  return out;
}

/** 比對用：不分大小寫，不管空白、標點與連字號。 */
export const squash = (text: string) => text.toLowerCase().normalize("NFKC").replace(/[\p{P}\p{S}\s]/gu, "");

/** 一段文字拆成可比對的小塊：英文與數字一個字一塊，中文每相鄰兩字一塊。 */
function pieces(text: string): Set<string> {
  const out = new Set<string>();
  for (const run of text.toLowerCase().normalize("NFKC").match(/[\p{Script=Latin}\p{N}]+|\p{Script=Han}+/gu) ?? []) {
    if (!/\p{Script=Han}/u.test(run)) out.add(run);
    else for (let i = 0; i + 1 < run.length; i++) out.add(run.slice(i, i + 2));
  }
  return out;
}

/**
 * 引文有多少比例真的在材料裡（0 到 1）。模型照抄時偶爾漏一兩個字，逐字比對會誤判；整句編出來的，
 * 就算談的是同一件事，比例也明顯低。
 */
export function quoted(quote: string, material: string): number {
  const wanted = [...pieces(quote)], have = pieces(material);
  return wanted.length ? wanted.filter((p) => have.has(p)).length / wanted.length : 0;
}
