import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  addTitle,
  deleteView,
  editView,
  findTitles,
  localIso,
  logEpisodes,
  logMovie,
  parseLocalDate,
  recent,
  setStatus,
  unmarkEpisodes,
} from '../src/library_model.js';

const NOW = Date.UTC(2026, 11, 21, 10, 0, 0); // 12:00 по Кишинёву
const TZ = 120;
const ctx = { now: NOW, tz: TZ };

const dune = () => ({
  uuid: 'dune',
  title: 'Dune',
  ruTitle: 'Дюна',
  year: 2021,
  status: 'watched',
  viewings: [{ id: 'd1', date: '2026-03-03T21:00:00.000', score: 8 }],
  rewatchCount: 0,
  score: null,
});

const mentalist = () => ({
  tvShowId: 'tmdb-tv-5920',
  title: 'The Mentalist',
  ruTitle: 'Менталист',
  watchlist: false,
  episodes: [
    { season: 1, number: 16, watchedAt: '2026-12-20T20:34:00.000', score: 9.5, rewatchCount: 0 },
  ],
});

test('дата без времени — 20:00, «сегодня» и «вчера» по поясу человека', () => {
  assert.equal(parseLocalDate('2026-12-20', ctx), '2026-12-20T20:00:00.000');
  assert.equal(parseLocalDate('2026-12-20 22:11', ctx), '2026-12-20T22:11:00.000');
  assert.equal(parseLocalDate('today', ctx), '2026-12-21T12:00:00.000');
  assert.equal(parseLocalDate('yesterday 22:00', ctx), '2026-12-20T22:00:00.000');
  assert.equal(localIso(NOW, TZ), '2026-12-21T12:00:00.000');
  assert.throws(() => parseLocalDate('20 декабря', ctx));
});

test('поиск по русскому и оригинальному названию, ё как е', () => {
  const records = { 'm:dune': dune(), 's:tmdb-tv-5920': mentalist() };
  assert.deepEqual(findTitles(records, 'дюна').map((t) => t.key), ['m:dune']);
  assert.deepEqual(findTitles(records, 'MENTAL').map((t) => t.key), ['s:tmdb-tv-5920']);
  assert.deepEqual(findTitles(records, 'дюна', 'series'), []);
});

test('пересмотр фильма: новый просмотр с id, оценкой, правкой; статус watched', () => {
  const { record, viewId } = logMovie(dune(), { date: '2026-12-20 21:30', score: 9.46, note: 'в кино' }, ctx);
  assert.match(viewId, /^v[0-9a-z]+$/);
  assert.equal(record.viewings.length, 2);
  const view = record.viewings.find((v) => v.id === viewId);
  assert.equal(view.date, '2026-12-20T21:30:00.000');
  assert.equal(view.score, 9.5);
  assert.deepEqual(view.diary, { note: 'в кино' });
  assert.equal(view.edited, localIso(NOW, TZ));
  assert.equal(record.status, 'watched');
});

test('оценка до первого просмотра переезжает в просмотр', () => {
  const movie = { ...dune(), status: 'watchlist', viewings: [], score: 7 };
  const { record } = logMovie(movie, { date: 'today' }, ctx);
  assert.equal(record.viewings[0].score, 7);
  assert.equal(record.score, null);
});

test('серия, которую уже смотрели, — пересмотр, первый просмотр цел', () => {
  const { record, added } = logEpisodes(
    mentalist(),
    { season: 1, episodes: '16-17', dates: ['2026-12-21 10:00', '2026-12-21 11:00'], scores: [8, 9] },
    ctx,
  );
  const e16 = record.episodes.find((e) => e.number === 16);
  const e17 = record.episodes.find((e) => e.number === 17);
  assert.equal(e16.score, 9.5);
  assert.equal(e16.watchedAt, '2026-12-20T20:34:00.000');
  assert.equal(e16.rewatchViews.length, 1);
  assert.equal(e16.rewatchViews[0].score, 8);
  assert.equal(e16.rewatchCount, 1);
  assert.equal(e17.watchedAt, '2026-12-21T11:00:00.000');
  assert.equal(e17.score, 9);
  assert.deepEqual(
    added.map((a) => [a.number, a.rewatch]),
    [
      [16, true],
      [17, false],
    ],
  );
});

test('серии подряд от начала с шагом', () => {
  const { record } = logEpisodes(
    mentalist(),
    { season: 2, episodes: [1, 2, 3], start: '2026-12-21 18:00', step_minutes: 45 },
    ctx,
  );
  const times = record.episodes.filter((e) => e.season === 2).map((e) => e.watchedAt);
  assert.deepEqual(times, ['2026-12-21T18:00:00.000', '2026-12-21T18:45:00.000', '2026-12-21T19:30:00.000']);
});

test('правка и удаление просмотра серии: первый уходит — на место встаёт повтор', () => {
  let { record } = logEpisodes(mentalist(), { season: 1, episodes: [16], dates: ['2026-12-21 10:00'] }, ctx);
  record = editView(record, { season: 1, number: 16, view_id: 'f', score: 7 }, ctx);
  const e16 = () => record.episodes.find((e) => e.number === 16);
  assert.equal(e16().score, 7);
  assert.equal(e16().vEdited, localIso(NOW, TZ));

  const rewatchId = e16().rewatchViews[0].id;
  record = deleteView(record, { season: 1, number: 16, view_id: 'f' });
  assert.equal(e16().vid, rewatchId);
  assert.equal(e16().watchedAt, '2026-12-21T10:00:00.000');
  assert.equal(e16().rewatchViews, undefined);
  assert.equal(e16().rewatchCount, 0);

  record = deleteView(record, { season: 1, number: 16, view_id: rewatchId });
  assert.equal(e16(), undefined);
});

test('удаление просмотра фильма и снятие серий', () => {
  const movie = deleteView(dune(), { view_id: 'd1' });
  assert.deepEqual(movie.viewings, []);
  assert.equal(movie.rewatchCount, 0);
  const series = unmarkEpisodes(mentalist(), { season: 1, episodes: [16] });
  assert.deepEqual(series.episodes, []);
  assert.throws(() => deleteView(dune(), { view_id: 'nope' }));
});

test('статусы: «Буду смотреть», брошен, избранное', () => {
  assert.equal(setStatus(mentalist(), 's', { status: 'watchlist' }).watchlist, true);
  assert.equal(setStatus(mentalist(), 's', { status: 'dropped' }).dropped, true);
  assert.equal(setStatus(dune(), 'm', { status: 'favorite' }).favorite, true);
  const fresh = { ...dune(), viewings: [], status: 'library' };
  assert.equal(setStatus(fresh, 'm', { status: 'watchlist' }).status, 'watchlist');
});

test('добавление без дубля: найденный по названию и году отдаётся как есть', () => {
  const records = { 'm:dune': dune() };
  assert.equal(addTitle(records, { kind: 'movie', title: 'Дюна', year: 2021 }, ctx).key, 'm:dune');
  const added = addTitle(records, { kind: 'series', title: 'Severance', year: 2022, tmdb_id: 95396 }, ctx);
  assert.equal(added.key, 's:tmdb-tv-95396');
  assert.equal(added.record.enrichTried, false);
  assert.equal(added.created, true);
});

test('лента за неделю: фильмы и серии по времени, новые сверху', () => {
  const records = { 'm:dune': dune(), 's:tmdb-tv-5920': mentalist() };
  const lines = recent(records, { days: 7 }, ctx);
  assert.equal(lines.length, 1);
  assert.equal(lines[0].key, 's:tmdb-tv-5920');
  assert.equal(lines[0].label, 'S1·E16');
});
