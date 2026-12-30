-- 後台列出一個詞標在哪些文章。
CREATE INDEX CONCURRENTLY IF NOT EXISTS glossary_marks_term_idx ON glossary_marks (term_id);
