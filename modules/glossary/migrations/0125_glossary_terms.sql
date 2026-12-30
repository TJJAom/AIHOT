-- 名詞解釋的詞庫：一個詞一列，站上所有文章共用。
CREATE TABLE IF NOT EXISTS glossary_terms (
  id          bigserial PRIMARY KEY,
  name        text NOT NULL,
  -- company、org、product、model、person、term、benchmark、law、other（modules/glossary/types.ts）。
  kind        text NOT NULL,
  -- 小卡上的一句白話解釋；unclear 時是空字串。
  gloss       text NOT NULL,
  -- 文章裡出現過的寫法（小寫），用來找出文章裡已經有解釋的詞。
  aliases     text[] NOT NULL,
  -- Wikidata 編號：兩個寫法是不是同一個東西靠它認。只對到產品系列時不記。
  qid         text,
  wiki_lang   text CHECK (wiki_lang IN ('zh', 'en')),
  -- 網址用的原名（可能是簡體），和給讀者看的台灣正體寫法。
  wiki_title  text,
  wiki_label  text,
  -- 維基沒有條目時用的官方網站。
  site_url    text,
  -- 解釋所根據的一小段原文；unclear 時是查不到的原因。
  evidence    text NOT NULL,
  -- auto 自動寫的；edited 人改過；hidden 不標；unclear 沒有可靠依據，先不標，過一陣子再查。
  status      text NOT NULL DEFAULT 'auto' CHECK (status IN ('auto', 'edited', 'hidden', 'unclear')),
  created_at  timestamptz NOT NULL DEFAULT now(),
  updated_at  timestamptz NOT NULL DEFAULT now()
);
