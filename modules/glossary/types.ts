// 名詞解釋在各處的形狀：文章頁拿到的名詞（SiteItemDetail.modules.glossary），以及後台的詞庫。

/** 小卡右上角的類型。鍵存在資料庫與公開介面裡，可以增加，不要改名。 */
export const KINDS = {
  company: "公司", org: "機構", product: "產品", model: "AI 模型", person: "人物", term: "術語", benchmark: "評測", law: "法規", other: "專有名詞",
} as const;
export type Kind = keyof typeof KINDS;

/**
 * 文章裡的一個名詞。標在「AI 導讀」與內文段落裡 `surface` 第一次單獨出現的地方（標題與小標不標；
 * 英文字不算在別的字裡面，見 backend/text.ts 的 find），點了顯示小卡。
 */
export interface ArticleTerm {
  id: number;
  surface: string;
  name: string;
  kind: Kind;
  kindLabel: string;
  /** 一句白話解釋，所有文章共用。 */
  gloss: string;
  /** 小卡上「這篇裡：」後面的一句，只屬於這一篇；空字串表示這篇只是提到它，不顯示這一行。 */
  note: string;
  /** 小卡上再點一下要開的頁面；維基沒有條目、也不知道官網時是 null。 */
  link: { type: "wiki" | "site"; label: string; detail: string; url: string } | null;
  /** 站上標題或導讀提到它的文章數，含這一篇。 */
  articles: number;
}

/** 後台詞庫的一列。 */
export interface AdminTerm {
  id: number;
  name: string;
  kind: Kind;
  gloss: string;
  aliases: string[];
  link: ArticleTerm["link"];
  evidence: string;
  status: "auto" | "edited" | "hidden" | "unclear";
  updatedAt: string;
  /** 標了它的文章數，和其中最近的一篇。 */
  marks: number;
  latest: { id: string; title: string } | null;
}

export interface AdminGlossary {
  rows: AdminTerm[];
  page: number;
  counts: Record<AdminTerm["status"], number>;
  /** 還在等著標名詞的文章數。 */
  waiting: number;
}

/** 後台改一個詞；沒給的欄位不動。`version` 是讀到時的 updatedAt。 */
export interface AdminTermUpdate { name?: string; kind?: Kind; gloss?: string; url?: string | null; hidden?: boolean; reason: string; version: string }
