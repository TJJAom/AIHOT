// 讀者看到的字一律是台灣繁體：來源原文留下的簡體字轉成繁體，再把本站不用的說法換掉（industry/wording.ts 的
// TAIWAN_TERMS）。不經過模型，結果固定，可以重複套用。
import { Converter } from "opencc-js/cn2t";
import { Converter as Reverse } from "opencc-js/t2cn";
import { TAIWAN_TERMS } from "@aihot/industry/wording";

const toTaiwan = Converter({ from: "cn", to: "tw" });
/** 字典的寫法和本站不同，或斷詞斷錯（“把握发展”）的，在這裡改回來。 */
const convert = (text: string) => toTaiwan(text).replaceAll("臺", "台").replaceAll("發佈", "發布").replaceAll("瞭解", "了解").replaceAll("汙", "污").replaceAll("把握髮", "把握發");
/** 只看簡繁，不含台灣字形的偏好（“祕”“污”本來就是繁體，不能當成簡體）。 */
const toOpenCC = Converter({ from: "cn", to: "t" });
const toMainland = Reverse({ from: "tw", to: "cn" });

/** 簡體字表裡有、但繁體文字也照常使用的字（后、里、台、准…）；單獨出現時看不出是不是簡體，不動。 */
const SHARED = new Set("丑丰云于亘仆伙余佣俣冲准几凶划占卜卷厘台后吁吃咨咸唇困夸姗尸岩岳帘干幂幸并庄床弦征御恒托折挂挨斗旋曲朴杆杰松板栖梁椁欲洒涂涌游溜漓灶炮烟熏率症痴皂秆秋系糍胡致舍范蔑虱蝎表辟遍淀么筑疱郁采里锤防雇雕霉面群麹叁");
const HAN = /\p{Script=Han}/gu;
const known = new Map<string, boolean>();
/** 只有簡體才用的字。 */
function isSimplified(char: string): boolean {
  let answer = known.get(char);
  if (answer === undefined) known.set(char, answer = !SHARED.has(char) && toOpenCC(char) !== char);
  return answer;
}

/**
 * 把簡體字轉成台灣正體。整段是簡體的照詞轉（“发布”“头发”各有各的寫法）；繁體裡夾著幾個簡體字的只換那幾個字，
 * 其他的字不動。
 */
export function toTraditional(text: string): string {
  const han = text.match(HAN) ?? [];
  const simplified = han.filter(isSimplified).length;
  if (!simplified) return text;
  // 只有繁體才用的字比較多：是繁體裡夾了幾個簡體字。
  if (han.filter((c) => !isSimplified(c) && toMainland(c) !== c).length >= simplified) {
    return text.replace(/\p{Script=Han}+/gu, (run) => {
      const from = [...run], to = [...convert(run)];
      if (from.length !== to.length) return run.replace(HAN, (c) => (isSimplified(c) ? convert(c) : c));
      // 緊鄰簡體字的兩用字也是簡體（“威云创达”的“云”）。
      return from.map((c, i) => (isSimplified(c) || (SHARED.has(c) && [from[i - 1], from[i + 1]].some((n) => n && isSimplified(n))) ? to[i]! : c)).join("");
    });
  }
  return convert(text);
}

/** 讀者看到的中文：台灣正體與台灣的說法。 */
export function taiwanText(text: string): string;
export function taiwanText(text: string | null): string | null;
export function taiwanText(text: string | null): string | null {
  if (!text) return text;
  return TAIWAN_TERMS.reduce((out, [pattern, word]) => out.replace(pattern, word), toTraditional(text));
}

/** 一份 JSON 裡的每一段文字都過一遍，結構與鍵不變。 */
export function taiwanDeep<T>(value: T): T {
  if (typeof value === "string") return taiwanText(value) as T;
  if (Array.isArray(value)) return value.map(taiwanDeep) as T;
  if (value && typeof value === "object" && Object.getPrototypeOf(value) === Object.prototype) return Object.fromEntries(Object.entries(value).map(([k, v]) => [k, taiwanDeep(v)])) as T;
  return value;
}
