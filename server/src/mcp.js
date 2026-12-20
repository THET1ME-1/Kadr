// Коннектор Claude: MCP по Streamable HTTP без состояния. Ссылка
// `/mcp/<ключ>` ведёт в облако аккаунта; каждая правка — одна запись
// `CloudStore.edit` с отменой, после неё открытый телефон получает сигнал.

import {
  addTitle,
  diaryBookSummary,
  deleteView,
  editView,
  findTitles,
  kindOf,
  localIso,
  logEpisodes,
  logMovie,
  recent,
  setDiary,
  setReview,
  setStatus,
  stats,
  titleOf,
  unmarkEpisodes,
} from './library_model.js';

const PROTOCOL_VERSION = '2024-11-05';

const str = (description) => ({ type: 'string', description });
const num = (description) => ({ type: 'number', description });
const KEY = str('Ключ записи из find_titles: m:<uuid> у фильма, s:<id> у сериала');
const DATE = str('Местное время человека: YYYY-MM-DD, YYYY-MM-DD HH:MM, today или yesterday (можно с HH:MM). Без времени — 20:00');

export const TOOLS = [
  {
    name: 'find_titles',
    description: 'Найти фильм или сериал в библиотеке Kadr по названию (русскому или оригинальному). Отдаёт ключи для остальных инструментов.',
    inputSchema: {
      type: 'object',
      properties: { query: str('Название или его часть'), kind: { type: 'string', enum: ['movie', 'series'] } },
      required: ['query'],
    },
  },
  {
    name: 'get_title',
    description: 'Всё о записи: просмотры фильма с id, датами, оценками и заметками; у сериала серии по сезонам с повторами.',
    inputSchema: { type: 'object', properties: { key: KEY }, required: ['key'] },
  },
  {
    name: 'recent',
    description: 'Лента «Просмотрено» за последние дни: фильмы и серии по времени, новые сверху. Тут же видно, какое сейчас время у человека.',
    inputSchema: {
      type: 'object',
      properties: { days: num('Сколько дней назад, по умолчанию 7'), limit: num('Сколько строк, по умолчанию 50') },
    },
  },
  {
    name: 'stats',
    description: 'Итоги: фильмов, серий, часов у экрана, средняя оценка за неделю, месяц, год или всё время.',
    inputSchema: {
      type: 'object',
      properties: { period: { type: 'string', enum: ['week', 'month', 'year', 'all'] } },
    },
  },
  {
    name: 'lists',
    description: 'Свои списки с позициями.',
    inputSchema: { type: 'object', properties: {} },
  },
  {
    name: 'add_title',
    description: 'Добавить фильм или сериал, которого нет в библиотеке. Постер и данные TMDB приложение подтянет само. Если такой уже есть, вернёт его ключ.',
    inputSchema: {
      type: 'object',
      properties: {
        kind: { type: 'string', enum: ['movie', 'series'] },
        title: str('Название, лучше оригинальное или как в TMDB'),
        year: num('Год выхода'),
        tmdb_id: num('id в TMDB, если известен'),
        status: { type: 'string', enum: ['watchlist', 'watched', 'library', 'watching'], description: 'watchlist — в «Буду смотреть» (по умолчанию)' },
      },
      required: ['kind', 'title'],
    },
  },
  {
    name: 'log_movie',
    description: 'Отметить просмотр фильма (пересмотр — тот же вызов).',
    inputSchema: {
      type: 'object',
      properties: { key: KEY, date: DATE, score: num('Оценка 1–10 шагом 0.1'), note: str('Заметка в дневник просмотра') },
      required: ['key'],
    },
  },
  {
    name: 'log_episodes',
    description: 'Отметить серии сезона. Уже просмотренная серия получает пересмотр. Время каждой: dates по порядку, или start и step_minutes, или одна date на все.',
    inputSchema: {
      type: 'object',
      properties: {
        key: KEY,
        season: num('Сезон'),
        episodes: { description: 'Номера: [16, 17] или "16-17" или "1,3,5-7"', anyOf: [{ type: 'array', items: { type: 'number' } }, { type: 'string' }] },
        dates: { type: 'array', items: { type: 'string' }, description: 'Время каждой серии по порядку' },
        start: DATE,
        step_minutes: num('Шаг между сериями, по умолчанию 45'),
        date: DATE,
        scores: { type: 'array', items: { type: 'number' }, description: 'Оценки по порядку, null — без оценки' },
      },
      required: ['key', 'season', 'episodes'],
    },
  },
  {
    name: 'edit_view',
    description: 'Поправить просмотр: дату, оценку, заметку. У фильма нужен view_id, у серии — season, number и view_id (f или пусто — первый просмотр).',
    inputSchema: {
      type: 'object',
      properties: {
        key: KEY,
        view_id: str('id просмотра из get_title'),
        season: num('Сезон серии'),
        number: num('Номер серии'),
        date: DATE,
        score: num('Новая оценка 1–10'),
        clear_score: { type: 'boolean', description: 'Убрать оценку' },
        note: str('Заметка в дневник'),
      },
      required: ['key'],
    },
  },
  {
    name: 'delete_view',
    description: 'Удалить один просмотр. У серии без повторов снимает серию.',
    inputSchema: {
      type: 'object',
      properties: { key: KEY, view_id: str('id просмотра'), season: num('Сезон серии'), number: num('Номер серии') },
      required: ['key'],
    },
  },
  {
    name: 'unmark_episodes',
    description: 'Снять серии целиком со всеми просмотрами.',
    inputSchema: {
      type: 'object',
      properties: { key: KEY, season: num('Сезон'), episodes: { description: 'Номера: [3] или "3-5"', anyOf: [{ type: 'array', items: { type: 'number' } }, { type: 'string' }] } },
      required: ['key', 'season', 'episodes'],
    },
  },
  {
    name: 'set_status',
    description: 'Статус записи: watchlist / not_watchlist, favorite / not_favorite; у сериала ещё dropped / not_dropped, finished / not_finished.',
    inputSchema: {
      type: 'object',
      properties: {
        key: KEY,
        status: { type: 'string', enum: ['watchlist', 'not_watchlist', 'favorite', 'not_favorite', 'dropped', 'not_dropped', 'finished', 'not_finished'] },
      },
      required: ['key', 'status'],
    },
  },
  {
    name: 'set_review',
    description: 'Записать рецензию черновиком (Markdown). Опубликовать её человек может в приложении.',
    inputSchema: { type: 'object', properties: { key: KEY, text: str('Текст рецензии') }, required: ['key', 'text'] },
  },
  {
    name: 'diary_book',
    description: 'Справочник дневника: люди (с кем смотрел) и места, стандартные и свои. Id отсюда подходят для set_diary.',
    inputSchema: { type: 'object', properties: {} },
  },
  {
    name: 'set_diary',
    description: 'Записать в дневник просмотров место и людей (и заметку). Оценки, даты, настроение и прочее не трогаются. У фильма — view_ids или все просмотры; у сериала — season и episodes или все отмеченные серии с повторами. Человек не из справочника заводится по имени.',
    inputSchema: {
      type: 'object',
      properties: {
        key: KEY,
        place: str('Место: home, cinema, guest, trip, id своего места или его название'),
        people: { type: 'array', items: { type: 'string' }, description: 'Люди: id из diary_book или имена' },
        note: str('Заметка, заменит прежнюю'),
        season: num('Только этот сезон'),
        episodes: { description: 'Только эти серии: [1, 2] или "1-5"', anyOf: [{ type: 'array', items: { type: 'number' } }, { type: 'string' }] },
        view_ids: { type: 'array', items: { type: 'string' }, description: 'Только эти просмотры фильма' },
        rewatches: { type: 'boolean', description: 'Повторы серий тоже, по умолчанию да' },
      },
      required: ['key'],
    },
  },
  {
    name: 'list_create',
    description: 'Завести свой список.',
    inputSchema: { type: 'object', properties: { name: str('Название списка') }, required: ['name'] },
  },
  {
    name: 'list_add',
    description: 'Добавить фильм или сериал в список.',
    inputSchema: { type: 'object', properties: { list: str('id или название списка'), key: KEY }, required: ['list', 'key'] },
  },
  {
    name: 'list_remove',
    description: 'Убрать из списка.',
    inputSchema: { type: 'object', properties: { list: str('id или название списка'), key: KEY }, required: ['list', 'key'] },
  },
  {
    name: 'undo',
    description: 'Отменить правку по undo_id из её ответа. Запись, которую человек с тех пор менял, не трогается.',
    inputSchema: { type: 'object', properties: { undo_id: str('undo_id правки') }, required: ['undo_id'] },
  },
];

const fmtDate = (iso) => (iso ? iso.slice(0, 16).replace('T', ' ') : 'без даты');
const fmtScore = (s) => (s == null ? '—' : Number(s).toFixed(1));

/** Дневник просмотра строкой: где, с кем, настроение, заметка. */
function diaryText(diary, book) {
  if (!diary) return '';
  const places = Object.fromEntries(diaryBookSummary(book).places.map((p) => [p.id, p.name]));
  const parts = [];
  if (diary.place) parts.push(places[diary.place] ?? diary.place);
  if (diary.withWhom) parts.push(`с кем: ${diary.withWhom}`);
  if (diary.moods?.length) parts.push(diary.moods.join(''));
  if (diary.note) parts.push(`«${diary.note}»`);
  return parts.length ? ` · ${parts.join(', ')}` : '';
}

function describe(key, record, book) {
  const lines = [`${titleOf(record)}${record.year ? `, ${record.year}` : ''} · ${key}`];
  if (kindOf(key) === 'movie') {
    const flags = [`статус ${record.status}`];
    if (record.favorite) flags.push('избранное');
    if (record.score != null) flags.push(`оценка без просмотра ${fmtScore(record.score)}`);
    lines.push(flags.join(', '));
    const views = [...(record.viewings ?? [])].sort((a, b) => ((a.date ?? '') < (b.date ?? '') ? -1 : 1));
    if (!views.length) lines.push('Просмотров нет');
    views.forEach((v, i) => {
      const extra = [v.drop ? 'брошен' : null, v.pause ? 'на паузе' : null].filter(Boolean);
      lines.push(
        `${i + 1}. ${fmtDate(v.date)} · ${fmtScore(v.score)} · view_id ${v.id}${extra.length ? ` · ${extra.join(', ')}` : ''}${diaryText(v.diary, book)}`,
      );
    });
    if (record.review) lines.push(`Рецензия: ${record.review.slice(0, 300)}`);
    return lines.join('\n');
  }
  const flags = [];
  if (record.watchlist) flags.push('в «Буду смотреть»');
  if (record.dropped) flags.push('брошен');
  if (record.finished) flags.push('досмотрен');
  if (record.favorite) flags.push('избранное');
  if (flags.length) lines.push(flags.join(', '));
  const bySeason = new Map();
  for (const e of record.episodes ?? []) {
    if (!bySeason.has(e.season)) bySeason.set(e.season, []);
    bySeason.get(e.season).push(e);
  }
  if (!bySeason.size) lines.push('Серий не отмечено');
  for (const season of [...bySeason.keys()].sort((a, b) => (a ?? 0) - (b ?? 0))) {
    lines.push(`Сезон ${season}:`);
    for (const e of bySeason.get(season).sort((a, b) => (a.number ?? 0) - (b.number ?? 0))) {
      lines.push(`  E${e.number} · ${fmtDate(e.watchedAt)} · ${fmtScore(e.score)} · view_id ${e.vid ?? 'f'}${diaryText(e.diary, book)}`);
      for (const v of e.rewatchViews ?? []) {
        lines.push(`     повтор · ${fmtDate(v.date)} · ${fmtScore(v.score)} · view_id ${v.id}${diaryText(v.diary, book)}`);
      }
    }
  }
  return lines.join('\n');
}

function listsOf(records) {
  return Object.entries(records)
    .filter(([key, l]) => key.startsWith('l:') && !l.deleted)
    .map(([key, l]) => ({ key, list: l }));
}

function findList(records, ref) {
  const all = listsOf(records);
  const hit = all.find(({ list }) => list.id === ref) ?? all.find(({ list }) => list.name?.toLowerCase() === String(ref).toLowerCase());
  if (!hit) throw new Error(`Нет списка «${ref}». Есть: ${all.map(({ list }) => list.name).join(', ') || 'ни одного'}`);
  return hit;
}

function itemRef(key) {
  if (key.startsWith('m:') || key.startsWith('s:')) return key;
  throw new Error('В список можно положить только фильм (m:) или сериал (s:)');
}

/** Выполнить инструмент над облаком [cloud] (`store`, `notify`). */
export function callTool(cloud, name, args = {}) {
  const store = cloud.store;
  const ctx = { now: Date.now(), tz: Number(store.meta('tz') ?? 0) };
  const records = () => store.all();
  const need = (key) => {
    const hit = store.get(String(key ?? ''));
    if (!hit || hit.data == null) throw new Error(`Нет записи ${key}. Найди её через find_titles`);
    return hit.data;
  };
  const save = (changes, summary) => {
    const undoId = store.edit(changes, 'claude');
    cloud.notify();
    return `${summary}\nundo_id: ${undoId}`;
  };

  switch (name) {
    case 'find_titles': {
      const hits = findTitles(records(), args.query, args.kind).slice(0, 20);
      if (!hits.length) return `Ничего не нашлось по «${args.query}». Можно добавить через add_title.`;
      return hits
        .map(({ key, record }) => {
          const views = kindOf(key) === 'movie' ? `просмотров ${(record.viewings ?? []).length}` : `серий ${(record.episodes ?? []).length}`;
          return `${titleOf(record)}${record.year ? `, ${record.year}` : ''} · ${key} · ${views}`;
        })
        .join('\n');
    }
    case 'get_title':
      return describe(String(args.key), need(args.key), store.get('diary')?.data);
    case 'recent': {
      const rows = recent(records(), { days: Number(args.days ?? 7), limit: Number(args.limit ?? 50) }, ctx);
      const head = `Сейчас у человека: ${fmtDate(localIso(ctx.now, ctx.tz))}`;
      if (!rows.length) return `${head}\nЗа этот срок просмотров нет.`;
      return [
        head,
        ...rows.map((r) => `${fmtDate(r.at)} · ${r.title}${r.label ? ` ${r.label}` : ''} · ${fmtScore(r.score)} · ${r.key} · view_id ${r.viewId}`),
      ].join('\n');
    }
    case 'stats': {
      const s = stats(records(), { period: args.period ?? 'month' }, ctx);
      return `Фильмов: ${s.movies}, серий: ${s.episodes}, часов: ${s.hours}, средняя оценка: ${s.average ?? '—'}`;
    }
    case 'lists': {
      const all = listsOf(records());
      if (!all.length) return 'Своих списков нет.';
      const recs = records();
      return all
        .map(({ list }) => {
          const items = (list.items ?? []).map((ref) => (recs[ref] ? titleOf(recs[ref]) : ref));
          return `${list.name} (${list.id}): ${items.join(', ') || 'пусто'}`;
        })
        .join('\n');
    }
    case 'add_title': {
      const { key, record, created } = addTitle(records(), args, ctx);
      if (!created) return `Уже есть: ${titleOf(record)} · ${key}`;
      return save({ [key]: record }, `Добавлено: ${titleOf(record)} · ${key}`);
    }
    case 'log_movie': {
      if (kindOf(String(args.key)) !== 'movie') throw new Error('log_movie — только для фильмов (m:)');
      const { record, viewId } = logMovie(need(args.key), args, ctx);
      const view = record.viewings.find((v) => v.id === viewId);
      return save({ [args.key]: record }, `Отмечен просмотр «${titleOf(record)}»: ${fmtDate(view.date)}, ${fmtScore(view.score)} · view_id ${viewId}`);
    }
    case 'log_episodes': {
      if (kindOf(String(args.key)) !== 'series') throw new Error('log_episodes — только для сериалов (s:)');
      const { record, added } = logEpisodes(need(args.key), args, ctx);
      const text = added.map((a) => `S${a.season}·E${a.number}${a.rewatch ? ' (пересмотр)' : ''}`).join(', ');
      return save({ [args.key]: record }, `«${titleOf(record)}»: отмечено ${text}`);
    }
    case 'edit_view': {
      const record = editView(need(args.key), args, ctx);
      return save({ [args.key]: record }, `Просмотр «${titleOf(record)}» поправлен`);
    }
    case 'delete_view': {
      const record = deleteView(need(args.key), args);
      return save({ [args.key]: record }, `Просмотр «${titleOf(record)}» удалён`);
    }
    case 'unmark_episodes': {
      const record = unmarkEpisodes(need(args.key), args);
      return save({ [args.key]: record }, `«${titleOf(record)}»: серии сняты`);
    }
    case 'set_status': {
      const key = String(args.key);
      const record = setStatus(need(key), key.slice(0, 1), args, ctx);
      return save({ [key]: record }, `«${titleOf(record)}»: ${args.status}`);
    }
    case 'set_review': {
      const record = setReview(need(args.key), args, ctx);
      return save({ [args.key]: record }, `Рецензия на «${titleOf(record)}» сохранена черновиком`);
    }
    case 'diary_book': {
      const { people, places } = diaryBookSummary(store.get('diary')?.data);
      const who = people.length
        ? people.map((p) => `${p.name} · ${p.id}${p.friend ? ' · друг в Kadr' : ''}`).join('\n')
        : 'никого';
      return `Люди:\n${who}\nМеста:\n${places.map((p) => `${p.name} · ${p.id}`).join('\n')}`;
    }
    case 'set_diary': {
      const key = String(args.key);
      const { record, book, touched } = setDiary(need(key), store.get('diary')?.data, args, ctx);
      const changes = { [key]: record };
      if (book) changes.diary = book;
      return save(changes, `«${titleOf(record)}»: дневник записан в ${touched} просмотрах${book ? ', в справочник добавлен человек' : ''}`);
    }
    case 'list_create': {
      const name = String(args.name ?? '').trim();
      if (!name) throw new Error('Нужно название списка');
      const id = `l${(Date.now() * 1000).toString(36)}`;
      const list = { id, name, items: [], movieUuids: [], public: false, edited: localIso(ctx.now, ctx.tz) };
      return save({ [`l:${id}`]: list }, `Список «${name}» заведён (${id})`);
    }
    case 'list_add':
    case 'list_remove': {
      const recs = records();
      const { key, list } = findList(recs, args.list);
      const ref = itemRef(String(args.key));
      if (!recs[ref]) throw new Error(`Нет записи ${ref}`);
      const items = (list.items ?? []).filter((i) => i !== ref);
      if (name === 'list_add') items.push(ref);
      const next = {
        ...list,
        items,
        movieUuids: items.filter((i) => i.startsWith('m:')).map((i) => i.slice(2)),
        edited: localIso(ctx.now, ctx.tz),
      };
      const verb = name === 'list_add' ? 'добавлено в' : 'убрано из';
      return save({ [key]: next }, `«${titleOf(recs[ref])}» ${verb} «${list.name}»`);
    }
    case 'undo': {
      const result = store.undo(String(args.undo_id ?? ''));
      if (!result) return 'Такой правки нет или её уже отменили.';
      if (result.restored.length) cloud.notify();
      const skipped = result.skipped.length ? `\nНе тронуто, человек менял после правки: ${result.skipped.join(', ')}` : '';
      return `Отменено: ${result.restored.join(', ') || 'ничего'}${skipped}`;
    }
    default:
      throw new Error(`Неизвестный инструмент ${name}`);
  }
}

/** Ответ JSON-RPC или null для уведомлений. */
export function handleRpc(cloud, message) {
  const { id, method, params } = message ?? {};
  const result = (r) => ({ jsonrpc: '2.0', id, result: r });
  switch (method) {
    case 'initialize':
      return result({
        protocolVersion: PROTOCOL_VERSION,
        capabilities: { tools: {} },
        serverInfo: { name: 'kadr', version: '1.0.0' },
        instructions: 'Библиотека просмотров Kadr. Сначала find_titles, потом правка по ключу. Время — местное время человека (см. recent).',
      });
    case 'notifications/initialized':
    case 'notifications/cancelled':
      return null;
    case 'ping':
      return result({});
    case 'tools/list':
      return result({ tools: TOOLS });
    case 'tools/call':
      try {
        const text = callTool(cloud, params?.name, params?.arguments ?? {});
        return result({ content: [{ type: 'text', text }] });
      } catch (e) {
        return result({ content: [{ type: 'text', text: `Ошибка: ${e?.message ?? e}` }], isError: true });
      }
    default:
      if (id == null) return null;
      return { jsonrpc: '2.0', id, error: { code: -32601, message: `Метод не поддерживается: ${method}` } };
  }
}
