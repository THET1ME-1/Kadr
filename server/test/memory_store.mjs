import { DatabaseSync } from 'node:sqlite';
import { CloudStore } from '../src/cloud_store.js';

// Та же форма, что у SQL Durable Object: exec(запрос, ...параметры) с toArray().
export function memoryStore() {
  const db = new DatabaseSync(':memory:');
  const sql = {
    exec(query, ...params) {
      const statement = db.prepare(query);
      const reads = /^\s*(SELECT|WITH)/i.test(query) || /RETURNING/i.test(query);
      const rows = reads ? statement.all(...params) : (statement.run(...params), []);
      return { toArray: () => rows };
    },
  };
  const transaction = (fn) => {
    db.exec('BEGIN');
    try {
      const out = fn();
      db.exec('COMMIT');
      return out;
    } catch (e) {
      db.exec('ROLLBACK');
      throw e;
    }
  };
  return new CloudStore(sql, transaction);
}
