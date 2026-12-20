import { test } from 'node:test';
import assert from 'node:assert/strict';
import { memoryStore } from './memory_store.mjs';
import { handleRpc, TOOLS } from '../src/mcp.js';

function cloudWith(records) {
  const store = memoryStore();
  store.push(
    Object.entries(records).map(([key, data]) => ({ key, base: 0, data })),
    'phone',
  );
  store.setMeta('tz', '120');
  const cloud = { store, notified: 0, notify() { this.notified++; } };
  return cloud;
}

const call = (cloud, name, args) => {
  const out = handleRpc(cloud, { jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name, arguments: args } });
  return { text: out.result.content[0].text, error: out.result.isError === true };
};

const mentalist = {
  tvShowId: 'tmdb-tv-5920',
  title: 'The Mentalist',
  ruTitle: 'Менталист',
  episodes: [{ season: 1, number: 16, watchedAt: '2026-12-20T20:34:00.000', score: 9.5, rewatchCount: 0 }],
};

test('инициализация и список инструментов', () => {
  const cloud = cloudWith({});
  const init = handleRpc(cloud, { jsonrpc: '2.0', id: 0, method: 'initialize', params: {} });
  assert.equal(init.result.serverInfo.name, 'kadr');
  assert.equal(handleRpc(cloud, { jsonrpc: '2.0', method: 'notifications/initialized' }), null);
  const list = handleRpc(cloud, { jsonrpc: '2.0', id: 2, method: 'tools/list' });
  assert.equal(list.result.tools.length, TOOLS.length);
  for (const tool of list.result.tools) assert.equal(tool.inputSchema.type, 'object', tool.name);
});

test('найти, отметить две серии, увидеть, отменить', () => {
  const cloud = cloudWith({ 's:tmdb-tv-5920': mentalist });
  assert.match(call(cloud, 'find_titles', { query: 'менталист' }).text, /s:tmdb-tv-5920/);

  const logged = call(cloud, 'log_episodes', {
    key: 's:tmdb-tv-5920',
    season: 1,
    episodes: '17-18',
    dates: ['yesterday 22:11', 'yesterday 23:05'],
    scores: [9, 9.5],
  });
  assert.equal(logged.error, false, logged.text);
  assert.equal(cloud.notified, 1);
  const undoId = logged.text.match(/undo_id: (\S+)/)[1];

  const detail = call(cloud, 'get_title', { key: 's:tmdb-tv-5920' }).text;
  assert.match(detail, /E17 · \d{4}-\d{2}-\d{2} 22:11 · 9\.0/);
  assert.match(detail, /E18 · \d{4}-\d{2}-\d{2} 23:05 · 9\.5/);

  assert.match(call(cloud, 'undo', { undo_id: undoId }).text, /Отменено: s:tmdb-tv-5920/);
  assert.doesNotMatch(call(cloud, 'get_title', { key: 's:tmdb-tv-5920' }).text, /E17/);
});

test('отмена не трогает запись, которую телефон поменял после правки', () => {
  const cloud = cloudWith({ 's:tmdb-tv-5920': mentalist });
  const logged = call(cloud, 'log_episodes', { key: 's:tmdb-tv-5920', season: 1, episodes: [17] });
  const undoId = logged.text.match(/undo_id: (\S+)/)[1];
  const { rev, data } = cloud.store.get('s:tmdb-tv-5920');
  cloud.store.push([{ key: 's:tmdb-tv-5920', base: rev, data: { ...data, favorite: true } }], 'phone');
  assert.match(call(cloud, 'undo', { undo_id: undoId }).text, /человек менял/);
  assert.equal(cloud.store.get('s:tmdb-tv-5920').data.favorite, true);
});

test('ошибки приходят текстом, облако не меняется', () => {
  const cloud = cloudWith({ 's:tmdb-tv-5920': mentalist });
  const bad = call(cloud, 'log_movie', { key: 's:tmdb-tv-5920' });
  assert.equal(bad.error, true);
  assert.match(call(cloud, 'get_title', { key: 'm:nope' }).text, /Нет записи/);
  assert.equal(cloud.store.rev(), 1);
});

test('добавить фильм и положить в новый список', () => {
  const cloud = cloudWith({});
  const added = call(cloud, 'add_title', { kind: 'movie', title: 'Severance', year: 2022, status: 'watchlist' });
  const key = added.text.match(/(m:\S+)/)[1];
  call(cloud, 'list_create', { name: 'Зимой' });
  assert.match(call(cloud, 'list_add', { list: 'зимой', key }).text, /добавлено в «Зимой»/);
  assert.match(call(cloud, 'lists', {}).text, /Зимой \(l[0-9a-z]+\): Severance/);
});
