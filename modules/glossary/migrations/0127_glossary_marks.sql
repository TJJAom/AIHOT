-- 名詞解釋：一篇文章標了哪些詞。surface 是文章裡的寫法；note 是小卡上「這篇裡：」後面的一句，空的表示只是提到。
CREATE TABLE IF NOT EXISTS glossary_marks (
  article_id  text NOT NULL REFERENCES glossary_articles (article_id) ON DELETE CASCADE,
  term_id     bigint NOT NULL REFERENCES glossary_terms (id),
  surface     text NOT NULL,
  note        text NOT NULL,
  position    integer NOT NULL,
  PRIMARY KEY (article_id, term_id)
);
