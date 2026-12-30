-- 名詞解釋：已經標過的文章。fingerprint 是當時的導讀與整理，文字變了就重做，舊的標記也不再顯示。
CREATE TABLE IF NOT EXISTS glossary_articles (
  article_id   text PRIMARY KEY REFERENCES articles (id) ON DELETE CASCADE,
  fingerprint  text NOT NULL,
  updated_at   timestamptz NOT NULL DEFAULT now()
);
