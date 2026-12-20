import { test } from 'node:test';
import assert from 'node:assert/strict';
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

test('push с верной базой принят, с устаревшей — конфликт с нынешней версией', () => {
  const store = memoryStore();
  const first = store.push([{ key: 'm:dune', base: 0, data: { uuid: 'dune', score: 8 } }], 'phone');
  assert.equal(first.accepted.length, 1);
  assert.equal(first.accepted[0].rev, 1);

  const stale = store.push([{ key: 'm:dune', base: 0, data: { uuid: 'dune', score: 9 } }], 'phone');
  assert.equal(stale.accepted.length, 0);
  assert.deepEqual(stale.conflicts, [{ key: 'm:dune', rev: 1, data: { uuid: 'dune', score: 8 } }]);

  const fresh = store.push([{ key: 'm:dune', base: 1, data: { uuid: 'dune', score: 9 } }], 'phone');
  assert.equal(fresh.accepted[0].rev, 2);
  assert.deepEqual(store.get('m:dune').data, { uuid: 'dune', score: 9 });
});

test('changes отдаёт только новее since и удалённые записи', () => {
  const store = memoryStore();
  store.push(
    [
      { key: 'm:a', base: 0, data: { uuid: 'a' } },
      { key: 'm:b', base: 0, data: { uuid: 'b' } },
    ],
    'phone',
  );
  store.push([{ key: 'm:a', base: 1, data: null }], 'phone');

  const all = store.changes(0, 500);
  assert.equal(all.rev, 3);
  assert.deepEqual(
    all.items.map((i) => [i.key, i.rev, i.deleted]),
    [
      ['m:b', 2, false],
      ['m:a', 3, true],
    ],
  );
  assert.equal(all.items[1].data, null);
  assert.deepEqual(store.changes(2, 500).items.map((i) => i.key), ['m:a']);
});

test('changes листается частями', () => {
  const store = memoryStore();
  store.push(
    [1, 2, 3].map((n) => ({ key: `m:${n}`, base: 0, data: { n } })),
    'phone',
  );
  const page = store.changes(0, 2);
  assert.equal(page.more, true);
  assert.equal(page.rev, 2);
  const rest = store.changes(page.rev, 2);
  assert.equal(rest.more, false);
  assert.deepEqual(rest.items.map((i) => i.key), ['m:3']);
});

test('удаление несуществующей записи ничего не пишет', () => {
  const store = memoryStore();
  const out = store.push([{ key: 'm:ghost', base: 0, data: null }], 'phone');
  assert.equal(out.rev, 0);
  assert.equal(store.changes(0, 10).items.length, 0);
});

test('отмена возвращает запись, но не трогает изменённую после правки', () => {
  const store = memoryStore();
  store.push(
    [
      { key: 'm:a', base: 0, data: { v: 'a0' } },
      { key: 'm:b', base: 0, data: { v: 'b0' } },
    ],
    'phone',
  );
  // Коннектор правит обе записи и добавляет третью.
  const undoId = store.edit(
    {
      'm:a': { v: 'a1' },
      'm:b': { v: 'b1' },
      'm:c': { v: 'c1' },
    },
    'claude',
  );
  // Потом телефон снова правит b.
  const bRev = store.get('m:b').rev;
  store.push([{ key: 'm:b', base: bRev, data: { v: 'b2' } }], 'phone');

  const result = store.undo(undoId);
  assert.deepEqual(result.restored.sort(), ['m:a', 'm:c']);
  assert.deepEqual(result.skipped, ['m:b']);
  assert.deepEqual(store.get('m:a').data, { v: 'a0' });
  assert.equal(store.get('m:c').data, null);
  assert.deepEqual(store.get('m:b').data, { v: 'b2' });
});

test('all отдаёт живые записи без удалённых', () => {
  const store = memoryStore();
  store.push(
    [
      { key: 'm:a', base: 0, data: { v: 1 } },
      { key: 's:b', base: 0, data: { v: 2 } },
    ],
    'phone',
  );
  store.push([{ key: 'm:a', base: 1, data: null }], 'phone');
  assert.deepEqual(Object.keys(store.all()), ['s:b']);
});

test('настройки аккаунта: часовой пояс', () => {
  const store = memoryStore();
  assert.equal(store.meta('tz'), null);
  store.setMeta('tz', 'Europe/Chisinau');
  assert.equal(store.meta('tz'), 'Europe/Chisinau');
});
