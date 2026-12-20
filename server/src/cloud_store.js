// Хранилище облачной библиотеки одного аккаунта.
//
// Живёт в Durable Object (SQLite), один объект на аккаунт, поэтому запись
// всегда одна за раз. Запись — JSON того вида, что пишет `toJson()` модели
// приложения, ключи `m:<uuid>`, `s:<tvShowId>`, `l:<id списка>`, `diary`.
// Каждая правка получает новую ревизию аккаунта: по ней телефон забирает
// только новое. Удалённая запись остаётся строкой без данных, чтобы удаление
// доехало до остальных устройств.
//
// `sql.exec(запрос, ...параметры)` с `.toArray()` — как у SQL Durable Object;
// `transaction(fn)` — `ctx.storage.transactionSync`.

const UNDO_DAYS = 30;

export class CloudStore {
  constructor(sql, transaction) {
    this.sql = sql;
    this.transaction = transaction;
    sql.exec(`CREATE TABLE IF NOT EXISTS items (
      key TEXT PRIMARY KEY,
      data TEXT,
      rev INTEGER NOT NULL,
      deleted_at INTEGER,
      updated_at INTEGER NOT NULL,
      source TEXT
    )`);
    sql.exec('CREATE INDEX IF NOT EXISTS items_rev ON items (rev)');
    sql.exec('CREATE TABLE IF NOT EXISTS meta (k TEXT PRIMARY KEY, v TEXT)');
    sql.exec(`CREATE TABLE IF NOT EXISTS undo (
      id TEXT PRIMARY KEY,
      made_at INTEGER NOT NULL,
      items TEXT NOT NULL
    )`);
  }

  /** Нынешняя ревизия аккаунта (0 — пусто). */
  rev() {
    return Number(this.meta('rev') ?? 0);
  }

  meta(k) {
    const row = this.sql.exec('SELECT v FROM meta WHERE k = ?', k).toArray()[0];
    return row ? row.v : null;
  }

  setMeta(k, v) {
    this.sql.exec(
      'INSERT INTO meta (k, v) VALUES (?, ?) ON CONFLICT(k) DO UPDATE SET v = excluded.v',
      k,
      String(v),
    );
  }

  /** Запись по ключу: `{rev, data}` (data null — удалена) или null. */
  get(key) {
    const row = this.sql.exec('SELECT data, rev FROM items WHERE key = ?', key).toArray()[0];
    if (!row) return null;
    return { rev: Number(row.rev), data: row.data == null ? null : JSON.parse(row.data) };
  }

  /** Все живые записи: ключ → данные. Для чтения коннектором. */
  all() {
    const out = {};
    for (const row of this.sql.exec('SELECT key, data FROM items WHERE data IS NOT NULL').toArray()) {
      out[row.key] = JSON.parse(row.data);
    }
    return out;
  }

  /**
   * Изменения после ревизии [since], не больше [limit]. Если вернулось ровно
   * [limit], `more: true`, и следующий запрос идёт с `rev` ответа.
   */
  changes(since, limit) {
    const rows = this.sql
      .exec('SELECT key, data, rev FROM items WHERE rev > ? ORDER BY rev LIMIT ?', since, limit + 1)
      .toArray();
    const more = rows.length > limit;
    const page = more ? rows.slice(0, limit) : rows;
    const items = page.map((row) => ({
      key: row.key,
      rev: Number(row.rev),
      deleted: row.data == null,
      data: row.data == null ? null : JSON.parse(row.data),
    }));
    return { rev: more ? items[items.length - 1].rev : this.rev(), more, items };
  }

  /**
   * Записи телефона. Каждая принимается, только если в облаке она на той же
   * ревизии [base], на которой её видел телефон (нет записи — 0). Иначе в
   * ответе конфликт с нынешней версией: телефон сольёт и пришлёт снова.
   */
  push(items, source) {
    return this.transaction(() => {
      const accepted = [];
      const conflicts = [];
      for (const item of items) {
        const current = this.get(item.key);
        const currentRev = current ? current.rev : 0;
        if (currentRev !== Number(item.base ?? 0)) {
          conflicts.push({ key: item.key, rev: currentRev, data: current ? current.data : null });
          continue;
        }
        // Удалять то, чего нет, незачем.
        if (item.data == null && (!current || current.data == null)) continue;
        accepted.push({ key: item.key, rev: this._write(item.key, item.data ?? null, source) });
      }
      return { rev: this.rev(), accepted, conflicts };
    });
  }

  /**
   * Правка коннектора: записи [changes] (ключ → данные, null — удалить) пишутся
   * сразу, прежние версии ложатся в отмену. Возвращает id отмены.
   */
  edit(changes, source) {
    return this.transaction(() => {
      const items = {};
      for (const [key, data] of Object.entries(changes)) {
        const before = this.get(key);
        const rev = this._write(key, data, source);
        items[key] = { before: before ? before.data : null, rev };
      }
      const id = `u${Date.now().toString(36)}${Math.random().toString(36).slice(2, 6)}`;
      const madeAt = Date.now();
      this.sql.exec('INSERT INTO undo (id, made_at, items) VALUES (?, ?, ?)', id, madeAt, JSON.stringify(items));
      this.sql.exec('DELETE FROM undo WHERE made_at < ?', madeAt - UNDO_DAYS * 24 * 3600 * 1000);
      return id;
    });
  }

  /**
   * Вернуть записи как были до правки [id]. Запись, которую после правки
   * уже меняли, не трогается: свежую отметку человека отмена не стирает.
   */
  undo(id) {
    return this.transaction(() => {
      const row = this.sql.exec('SELECT items FROM undo WHERE id = ?', id).toArray()[0];
      if (!row) return null;
      const restored = [];
      const skipped = [];
      for (const [key, { before, rev }] of Object.entries(JSON.parse(row.items))) {
        const current = this.get(key);
        if (!current || current.rev !== rev) {
          skipped.push(key);
          continue;
        }
        this._write(key, before, 'undo');
        restored.push(key);
      }
      this.sql.exec('DELETE FROM undo WHERE id = ?', id);
      return { restored, skipped };
    });
  }

  /** Стереть всё облако аккаунта. */
  wipe() {
    this.transaction(() => {
      this.sql.exec('DELETE FROM items');
      this.sql.exec('DELETE FROM undo');
      this.sql.exec('DELETE FROM meta');
    });
  }

  _write(key, data, source) {
    const rev = this.rev() + 1;
    const at = Date.now();
    this.sql.exec(
      `INSERT INTO items (key, data, rev, deleted_at, updated_at, source) VALUES (?, ?, ?, ?, ?, ?)
       ON CONFLICT(key) DO UPDATE SET data = excluded.data, rev = excluded.rev,
         deleted_at = excluded.deleted_at, updated_at = excluded.updated_at, source = excluded.source`,
      key,
      data == null ? null : JSON.stringify(data),
      rev,
      data == null ? at : null,
      at,
      source,
    );
    this.setMeta('rev', rev);
    return rev;
  }
}
