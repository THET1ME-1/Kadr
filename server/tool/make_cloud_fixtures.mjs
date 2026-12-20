// Записи, которые пишет коннектор: их читает Dart-тест `test/cloud_fixtures_test.dart`
// и сверяет с моделью приложения. Запуск: node server/tool/make_cloud_fixtures.mjs
import { writeFileSync } from 'node:fs';
import { deleteView, logEpisodes, logMovie, setReview } from '../src/library_model.js';

const ctx = { now: Date.UTC(2026, 11, 21, 10, 0, 0), tz: 120 };
const out = new URL('../../test/fixtures/cloud/', import.meta.url);

let movie = {
  uuid: 'dune', title: 'Dune', ruTitle: 'Дюна', year: 2021, status: 'watchlist',
  viewings: [], rewatchCount: 0, score: 7, emotions: [], favorite: false, lists: [],
};
movie = logMovie(movie, { date: '2026-03-03 21:00' }, ctx).record;
const second = logMovie(movie, { date: '2026-12-20 21:30', score: 9.5, note: 'в кино' }, ctx);
movie = second.record;
const third = logMovie(movie, { date: 'yesterday 23:00', score: 6 }, ctx);
movie = deleteView(third.record, { view_id: third.viewId });
movie = setReview(movie, { text: 'Песок, **много песка**.' }, ctx);
writeFileSync(new URL('movie.json', out), JSON.stringify(movie, null, 2));

let series = {
  tvShowId: 'tmdb-tv-5920', title: 'The Mentalist', ruTitle: 'Менталист', watchlist: false,
  episodes: [{ season: 1, number: 16, watchedAt: '2026-12-20T20:34:00.000', score: 9.5, rewatchCount: 0 }],
};
series = logEpisodes(series, { season: 1, episodes: '16-17', start: 'today 10:00', step_minutes: 45, scores: [8, 9] }, ctx).record;
series = logEpisodes(series, { season: 1, episodes: [16], date: 'today 11:30', scores: [7] }, ctx).record;
series = deleteView(series, { season: 1, number: 16, view_id: 'f' });
writeFileSync(new URL('series.json', out), JSON.stringify(series, null, 2));
console.log('ok');
