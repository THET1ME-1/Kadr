-- Ключи коннектора Claude: по ключу из ссылки /mcp/<ключ> воркер находит
-- аккаунт. Хранится хеш sha256, сам ключ показывается один раз.
CREATE TABLE IF NOT EXISTS connector_keys (
  key_hash   TEXT PRIMARY KEY,
  user_id    TEXT NOT NULL,
  created_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS connector_keys_user ON connector_keys (user_id);
