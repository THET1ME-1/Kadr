// Правила библиотеки Kadr на стороне сервера: их применяет коннектор Claude,
// когда правит облако. Повторяют модель приложения (`lib/models/library_entry.dart`
// и методы `MovieRepository`), записи пишутся в том же JSON, что `toJson()`:
//
// - id нового просмотра — `v` + микросекунды в base36 + счётчик, как `newViewingId`;
// - первый просмотр серии живёт в полях серии (`watchedAt`, `score`, `diary`,
//   id в `vid`, по умолчанию `f`), повторы — в `rewatchViews`;
// - оценка живёт в просмотре; оценка, поставленная до первого просмотра
//   (`score` фильма), переезжает в него;
// - правка просмотра ставит момент правки (`edited`, у первого просмотра серии
//   `vEdited`);
// - даты — местное время человека без пояса, как пишет телефон
//   (`2026-12-20T22:11:00.000`); пояс приходит с телефона смещением в минутах.

let seq = 0;

export function newViewId() {
  return `v${(Date.now() * 1000).toString(36)}${(seq++).toString(36)}`;
}

const pad = (n, w = 2) => String(n).padStart(w, '0');

/** Местное время человека в виде, в каком его пишет телефон. */
export function localIso(ms, tz) {
  const d = new Date(ms + tz * 60000);
  return (
    `${d.getUTCFullYear()}-${pad(d.getUTCMonth() + 1)}-${pad(d.getUTCDate())}` +
    `T${pad(d.getUTCHours())}:${pad(d.getUTCMinutes())}:${pad(d.getUTCSeconds())}.000`
  );
}

/**
 * Дата из слов Claude: `YYYY-MM-DD`, с временем `HH:MM`, или `today` /
 * `yesterday` (с временем или без). Без времени — 20:00, у `today` без
 * времени — сейчас.
 */
export function parseLocalDate(input, { now, tz }) {
  const text = String(input ?? '').trim().toLowerCase();
  const word = text.match(/^(today|yesterday|сегодня|вчера)(?:[ t]+(\d{1,2}):(\d{2}))?$/);
  if (word) {
    const back = word[1] === 'yesterday' || word[1] === 'вчера' ? 1 : 0;
    const today = localIso(now, tz).slice(0, 10);
    const day = back ? addDays(today, -1) : today;
    if (word[2] != null) return `${day}T${pad(Number(word[2]))}:${word[3]}:00.000`;
    return back ? `${day}T20:00:00.000` : localIso(now, tz);
  }
  const iso = text.match(/^(\d{4})-(\d{2})-(\d{2})(?:[ t](\d{1,2}):(\d{2})(?::(\d{2}))?)?$/);
  if (!iso) throw new Error(`Не понял дату «${input}»: нужно YYYY-MM-DD, YYYY-MM-DD HH:MM, today или yesterday`);
  const [, y, m, d, hh, mm, ss] = iso;
  if (hh == null) return `${y}-${m}-${d}T20:00:00.000`;
  return `${y}-${m}-${d}T${pad(Number(hh))}:${mm}:${ss ?? '00'}.000`;
}

function addDays(day, n) {
  const d = new Date(`${day}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() + n);
  return d.toISOString().slice(0, 10);
}

/** Оценка 1.0–10.0 шагом 0.1, как слайдер приложения. */
export function cleanScore(value) {
  if (value == null) return null;
  const n = Number(value);
  if (!Number.isFinite(n) || n < 1 || n > 10) throw new Error(`Оценка ${value} вне 1–10`);
  return Math.round(n * 10) / 10;
}

const clone = (x) => (x == null ? x : JSON.parse(JSON.stringify(x)));

const norm = (s) =>
  String(s ?? '')
    .toLowerCase()
    .replace(/ё/g, 'е')
    .replace(/[^\p{L}\p{N}]+/gu, ' ')
    .trim();

export const kindOf = (key) => (key.startsWith('m:') ? 'movie' : key.startsWith('s:') ? 'series' : null);

export function titleOf(record) {
  const ru = record.ruTitle;
  return ru && ru !== record.title ? `${ru} (${record.title})` : record.title;
}

/** Поиск по русскому и оригинальному названию; без [kind] — и фильмы, и сериалы. */
export function findTitles(records, query, kind) {
  const q = norm(query);
  if (!q) return [];
  const out = [];
  for (const [key, record] of Object.entries(records)) {
    const k = kindOf(key);
    if (!k || (kind && kind !== k)) continue;
    const names = [record.title, record.ruTitle].map(norm);
    const exact = names.some((n) => n === q);
    if (!exact && !names.some((n) => n.includes(q))) continue;
    out.push({ key, record, exact });
  }
  out.sort((a, b) => Number(b.exact) - Number(a.exact));
  return out;
}

// ------------------------------- фильмы -------------------------------

export function logMovie(movie, { date, score, note }, ctx) {
  const record = clone(movie);
  record.viewings = record.viewings ?? [];
  const first = record.viewings.length === 0;
  const view = {
    id: newViewId(),
    date: date == null ? null : parseLocalDate(date, ctx),
    score: score != null ? cleanScore(score) : first ? record.score ?? null : null,
    edited: localIso(ctx.now, ctx.tz),
  };
  if (note) view.diary = { note: String(note) };
  record.viewings.push(view);
  if (first) record.score = null;
  record.status = 'watched';
  record.rewatchCount = Math.max(0, record.viewings.length - 1);
  return { record, viewId: view.id };
}

// ------------------------------- серии -------------------------------

/** Номера серий: `[1, 2]`, `"3-5"`, `"1,4,6-8"`. */
export function parseEpisodes(value) {
  const out = [];
  const parts = Array.isArray(value) ? value : String(value ?? '').split(',');
  for (const part of parts) {
    const text = String(part).trim();
    const range = text.match(/^(\d+)\s*[-–]\s*(\d+)$/);
    if (range) {
      const [a, b] = [Number(range[1]), Number(range[2])];
      if (b < a || b - a > 200) throw new Error(`Странный диапазон серий ${text}`);
      for (let n = a; n <= b; n++) out.push(n);
    } else if (/^\d+$/.test(text)) {
      out.push(Number(text));
    } else if (text) {
      throw new Error(`Не понял номер серии «${text}»`);
    }
  }
  if (!out.length) throw new Error('Не указаны серии');
  return out;
}

const findEpisode = (series, season, number) =>
  (series.episodes ?? []).find((e) => e.season === season && e.number === number);

function fixEpisodeCount(episode) {
  const n = episode.rewatchViews?.length ?? 0;
  if (!n) delete episode.rewatchViews;
  episode.rewatchCount = n;
}

/**
 * Отметить серии сезона. Дата каждой: [dates] по порядку, или [start] плюс
 * [step_minutes] на каждую следующую, или одна [date] на все. Уже
 * просмотренная серия получает пересмотр, первый просмотр не трогается.
 */
export function logEpisodes(series, { season, episodes, dates, start, step_minutes, date, scores }, ctx) {
  const record = clone(series);
  record.episodes = record.episodes ?? [];
  const s = Number(season);
  if (!Number.isInteger(s) || s < 1) throw new Error('Нужен номер сезона');
  const numbers = parseEpisodes(episodes);
  const startAt = start != null ? parseLocalDate(start, ctx) : null;
  const added = [];
  numbers.forEach((number, i) => {
    let when = null;
    if (dates?.[i] != null) when = parseLocalDate(dates[i], ctx);
    else if (startAt) when = shiftMinutes(startAt, i * Number(step_minutes ?? 45));
    else if (date != null) when = parseLocalDate(date, ctx);
    else when = localIso(ctx.now, ctx.tz);
    const score = scores?.[i] != null ? cleanScore(scores[i]) : null;
    const existing = findEpisode(record, s, number);
    if (existing) {
      const view = { id: newViewId(), date: when, score, edited: localIso(ctx.now, ctx.tz) };
      existing.rewatchViews = [...(existing.rewatchViews ?? []), view];
      fixEpisodeCount(existing);
      added.push({ season: s, number, viewId: view.id, rewatch: true });
    } else {
      record.episodes.push({
        season: s,
        number,
        watchedAt: when,
        runtimeMin: null,
        score,
        epId: null,
        rewatchCount: 0,
        vEdited: localIso(ctx.now, ctx.tz),
      });
      added.push({ season: s, number, viewId: 'f', rewatch: false });
    }
  });
  // Новая серия — сериал снова «смотрю», как в приложении.
  record.finished = false;
  return { record, added };
}

function shiftMinutes(iso, minutes) {
  const d = new Date(`${iso.slice(0, 19)}Z`);
  d.setUTCMinutes(d.getUTCMinutes() + minutes);
  return `${d.toISOString().slice(0, 19)}.000`;
}

// ------------------------------- правка -------------------------------

/** Найти просмотр: у фильма по id, у серии — по сезону, номеру и id (`f` — первый). */
function locate(record, { view_id, season, number }) {
  if (record.uuid != null) {
    const view = (record.viewings ?? []).find((v) => v.id === view_id);
    if (!view) throw new Error(`У фильма нет просмотра ${view_id}`);
    return { view, first: false };
  }
  const episode = findEpisode(record, Number(season), Number(number));
  if (!episode) throw new Error(`Серия S${season}·E${number} не отмечена`);
  const firstId = episode.vid ?? 'f';
  if (view_id == null || view_id === firstId) return { episode, first: true };
  const view = (episode.rewatchViews ?? []).find((v) => v.id === view_id);
  if (!view) throw new Error(`У серии S${season}·E${number} нет просмотра ${view_id}`);
  return { episode, view, first: false };
}

export function editView(record0, args, ctx) {
  const record = clone(record0);
  const { view, episode, first } = locate(record, args);
  const stamp = localIso(ctx.now, ctx.tz);
  if (first) {
    if (args.date != null) episode.watchedAt = parseLocalDate(args.date, ctx);
    if (args.score !== undefined) episode.score = cleanScore(args.score);
    if (args.clear_score) episode.score = null;
    if (args.note != null) episode.diary = { ...(episode.diary ?? {}), note: String(args.note) };
    episode.vEdited = stamp;
  } else {
    if (args.date != null) view.date = parseLocalDate(args.date, ctx);
    if (args.score !== undefined) view.score = cleanScore(args.score);
    if (args.clear_score) view.score = null;
    if (args.note != null) view.diary = { ...(view.diary ?? {}), note: String(args.note) };
    view.edited = stamp;
  }
  return record;
}

/**
 * Удалить просмотр. У серии: первый уходит — на его место встаёт следующий
 * повтор со своей датой, оценкой и дневником; единственный снимает серию.
 */
export function deleteView(record0, args) {
  const record = clone(record0);
  if (record.uuid != null) {
    const before = (record.viewings ?? []).length;
    record.viewings = (record.viewings ?? []).filter((v) => v.id !== args.view_id);
    if (record.viewings.length === before) throw new Error(`У фильма нет просмотра ${args.view_id}`);
    record.rewatchCount = Math.max(0, record.viewings.length - 1);
    return record;
  }
  const { episode, view, first } = locate(record, args);
  if (!first) {
    episode.rewatchViews = episode.rewatchViews.filter((v) => v !== view);
    fixEpisodeCount(episode);
    return record;
  }
  const next = episode.rewatchViews?.[0];
  if (!next) {
    record.episodes = record.episodes.filter((e) => e !== episode);
    return record;
  }
  episode.rewatchViews = episode.rewatchViews.slice(1);
  episode.vid = next.id;
  episode.watchedAt = next.date ?? null;
  episode.score = next.score ?? null;
  if (next.diary) episode.diary = next.diary;
  else delete episode.diary;
  if (next.edited) episode.vEdited = next.edited;
  else delete episode.vEdited;
  fixEpisodeCount(episode);
  return record;
}

/** Снять серии целиком, со всеми просмотрами. */
export function unmarkEpisodes(series, { season, episodes }) {
  const record = clone(series);
  const s = Number(season);
  const numbers = new Set(parseEpisodes(episodes));
  record.episodes = (record.episodes ?? []).filter((e) => !(e.season === s && numbers.has(e.number)));
  return record;
}

/**
 * Статус: `watchlist` / `not_watchlist`, `favorite` / `not_favorite`, у
 * сериала ещё `dropped` / `not_dropped`, `finished` / `not_finished`.
 */
export function setStatus(record0, kind, { status }, ctx = { now: Date.now(), tz: 0 }) {
  const record = clone(record0);
  const movie = kind === 'm';
  switch (status) {
    case 'favorite':
      record.favorite = true;
      break;
    case 'not_favorite':
      record.favorite = false;
      break;
    case 'watchlist':
      if (movie) {
        if ((record.viewings ?? []).length === 0) record.status = 'watchlist';
        else throw new Error('Фильм уже смотрели: в «Буду смотреть» встают только непросмотренные');
      } else {
        record.watchlist = true;
      }
      break;
    case 'not_watchlist':
      if (movie) {
        if (record.status === 'watchlist') record.status = 'library';
      } else {
        record.watchlist = false;
      }
      break;
    case 'dropped':
    case 'not_dropped':
    case 'finished':
    case 'not_finished':
      if (movie) throw new Error(`Статус ${status} есть только у сериала`);
      record[status.replace('not_', '')] = !status.startsWith('not_');
      break;
    default:
      throw new Error(`Неизвестный статус ${status}`);
  }
  if (!record.addedAt && (record.status === 'watchlist' || record.watchlist)) {
    record.addedAt = localIso(ctx.now, ctx.tz);
  }
  return record;
}

/** Рецензия черновиком: опубликовать её человек может только в приложении. */
export function setReview(record0, { text }, ctx) {
  const record = clone(record0);
  const stamp = localIso(ctx.now, ctx.tz);
  record.review = String(text ?? '');
  const meta = record.reviewMeta ?? { shared: false, createdAt: stamp };
  meta.draft = true;
  meta.updatedAt = stamp;
  record.reviewMeta = meta;
  return record;
}

// ------------------------------- дневник -------------------------------

/** Стандартные места приложения (`utils/diary_catalog.dart`). */
export const BUILTIN_PLACES = { home: 'дома', cinema: 'в кино', guest: 'в гостях', trip: 'в поездке' };

/** Id человека из имени, как `personIdFromName` приложения. */
export const personIdFromName = (name) => `n:${String(name).trim().toLowerCase()}`;

const livePeople = (book) => (book?.people ?? []).filter((p) => !p.deleted);
const livePlaces = (book) => (book?.places ?? []).filter((p) => !p.deleted);

/** Люди и места справочника дневника для Claude. */
export function diaryBookSummary(book) {
  return {
    people: livePeople(book).map((p) => ({ id: p.id, name: p.name, friend: p.friendId ?? null })),
    places: [
      ...Object.entries(BUILTIN_PLACES).map(([id, name]) => ({ id, name })),
      ...livePlaces(book).map((p) => ({ id: p.id, name: p.name })),
    ],
  };
}

function resolvePlace(book, place) {
  if (place == null) return null;
  const text = String(place).trim();
  if (BUILTIN_PLACES[text]) return text;
  const builtin = Object.entries(BUILTIN_PLACES).find(([, name]) => norm(name) === norm(text));
  if (builtin) return builtin[0];
  const own = livePlaces(book).find((p) => p.id === text || norm(p.name) === norm(text));
  if (own) return own.id;
  throw new Error(`Не знаю место «${place}». Есть: ${diaryBookSummary(book).places.map((p) => p.name).join(', ')}`);
}

/**
 * Записать место и людей в дневник просмотров. Остальное в записях
 * (оценки, даты, настроение, заметки, другие люди) остаётся как было.
 * Человек, которого нет в справочнике, заводится по имени, как в приложении.
 *
 * У фильма — просмотры [view_ids] или все; у сериала — серии сезона
 * [season] / [episodes] или все отмеченные, с повторами.
 * Возвращает запись, новый справочник (null — не менялся) и число просмотров.
 */
export function setDiary(record0, book0, args, ctx) {
  const record = clone(record0);
  let book = null;
  const place = resolvePlace(book0, args.place);
  const people = [];
  for (const ref of args.people ?? []) {
    const current = book ?? book0 ?? {};
    let person = livePeople(current).find((p) => p.id === ref || norm(p.name) === norm(ref));
    if (!person) {
      book = book ?? clone(book0 ?? {});
      book.people = book.people ?? [];
      person = {
        id: personIdFromName(ref),
        name: String(ref).trim(),
        color: book.people.length,
        edited: localIso(ctx.now, ctx.tz),
      };
      book.people.push(person);
    }
    people.push(person);
  }
  if (place == null && !people.length && args.note == null) throw new Error('Нечего записать: нужно place, people или note');

  const stamp = localIso(ctx.now, ctx.tz);
  const allPeople = livePeople(book ?? book0 ?? {});
  const fill = (diary0) => {
    const diary = { ...(diary0 ?? {}) };
    if (place != null) diary.place = place;
    if (people.length) {
      const ids = [...new Set([...(diary.personIds ?? []), ...people.map((p) => p.id)])];
      diary.personIds = ids;
      const named = ids.map((id) => allPeople.find((p) => p.id === id)).filter(Boolean);
      diary.withWhom = named.map((p) => p.name).join(', ');
      const friends = [...new Set([...(diary.friendIds ?? []), ...named.map((p) => p.friendId).filter(Boolean)])];
      if (friends.length) diary.friendIds = friends;
    }
    if (args.note != null) diary.note = String(args.note);
    return diary;
  };

  let touched = 0;
  if (record.uuid != null) {
    const wanted = args.view_ids?.length ? new Set(args.view_ids) : null;
    for (const v of record.viewings ?? []) {
      if (wanted && !wanted.has(v.id)) continue;
      v.diary = fill(v.diary);
      v.edited = stamp;
      touched++;
    }
  } else {
    const season = args.season != null ? Number(args.season) : null;
    const numbers = args.episodes != null ? new Set(parseEpisodes(args.episodes)) : null;
    for (const e of record.episodes ?? []) {
      if (season != null && e.season !== season) continue;
      if (numbers && !numbers.has(e.number)) continue;
      e.diary = fill(e.diary);
      e.vEdited = stamp;
      touched++;
      if (args.rewatches === false) continue;
      for (const v of e.rewatchViews ?? []) {
        v.diary = fill(v.diary);
        v.edited = stamp;
        touched++;
      }
    }
  }
  if (!touched) throw new Error('Не нашлось ни одного просмотра под эти условия');
  return { record, book, touched };
}

// ------------------------------- добавить -------------------------------

/**
 * Добавить фильм или сериал. Уже есть (тот же id TMDB или название с годом) —
 * отдаётся найденный. Постер, русское название и id TMDB дотянет фоновая
 * дозагрузка приложения: запись встаёт с `enrichTried: false`.
 */
export function addTitle(records, { kind, title, year, tmdb_id, status }, ctx) {
  const movie = kind === 'movie';
  if (!movie && kind !== 'series') throw new Error('kind: movie или series');
  const name = String(title ?? '').trim();
  if (!name) throw new Error('Нужно название');
  const tmdbId = tmdb_id != null ? Number(tmdb_id) : null;
  for (const [key, record] of Object.entries(records)) {
    if (kindOf(key) !== kind) continue;
    if (tmdbId != null && record.tmdbId === tmdbId) return { key, record, created: false };
    const sameName = [record.title, record.ruTitle].map(norm).includes(norm(name));
    if (sameName && (year == null || record.year == null || record.year === Number(year))) {
      return { key, record, created: false };
    }
  }
  const stamp = localIso(ctx.now, ctx.tz);
  const random = Math.random().toString(36).slice(2, 10);
  const cyrillic = /[а-яё]/i.test(name);
  if (movie) {
    const uuid = tmdbId != null ? `tmdb-${tmdbId}` : `c-${random}`;
    const record = {
      uuid,
      title: name,
      ruTitle: cyrillic ? name : null,
      titleLang: cyrillic ? 'ru' : null,
      kpRating: null,
      enrichTried: false,
      year: year != null ? Number(year) : null,
      runtimeMin: null,
      status: status === 'watched' ? 'watched' : status === 'library' ? 'library' : 'watchlist',
      addedAt: stamp,
      viewings: [],
      rewatchCount: 0,
      score: null,
      emotions: [],
      favorite: false,
      lists: [],
      review: null,
      kinopoiskId: null,
      tmdbId,
      posterUrl: null,
    };
    return { key: `m:${uuid}`, record, created: true };
  }
  const id = tmdbId != null ? `tmdb-tv-${tmdbId}` : `c-tv-${random}`;
  const record = {
    tvShowId: id,
    title: name,
    ruTitle: cyrillic ? name : null,
    titleLang: cyrillic ? 'ru' : null,
    episodes: [],
    addedAt: stamp,
    favorite: false,
    watchlist: status !== 'watching',
    dropped: false,
    finished: false,
    totalEpisodes: null,
    year: year != null ? Number(year) : null,
    score: null,
    review: null,
    kinopoiskId: null,
    tmdbId,
    kpRating: null,
    enrichTried: false,
    posterUrl: null,
  };
  return { key: `s:${id}`, record, created: true };
}

// ------------------------------- чтение -------------------------------

/** Просмотры за последние [days] дней, новые сверху. */
export function recent(records, { days = 7, limit = 50 }, ctx) {
  const since = localIso(ctx.now - days * 24 * 3600 * 1000, ctx.tz);
  const out = [];
  for (const [key, record] of Object.entries(records)) {
    const kind = kindOf(key);
    if (kind === 'movie') {
      for (const v of record.viewings ?? []) {
        if (v.date && v.date >= since) {
          out.push({ key, title: titleOf(record), at: v.date, score: v.score ?? null, viewId: v.id, label: null });
        }
      }
    } else if (kind === 'series') {
      for (const e of record.episodes ?? []) {
        const label = `S${e.season}·E${e.number}`;
        const views = [
          { id: e.vid ?? 'f', date: e.watchedAt, score: e.score },
          ...(e.rewatchViews ?? []).map((v) => ({ id: v.id, date: v.date, score: v.score })),
        ];
        for (const v of views) {
          if (v.date && v.date >= since) {
            out.push({ key, title: titleOf(record), at: v.date, score: v.score ?? null, viewId: v.id, label });
          }
        }
      }
    }
  }
  out.sort((a, b) => (a.at < b.at ? 1 : -1));
  return out.slice(0, limit);
}

/** Итоги за период: фильмы, серии, часы у экрана, средняя оценка. */
export function stats(records, { period = 'month' }, ctx) {
  const days = { week: 7, month: 30, year: 365, all: 365 * 100 }[period] ?? 30;
  const items = recent(records, { days, limit: 1e9 }, ctx);
  let movies = 0;
  let episodes = 0;
  let minutes = 0;
  const scores = [];
  for (const item of items) {
    const record = records[item.key];
    if (item.label) {
      episodes++;
      const [, s, n] = item.label.match(/S(\d+)·E(\d+)/);
      const e = findEpisode(record, Number(s), Number(n));
      minutes += e?.runtimeMin ?? 45;
    } else {
      movies++;
      minutes += record.runtimeMin ?? 110;
    }
    if (item.score != null) scores.push(item.score);
  }
  const average = scores.length ? Math.round((scores.reduce((a, b) => a + b, 0) / scores.length) * 100) / 100 : null;
  return { movies, episodes, hours: Math.round(minutes / 6) / 10, average };
}
