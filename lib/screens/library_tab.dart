import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/strings.dart';
import '../models/library_entry.dart';
import '../models/social.dart';
import '../services/actor_search.dart';
import '../services/app_prefs.dart';
import '../services/episode_cache.dart';
import '../services/movie_repository.dart';
import '../services/tmdb_service.dart';
import '../services/store.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../utils/actor_filter.dart';
import '../utils/library_sort.dart';
import '../utils/movie_reviews.dart';
import '../utils/score.dart';
import '../utils/series_finale.dart';
import '../widgets/button_pair.dart';
import '../widgets/empty_state.dart';
import '../widgets/episode_still.dart';
import '../widgets/fit_text.dart';
import '../widgets/floating_nav_bar.dart';
import '../widgets/movie_cards.dart' show droppedBadge, pausedBadge;
import '../widgets/people_row.dart';
import '../widgets/poster.dart';
import '../widgets/pressable.dart';
import '../widgets/reveal.dart';
import '../widgets/settings_kit.dart';
import '../widgets/series_progress.dart';
import '../widgets/undo_snack.dart';
import '../widgets/viewing/drop_parts.dart';
import 'movie_sheet.dart';
import 'series_screen.dart';
import 'series_stats_screen.dart';
import 'social/roulette_screen.dart';
import 'social/readonly_media.dart';
import 'viewing/viewing_host.dart';
import 'viewing/viewing_sheet.dart';
import 'when_watched_sheet.dart';

enum LibraryMode { watched, watchlist }

/// Режим отображения галереи: список / постеры (сетка) / баннеры (широкие).
enum LibraryViewMode { list, posters, banners }

enum _WatchedFilter { all, movies, series }

/// Вкладка библиотеки: «Просмотрено» (карточка на каждый просмотр + сериалы, по
/// месяцам) или «Буду смотреть» (по дате добавления). Поддерживает три режима
/// галереи и сортировку.
class LibraryTab extends StatefulWidget {
  final LibraryMode mode;
  final String query;
  final LibraryViewMode viewMode;

  /// Источник данных. null → своя библиотека (MovieRepository.instance).
  /// Для профиля друга передаётся его read-only MovieRepository.detached.
  final MovieRepository? repository;

  /// Read-only режим (библиотека друга): без выделения/удаления/редактирования;
  /// тап по карточке открывает просмотр без кнопок правки.
  final bool readOnly;

  /// Вызывается по кнопке «Искать по всей базе» из пустого результата поиска.
  final VoidCallback? onSearchEverywhere;

  /// Хозяин чужой библиотеки — подпись к его рецензиям.
  final SocialUser? owner;
  const LibraryTab({
    super.key,
    required this.mode,
    this.query = '',
    this.viewMode = LibraryViewMode.list,
    this.repository,
    this.readOnly = false,
    this.onSearchEverywhere,
    this.owner,
  });

  @override
  State<LibraryTab> createState() => _LibraryTabState();
}

class _LibraryTabState extends State<LibraryTab> {
  _WatchedFilter _filter = _WatchedFilter.all;
  LibSort _sort = LibSort.dateNew;

  /// Фильтр по жанрам (OR) и диапазону года выхода. Метаданные — только у
  /// фильмов, поэтому при активном фильтре сериалы скрываются.
  final Set<String> _genreFilter = {};
  RangeValues? _yearFilter;

  /// Фильтр по актёру. В отличие от жанра и года работает и по сериалам:
  /// совпадение ищется по `tmdbId` из фильмографии TMDB (см. [ActorFilter]).
  ActorFilter? _actorFilter;

  bool get _hasMovieMetaFilter =>
      _genreFilter.isNotEmpty || _yearFilter != null;
  bool get _hasAnyFilter => _hasMovieMetaFilter || _actorFilter != null;

  /// Режим множественного выделения (по долгому нажатию на карточку).
  bool _selecting = false;
  final Set<String> _selected = {};

  /// Ключ → элемент текущего рендера: нужен, чтобы при удалении знать, какой
  /// именно просмотр/сессию убирать (перезаполняется на каждый build).
  final Map<String, _LibEntry> _entryByKey = {};

  /// Мемоизация «Просмотрено»: структура ленты (месяцы→записи) считается только
  /// когда меняются данные (revision), фильтр, сортировка или поиск — а не на
  /// каждый rebuild (переключение вида/вкладок/меню больше не пересчитывает
  /// ленту → без фризов на большой базе).
  int _wmRev = -1;
  _WatchedFilter? _wmFilter;
  LibSort? _wmSort;
  String? _wmQuery;
  String? _wmFilterKey;
  List<_MonthSection>? _wmRender;
  int _wmTotal = 0;

  /// Плоский список строк ленты «Просмотрено» для ЛЕНИВОЙ отрисовки: один
  /// SliverList строит только видимые строки (заголовок/разделитель/карточка/
  /// ряд постеров) вместо сотен sliver'ов по дням истории. Пересобирается только
  /// при смене структуры ленты, вида или числа колонок.
  List<_FeedRow>? _wmRows;
  Object? _rowsFor; // идентичность _wmRender, под которую построены строки
  LibraryViewMode? _rowsMode;
  int _rowsCols = -1;

  /// Мемоизация «Буду смотреть» — по тем же входам (данные/сортировка/поиск/
  /// фильтр). Иначе переключение вида/вкладок каждый раз заново фильтрует и
  /// сортирует список.
  int _wlRev = -1;
  LibSort? _wlSort;
  String? _wlQuery;
  String? _wlFilterKey;
  _WatchedFilter? _wlKind;
  List<_LibEntry>? _wlItems;

  /// id элементов, чья анимация появления уже проигралась. Живёт всё время
  /// жизни вкладки, чтобы при возврате карточки в зону видимости на скролле она
  /// не анимировалась заново (именно это давало лаги прокрутки). См. [Reveal].
  final Set<Object> _revealed = {};

  /// Люди, которых нашёл поиск, и их фильмография: запись проходит поиск и
  /// по названию, и по актёру. Пусто, пока запрос похож на название.
  ActorSearchResult _qActors = ActorSearchResult.empty;
  String _qActorsFor = '';

  @override
  void initState() {
    super.initState();
    _loadSort();
    _lookupActors();
  }

  @override
  void didUpdateWidget(covariant LibraryTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.query.trim() != widget.query.trim()) _lookupActors();
  }

  /// Ищет людей под текущий запрос. Пока ответа нет, лента ищет только по
  /// названию; ответ на устаревший запрос отбрасывается.
  Future<void> _lookupActors() async {
    final q = widget.query.trim();
    _qActorsFor = q;
    // Старый запрос не тянет за собой своих актёров в новый.
    _qActors = ActorSearchResult.empty;
    if (q.isEmpty) return;
    final found = await ActorSearch.lookup(q);
    if (!mounted || _qActorsFor != q || found.people.isEmpty) return;
    setState(() => _qActors = found);
  }

  /// Ключ поиска для мемоизации лент: запрос плюс найденные по нему люди.
  String get _qKey => '$_q#${identityHashCode(_qActors)}';

  /// Стабильный ключ элемента для выделения/удаления.
  String _keyOf(_LibEntry e) {
    if (e.session != null) {
      final s = e.session!;
      return 's:${s.series.tvShowId}:${s.start?.microsecondsSinceEpoch ?? 0}:${s.count}';
    }
    if (e.seriesItem != null) return 'sw:${e.seriesItem!.tvShowId}';
    final m = e.movie!;
    if (widget.mode == LibraryMode.watchlist) return 'wl:${m.uuid}';
    final trace = e.trace == null ? '' : ':p${e.trace}';
    return 'mv:${m.uuid}:${identityHashCode(e.viewing)}$trace';
  }

  void _indexEntries(Iterable<_LibEntry> entries) {
    _entryByKey.clear();
    for (final e in entries) {
      _entryByKey[_keyOf(e)] = e;
    }
    // Выделения, которых больше нет в рендере (например, после сортировки/
    // фильтра), отбрасываем, чтобы счётчик не врал.
    _selected.removeWhere((k) => !_entryByKey.containsKey(k));
    if (_selected.isEmpty) _selecting = false;
  }

  void _onSelect(String key) {
    if (widget.readOnly) return; // в библиотеке друга выделения/удаления нет
    // Вход в мультивыбор (долгий тап) — ощутимый отклик; тап-переключение
    // тиков уже даёт Pressable/ripple карточки.
    if (!_selecting) HapticFeedback.mediumImpact();
    setState(() {
      if (_selected.remove(key)) {
        if (_selected.isEmpty) _selecting = false;
      } else {
        _selected.add(key);
        _selecting = true;
      }
    });
  }

  void _exitSelect() => setState(() {
    _selected.clear();
    _selecting = false;
  });

  /// Унесёт ли выделенное что-то, кроме самих отметок: оценка, дневник и
  /// рецензия живут в просмотре и удаляются вместе с ним.
  bool get _selectionCarriesData {
    for (final k in _selected) {
      final e = _entryByKey[k];
      if (e == null) continue;
      final session = e.session;
      if (session != null) {
        if (session.episodes.any(
          (ep) => ep.score != null || (ep.diary?.isNotEmpty ?? false),
        )) {
          return true;
        }
        continue;
      }
      final m = e.movie, v = e.viewing;
      if (m == null || v == null) continue;
      if (v.score != null ||
          (v.diary?.isNotEmpty ?? false) ||
          reviewOfViewing(m, v.id) != null) {
        return true;
      }
    }
    return false;
  }

  Future<void> _confirmDeleteSelected() async {
    final n = _selected.length;
    if (n == 0) return;
    final scheme = Theme.of(context).colorScheme;
    final watchlist = widget.mode == LibraryMode.watchlist;
    final question = trf(
      watchlist ? 'delete_selected_watchlist' : 'delete_selected_watched',
      {'n': n},
    );
    final losses = !watchlist && _selectionCarriesData;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('delete_selected_title')),
        content: Text(
          losses ? '$question\n\n${tr('delete_selected_losses')}' : question,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: kDroppedColor,
              foregroundColor: Colors.white,
            ),
            child: Text(tr('delete')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    HapticFeedback.mediumImpact();
    final (movieSnaps, seriesSnaps) = await _deleteSelected();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        undoSnackBar(
          text: trf('removed_n', {'n': n}),
          label: tr('undo'),
          backgroundColor: scheme.surfaceContainerHighest,
          onUndo: () => MovieRepository.instance.restoreFromSnapshot(
            movieSnaps,
            seriesSnaps,
          ),
        ),
      );
  }

  /// Удаляет выделенное и возвращает JSON-снимок затронутых фильмов/сериалов,
  /// снятый ДО удаления, — для восстановления кнопкой «Отмена».
  Future<(List<Map<String, dynamic>>, List<Map<String, dynamic>>)>
  _deleteSelected() async {
    final repo = MovieRepository.instance;
    final entries = [
      for (final k in _selected)
        if (_entryByKey[k] != null) _entryByKey[k]!,
    ];
    // Снимок ДО мутаций (объекты записи — те же инстансы, что в репозитории).
    final movieSnaps = <String, Map<String, dynamic>>{};
    final seriesSnaps = <String, Map<String, dynamic>>{};
    for (final e in entries) {
      if (e.session != null) {
        seriesSnaps.putIfAbsent(
          e.session!.series.tvShowId,
          () => e.session!.series.toJson(),
        );
      } else if (e.seriesItem != null) {
        seriesSnaps.putIfAbsent(
          e.seriesItem!.tvShowId,
          () => e.seriesItem!.toJson(),
        );
      } else if (e.movie != null) {
        movieSnaps.putIfAbsent(e.movie!.uuid, () => e.movie!.toJson());
      }
    }
    for (final e in entries) {
      if (e.session != null) {
        final s = e.session!;
        await repo.removeEpisodes(s.series.tvShowId, s.episodes);
      } else if (e.seriesItem != null) {
        // Убрать сериал из «Буду смотреть» (данные не удаляем).
        await repo.toggleSeriesWatchlist(e.seriesItem!.tvShowId);
      } else if (widget.mode == LibraryMode.watchlist) {
        // Сброс статуса «Буду смотреть» (из базы не удаляем).
        await repo.toggleWatchlist(e.movie!.uuid);
      } else if (e.viewing != null) {
        await repo.removeViewing(e.movie!.uuid, e.viewing!);
      }
    }
    if (mounted) {
      setState(() {
        _selected.clear();
        _selecting = false;
      });
    }
    return (movieSnaps.values.toList(), seriesSnaps.values.toList());
  }

  /// Сортировка персистится отдельно на каждую вкладку.
  Future<void> _loadSort() async {
    final raw = await Store.instance.getString('libSort.${widget.mode.name}');
    for (final s in LibSort.values) {
      if (s.name == raw) {
        // До 0.21 один пункт «По оценке» значил разное: в «Просмотрено» — мою
        // оценку, в «Буду смотреть» — рейтинг источника. Теперь это два разных
        // пункта, поэтому сохранённый выбор ведём туда, где человек его видел.
        final restored =
            (s == LibSort.ratingHigh && widget.mode == LibraryMode.watched)
            ? LibSort.scoreHigh
            : s;
        if (mounted) setState(() => _sort = restored);
        return;
      }
    }
  }

  void _setSort(LibSort s) {
    setState(() => _sort = s);
    Store.instance.setString('libSort.${widget.mode.name}', s.name);
  }

  String get _q => widget.query.toLowerCase().trim();

  /// Стабильный ключ активного фильтра (жанры+год) для мемоизации лент. Жанры
  /// сортируем — порядок в Set не гарантирован.
  String get _filterKey {
    final genres = _genreFilter.isEmpty
        ? ''
        : (_genreFilter.toList()..sort()).join(',');
    return '$genres|${_yearFilter?.start.round()}-${_yearFilter?.end.round()}'
        '|${_actorFilter?.personId ?? ''}';
  }

  bool _matchMovie(LibraryMovie m) {
    if (!(_q.isEmpty ||
        m.displayTitle.toLowerCase().contains(_q) ||
        m.title.toLowerCase().contains(_q) ||
        _qActors.matchesMovie(m.tmdbId))) {
      return false;
    }
    if (_genreFilter.isNotEmpty && !m.genres.any(_genreFilter.contains)) {
      return false;
    }
    final actor = _actorFilter;
    if (actor != null && !actor.matchesMovie(m.tmdbId)) return false;
    if (_yearFilter != null) {
      final y = m.year;
      if (y == null ||
          y < _yearFilter!.start.round() ||
          y > _yearFilter!.end.round()) {
        return false;
      }
    }
    return true;
  }

  bool _matchSeries(LibrarySeries s) {
    if (_hasMovieMetaFilter) return false; // жанр/год — метаданные фильмов
    final actor = _actorFilter;
    if (actor != null && !actor.matchesSeries(s.tmdbId)) return false;
    return _q.isEmpty ||
        s.displayTitle.toLowerCase().contains(_q) ||
        s.title.toLowerCase().contains(_q) ||
        _qActors.matchesSeries(s.tmdbId);
  }

  bool _matchEntry(WatchedEntry e) =>
      e.isSeries ? _matchSeries(e.session!.series) : _matchMovie(e.movie!);

  @override
  Widget build(BuildContext context) {
    final repo = widget.repository ?? MovieRepository.instance;
    return PopScope(
      canPop: !_selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _exitSelect();
      },
      child: ListenableBuilder(
        listenable: repo,
        builder: (context, _) {
          final body = widget.mode == LibraryMode.watchlist
              ? _watchlist(repo)
              : _watched(repo);
          // Панель выделения живёт в стабильном слоте (высота анимируется), а
          // список всегда остаётся тем же Expanded — иначе при входе в режим
          // выбора CustomScrollView пересоздавался и «прыгал» к последнему
          // фильму. Теперь позиция прокрутки сохраняется.
          return Column(
            children: [
              AnimatedSize(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOut,
                alignment: Alignment.topCenter,
                child: _selecting
                    ? _selectionBar(context)
                    : const SizedBox(width: double.infinity),
              ),
              Expanded(child: body),
            ],
          );
        },
      ),
    );
  }

  /// Контекстная панель режима выделения: закрыть · счётчик · удалить.
  Widget _selectionBar(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final empty = _selected.isEmpty;
    final actionColor = empty ? scheme.onSurfaceVariant : kDroppedColor;
    return Material(
      color: scheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 6, 8, 6),
        child: Row(
          children: [
            IconButton(
              icon: const Icon(Icons.close_rounded),
              tooltip: tr('cancel'),
              onPressed: _exitSelect,
            ),
            // Счётчик забирает остаток ширины и ужимается сам: с длинным
            // «ausgewählt» на 320 dp ряд иначе не помещался.
            Expanded(
              child: Text(
                trf('n_selected', {'n': _selected.length}),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTheme.displayFont,
                  fontWeight: FontWeight.w800,
                  fontSize: 17,
                  color: scheme.onSurface,
                ),
              ),
            ),
            TextButton.icon(
              onPressed: empty ? null : _confirmDeleteSelected,
              icon: Icon(Icons.delete_outline_rounded, color: actionColor),
              label: Text(
                tr('delete'),
                style: TextStyle(
                  fontFamily: AppTheme.bodyFont,
                  fontWeight: FontWeight.w700,
                  color: actionColor,
                ),
              ),
            ),
            PopupMenuButton<String>(
              enabled: !empty,
              icon: Icon(
                Icons.more_vert_rounded,
                color: scheme.onSurfaceVariant,
              ),
              onSelected: (v) {
                switch (v) {
                  case 'watched':
                    _markSelectedWatched();
                  case 'list':
                    _addSelectedToList();
                  case 'base':
                    _confirmDeleteFromBase();
                }
              },
              itemBuilder: (context) => [
                // «Отметить просмотренными» — только из «Буду смотреть»: фильмы
                // получают просмотр с сегодняшней датой (сериалы пропускаются).
                if (widget.mode == LibraryMode.watchlist)
                  PopupMenuItem(
                    value: 'watched',
                    child: Row(
                      children: [
                        Icon(
                          Icons.check_circle_outline_rounded,
                          size: 20,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 10),
                        Text(tr('mark_watched_selected')),
                      ],
                    ),
                  ),
                PopupMenuItem(
                  value: 'list',
                  child: Row(
                    children: [
                      Icon(
                        Icons.playlist_add_rounded,
                        size: 20,
                        color: scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 10),
                      Text(tr('add_to_list_selected')),
                    ],
                  ),
                ),
                const PopupMenuDivider(),
                PopupMenuItem(
                  value: 'base',
                  child: Row(
                    children: [
                      Icon(
                        Icons.delete_forever_rounded,
                        size: 20,
                        color: scheme.error,
                      ),
                      const SizedBox(width: 10),
                      Text(tr('delete_from_base')),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Полностью удаляет выбранные записи (сериалы/фильмы) из базы — с отменой.
  Future<void> _confirmDeleteFromBase() async {
    final n = _selected.length;
    if (n == 0) return;
    final scheme = Theme.of(context).colorScheme;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(Icons.warning_amber_rounded, color: scheme.error, size: 32),
        title: Text(tr('delete_from_base')),
        content: Text(trf('delete_from_base_n', {'n': n})),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: scheme.error,
              foregroundColor: scheme.onError,
            ),
            child: Text(tr('delete')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    HapticFeedback.mediumImpact();
    final repo = MovieRepository.instance;
    // Собираем уникальные фильмы/сериалы из выделения.
    final movieUuids = <String>{};
    final seriesIds = <String>{};
    for (final k in _selected) {
      final e = _entryByKey[k];
      if (e == null) continue;
      if (e.session != null) {
        seriesIds.add(e.session!.series.tvShowId);
      } else if (e.seriesItem != null) {
        seriesIds.add(e.seriesItem!.tvShowId);
      } else if (e.movie != null) {
        movieUuids.add(e.movie!.uuid);
      }
    }
    final movieSnaps = <Map<String, dynamic>>[];
    final seriesSnaps = <Map<String, dynamic>>[];
    for (final id in seriesIds) {
      final snap = await repo.deleteSeries(id);
      if (snap != null) seriesSnaps.add(snap);
    }
    for (final uuid in movieUuids) {
      final snap = await repo.deleteMovie(uuid);
      if (snap != null) movieSnaps.add(snap);
    }
    if (!mounted) return;
    setState(() {
      _selected.clear();
      _selecting = false;
    });
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        undoSnackBar(
          text: trf('deleted_n_from_base', {
            'n': movieSnaps.length + seriesSnaps.length,
          }),
          label: tr('undo'),
          onUndo: () => repo.restoreFromSnapshot(movieSnaps, seriesSnaps),
        ),
      );
  }

  /// Уникальные uuid ФИЛЬМОВ в выделении. Сериалы для групповых действий
  /// «просмотрено»/«в список» не подходят (списки — по фильмам, а целый сериал
  /// «просмотренным» без списка серий не отметить) — их пропускаем.
  List<String> _selectedMovieUuids() {
    final seen = <String>{};
    final out = <String>[];
    for (final k in _selected) {
      final m = _entryByKey[k]?.movie;
      if (m != null && seen.add(m.uuid)) out.add(m.uuid);
    }
    return out;
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(content: Text(text), behavior: SnackBarBehavior.floating),
      );
  }

  /// Групповая отметка «просмотрено сегодня» для выбранных фильмов. Без диалога —
  /// действие обратимо кнопкой «Отменить» (снимок берётся до мутаций).
  Future<void> _markSelectedWatched() async {
    final repo = MovieRepository.instance;
    final uuids = _selectedMovieUuids();
    if (uuids.isEmpty) {
      _snack(tr('batch_no_movies'));
      return;
    }
    final snaps = <Map<String, dynamic>>[];
    for (final uuid in uuids) {
      final m = repo.byUuid(uuid);
      if (m != null) snaps.add(m.toJson());
    }
    final today = DateTime.now();
    for (final uuid in uuids) {
      await repo.addViewing(uuid, today);
    }
    if (!mounted) return;
    setState(() {
      _selected.clear();
      _selecting = false;
    });
    HapticFeedback.mediumImpact();
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        undoSnackBar(
          text: trf('batch_marked_watched', {'n': uuids.length}),
          label: tr('undo'),
          onUndo: () => repo.restoreFromSnapshot(snaps, const []),
        ),
      );
  }

  /// Групповое добавление выбранных фильмов в список: нижняя панель с
  /// существующими списками и полем создания нового.
  Future<void> _addSelectedToList() async {
    final repo = MovieRepository.instance;
    final uuids = _selectedMovieUuids();
    if (uuids.isEmpty) {
      _snack(tr('batch_no_movies'));
      return;
    }
    final scheme = Theme.of(context).colorScheme;
    final ctl = TextEditingController();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: scheme.surfaceContainer,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheet) {
          final lists = repo.lists;
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(sheetCtx).viewInsets.bottom,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 12),
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: scheme.outlineVariant,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 14, 24, 6),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        tr('add_to_list_selected'),
                        style: TextStyle(
                          fontFamily: AppTheme.displayFont,
                          fontWeight: FontWeight.w800,
                          fontSize: 18,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                  ),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        if (lists.isEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
                            child: Text(
                              tr('no_lists_yet'),
                              style: TextStyle(
                                fontFamily: AppTheme.bodyFont,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        for (final l in lists)
                          ListTile(
                            leading: Icon(
                              Icons.playlist_add_check_rounded,
                              color: scheme.primary,
                            ),
                            title: Text(
                              l.name,
                              style: const TextStyle(
                                fontFamily: AppTheme.bodyFont,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            onTap: () {
                              Navigator.pop(sheetCtx);
                              _applyAddToList(l.id, uuids);
                            },
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: ctl,
                            decoration: InputDecoration(
                              hintText: tr('new_list'),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        FilledButton(
                          onPressed: () {
                            final name = ctl.text.trim();
                            if (name.isEmpty) return;
                            Navigator.pop(sheetCtx);
                            _applyAddToList(name, uuids, create: true);
                          },
                          child: Text(tr('create')),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// Добавляет фильмы в список [listOrName] — id списка, а с [create] имя
  /// нового. Добавляет только тех, кого там ещё нет, — чтобы не снять уже
  /// добавленных.
  Future<void> _applyAddToList(
    String listOrName,
    List<String> uuids, {
    bool create = false,
  }) async {
    final repo = MovieRepository.instance;
    final id =
        create ? (await repo.createList(listOrName)).id : listOrName;
    for (final uuid in uuids) {
      if (!repo.listById(id)!.items.contains(movieRef(uuid))) {
        await repo.toggleInList(id, movieRef(uuid));
      }
    }
    if (!mounted) return;
    setState(() {
      _selected.clear();
      _selecting = false;
    });
    HapticFeedback.mediumImpact();
    _snack(trf('batch_added_to_list',
        {'name': repo.listById(id)!.name, 'n': uuids.length}));
  }

  /// Пустой результат: если это ПОИСК (query не пуст) — предлагаем искать по
  /// всей базе (TMDB); иначе обычная заглушка раздела.
  Widget _emptyView(Widget fallback) {
    if (_q.isEmpty || widget.onSearchEverywhere == null) return fallback;
    final scheme = Theme.of(context).colorScheme;
    final people = _qActors.people;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Человек нашёлся, но в этой ленте его фильмов нет: ряд остаётся,
            // по тапу видна вся его фильмография.
            if (people.isNotEmpty) ...[
              PeopleRow(people: people),
              const SizedBox(height: 28),
            ],
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.travel_explore_rounded,
                    size: 56,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    trf('search_local_empty', {'q': widget.query.trim()}),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AppTheme.bodyFont,
                      fontSize: 14,
                      height: 1.35,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    onPressed: widget.onSearchEverywhere,
                    icon: const Icon(Icons.search_rounded),
                    label: Text(tr('search_all_db')),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // --------------------------- «Буду смотреть» ---------------------------

  Widget _watchlist(MovieRepository repo) {
    // Фильтр+сортировку считаем только при изменении данных/поиска/сортировки/
    // фильтра — не на каждый rebuild (переключение вида/вкладок больше не
    // пересчитывает список).
    final rev = repo.revision;
    if (_wlItems == null ||
        _wlRev != rev ||
        _wlSort != _sort ||
        _wlQuery != _qKey ||
        _wlFilterKey != _filterKey ||
        _wlKind != _filter) {
      // Фильмы и сериалы сортируются ОДНИМ списком. Раньше сериалы дописывались
      // в конец и у большой библиотеки прятались за сотнями фильмов.
      _wlItems = sortLibrary(
        [
          if (_filter != _WatchedFilter.series)
            for (final m in repo.watchlist.where(_matchMovie))
              _LibEntry.movie(m),
          if (_filter != _WatchedFilter.movies)
            for (final s in repo.watchlistSeries.where(_matchSeries))
              _LibEntry.series(s),
        ],
        _sortKeys,
        _sort,
      );
      _wlRev = rev;
      _wlSort = _sort;
      _wlQuery = _qKey;
      _wlFilterKey = _filterKey;
      _wlKind = _filter;
    }
    final entries = _wlItems!;
    if (entries.isEmpty) {
      return _emptyView(
        EmptyState(
          icon: Icons.bookmark_rounded,
          title: tr('nav_watchlist'),
          subtitle: tr('lib_empty_watchlist'),
        ),
      );
    }
    _indexEntries(entries);
    return LayoutBuilder(
      builder: (context, c) {
        final g = _grid(c.maxWidth);
        return CustomScrollView(
          slivers: [
            SliverToBoxAdapter(child: _filterBar()),
            if (_q.isNotEmpty && _qActors.people.isNotEmpty)
              SliverToBoxAdapter(child: PeopleRow(people: _qActors.people)),
            SliverToBoxAdapter(child: _countHeader(context, entries.length)),
            ..._entrySlivers(entries, g),
            SliverToBoxAdapter(
              child: SizedBox(height: bottomListTail(context)),
            ),
          ],
        );
      },
    );
  }

  /// Поля сортировки записи — у фильма и сериала они называются по-разному.
  SortKeys _sortKeys(_LibEntry e) {
    final m = e.movie;
    if (m != null) {
      return SortKeys(
        title: m.displayTitle,
        year: m.year,
        rating: m.kpRating,
        score: m.currentScore,
        runtimeMin: m.runtimeMin,
        addedAt: m.addedAt,
      );
    }
    final s = e.seriesItem!;
    // Длительности у сериала нет — в сортировке по времени он уходит вниз.
    return SortKeys(
      title: s.displayTitle,
      year: s.year,
      rating: s.kpRating,
      score: s.displayScore,
      addedAt: s.addedAt,
    );
  }

  // ----------------------------- «Просмотрено» -----------------------------

  Widget _watched(MovieRepository repo) {
    // Пересчитываем структуру ленты только при изменении данных/фильтра/
    // сортировки/поиска. На переключение вида/вкладок/меню — берём готовое.
    final rev = repo.revision;
    if (_wmRender == null ||
        _wmRev != rev ||
        _wmFilter != _filter ||
        _wmSort != _sort ||
        _wmQuery != _qKey ||
        _wmFilterKey != _filterKey) {
      _computeWatched(repo);
      _wmRev = rev;
      _wmFilter = _filter;
      _wmSort = _sort;
      _wmQuery = _qKey;
      _wmFilterKey = _filterKey;
    }
    final total = _wmTotal;

    return LayoutBuilder(
      builder: (context, c) {
        final g = _grid(c.maxWidth);
        final rows = total == 0 ? const <_FeedRow>[] : _watchedRows(g.cols);
        return CustomScrollView(
          slivers: [
            SliverToBoxAdapter(child: _filterBar()),
            // При пустой выдаче ряд рисует сама заглушка.
            if (_q.isNotEmpty && _qActors.people.isNotEmpty && total > 0)
              SliverToBoxAdapter(child: PeopleRow(people: _qActors.people)),
            if (total == 0)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _emptyView(
                  EmptyState(
                    icon: Icons.check_circle_rounded,
                    title: tr('nav_watched'),
                    subtitle: tr('lib_empty_watched'),
                  ),
                ),
              )
            else ...[
              SliverToBoxAdapter(child: _countHeader(context, total)),
              // ОДИН ленивый список на всю ленту: Flutter строит только видимые
              // строки. Раньше на каждый день истории создавался отдельный sliver
              // (сотни разом) — отсюда фризы при смене вида/вкладки на большой базе.
              SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, i) => _buildFeedRow(rows[i], g),
                  childCount: rows.length,
                ),
              ),
              SliverToBoxAdapter(
                child: SizedBox(height: bottomListTail(context)),
              ),
            ],
          ],
        );
      },
    );
  }

  /// Плоский список строк ленты (мемо по структуре/виду/колонкам).
  List<_FeedRow> _watchedRows(int cols) {
    if (_wmRows == null ||
        !identical(_rowsFor, _wmRender) ||
        _rowsMode != widget.viewMode ||
        _rowsCols != cols) {
      _wmRows = _buildFeedRows(cols);
      _rowsFor = _wmRender;
      _rowsMode = widget.viewMode;
      _rowsCols = cols;
    }
    return _wmRows!;
  }

  List<_FeedRow> _buildFeedRows(int cols) {
    final rows = <_FeedRow>[];
    // Строки заходов только в списке: в постерах и баннерах их не видно.
    final list = widget.viewMode == LibraryViewMode.list;
    List<_LibEntry> shown(List<_LibEntry> es) => list
        ? es
        : [
            for (final e in es)
              if (e.trace == null) e,
          ];
    void addEntries(List<_LibEntry> entries) {
      if (widget.viewMode == LibraryViewMode.posters) {
        for (var i = 0; i < entries.length; i += cols) {
          final end = (i + cols < entries.length) ? i + cols : entries.length;
          rows.add(_FeedGrid(entries.sublist(i, end)));
        }
      } else {
        for (final e in entries) {
          rows.add(_FeedItem(e));
        }
      }
    }

    for (final section in _wmRender!) {
      if (section.month != null) {
        final days = [
          for (final day in section.days!)
            if (shown(day.value).isNotEmpty)
              MapEntry(day.key, shown(day.value)),
        ];
        if (days.isEmpty) continue;
        rows.add(_FeedMonth(section.month!));
        for (final day in days) {
          rows.add(_FeedDay(day.key));
          addEntries(day.value);
        }
      } else {
        addEntries(shown(section.entries));
      }
    }
    return rows;
  }

  Widget _buildFeedRow(_FeedRow row, ({int cols, double w, double tileH}) g) {
    switch (row) {
      case _FeedMonth(:final month):
        return _monthHeader(context, month);
      case _FeedDay(:final day):
        return _dayDivider(context, day);
      case _FeedItem(:final entry):
        if (widget.viewMode == LibraryViewMode.banners) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Reveal(
              group: _revealed,
              id: _keyOf(entry),
              child: _bannerFor(entry),
            ),
          );
        }
        // list — карточки уже содержат свои отступы и Reveal внутри.
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: _rowFor(entry),
        );
      case _FeedGrid(:final entries):
        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < g.cols; i++) ...[
                if (i > 0) const SizedBox(width: 12),
                SizedBox(
                  width: g.w,
                  child: i < entries.length
                      ? Reveal(
                          group: _revealed,
                          id: _keyOf(entries[i]),
                          child: _posterFor(entries[i], g.w),
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        );
    }
  }

  /// Тяжёлый расчёт ленты «Просмотрено» (мемоизируется, см. поля _wm*).
  void _computeWatched(MovieRepository repo) {
    // По дате — помесячная разбивка (+ дни внутри месяца); иначе — плоский
    // отсортированный список без заголовков.
    final grouped = _sort == LibSort.dateNew || _sort == LibSort.dateOld;
    final groups = [
      for (final g in repo.watchedEntriesByMonth(
        movies: _filter != _WatchedFilter.series,
        series: _filter != _WatchedFilter.movies,
        // Строки заходов «начал» и «продолжил» живут только в ленте по
        // датам: в других сортировках им не место.
        traces: grouped,
      ))
        if (g.value.any(_matchEntry))
          MapEntry(g.key, g.value.where(_matchEntry).toList()),
    ];
    // Строки заходов не просмотры: в счётчик не идут.
    _wmTotal = groups.fold<int>(
      0,
      (s, g) => s + g.value.where((e) => e.part == null).length,
    );
    if (grouped) {
      final gs = [
        for (final g in groups)
          MapEntry<DateTime, List<_LibEntry>>(g.key, [
            for (final e in g.value) _entry(e),
          ]),
      ];
      final ordered = _sort == LibSort.dateOld ? gs.reversed.toList() : gs;
      if (_sort == LibSort.dateOld) {
        for (final g in ordered) {
          g.value.sort(
            (a, b) => (a.date ?? DateTime(0)).compareTo(b.date ?? DateTime(0)),
          );
        }
      }
      // Дни считаем здесь (в мемо), чтобы build не делал этого на каждый кадр.
      _wmRender = [
        for (final g in ordered)
          _MonthSection(g.key, _groupByDay(g.value), g.value),
      ];
    } else {
      final flat = <_LibEntry>[
        for (final g in groups)
          for (final e in g.value) _entry(e),
      ];
      _sortEntries(flat);
      _wmRender = [_MonthSection(null, null, flat)];
    }
    _indexEntries([for (final s in _wmRender!) ...s.entries]);
  }

  _LibEntry _entry(WatchedEntry e) {
    if (e.isSeries) return _LibEntry.session(e.session!);
    final movie = e.movie!;
    final viewing = e.viewing!;
    // Номер просмотра — по дате, как в карточке фильма. Брошенные попытки
    // номера не получают и пересмотром не считаются.
    final ordinal = movie.fullOrdinalOf(viewing);
    final rewatchNum = (movie.isRewatched && ordinal > 1) ? ordinal : null;
    return _LibEntry.movie(
      movie,
      viewing: viewing,
      rewatchNumber: rewatchNum,
      trace: e.part,
    );
  }

  void _sortEntries(List<_LibEntry> l) {
    const last = 1 << 30; // запись без длительности — в самый низ
    switch (_sort) {
      case LibSort.ratingHigh:
        l.sort((a, b) => (b.rating ?? -1).compareTo(a.rating ?? -1));
      case LibSort.scoreHigh:
        l.sort((a, b) => (b.score ?? -1).compareTo(a.score ?? -1));
      case LibSort.runtimeLong:
        l.sort((a, b) => (b.runtimeMin ?? -1).compareTo(a.runtimeMin ?? -1));
      case LibSort.runtimeShort:
        l.sort(
          (a, b) => (a.runtimeMin ?? last).compareTo(b.runtimeMin ?? last),
        );
      case LibSort.titleAz:
        l.sort(
          (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        );
      case LibSort.yearNew:
        l.sort((a, b) => (b.year ?? 0).compareTo(a.year ?? 0));
      default:
        break;
    }
  }

  // ------------------------------- элементы -------------------------------

  ({int cols, double w, double tileH}) _grid(double maxWidth) {
    const spacing = 12.0;
    const pad = 24.0; // 12 слева + 12 справа
    final avail = maxWidth - pad;
    final cols = (avail / 128).floor().clamp(2, 6);
    final w = (avail - spacing * (cols - 1)) / cols;
    final tileH = w * 1.5 + 52;
    return (cols: cols, w: w, tileH: tileH);
  }

  List<Widget> _entrySlivers(
    List<_LibEntry> entries,
    ({int cols, double w, double tileH}) g,
  ) {
    switch (widget.viewMode) {
      case LibraryViewMode.list:
        return [
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, i) => _rowFor(entries[i]),
                childCount: entries.length,
              ),
            ),
          ),
        ];
      case LibraryViewMode.banners:
        return [
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, i) => Reveal(
                  group: _revealed,
                  id: _keyOf(entries[i]),
                  child: _bannerFor(entries[i]),
                ),
                childCount: entries.length,
              ),
            ),
          ),
        ];
      case LibraryViewMode.posters:
        return [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
            sliver: SliverGrid(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: g.cols,
                crossAxisSpacing: 12,
                mainAxisSpacing: 16,
                mainAxisExtent: g.tileH,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, i) => Reveal(
                  group: _revealed,
                  id: _keyOf(entries[i]),
                  delay: Duration(milliseconds: (i % g.cols) * 40),
                  child: _posterFor(entries[i], g.w),
                ),
                childCount: entries.length,
              ),
            ),
          ),
        ];
    }
  }

  /// Открыть фильм: своя библиотека — редактируемый лист; библиотека друга —
  /// read-only просмотр (без кнопок правки).
  void _openMovie(LibraryMovie m, {String? heroTag}) {
    if (widget.readOnly) {
      showReadonlyMovieSheet(
        context,
        m,
        author: widget.owner,
        repo: widget.repository,
      );
    } else {
      showMovieSheet(context, m, heroTag: heroTag);
    }
  }

  /// Открыть сериал: свой — экран сериала; друга — read-only просмотр.
  void _openSeries(LibrarySeries s, {String? heroTag}) {
    if (widget.readOnly) {
      showReadonlySeriesSheet(
        context,
        s,
        author: widget.owner,
        repo: widget.repository,
      );
    } else {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => SeriesScreen(series: s, heroTag: heroTag),
        ),
      );
    }
  }

  /// Кинорулетка с тем списком, который человек сейчас видит: фильтр, поиск и
  /// сегмент «Фильмы/Сериалы» уже применены, сериалы тоже участвуют.
  void _openRoulette() {
    final pool = [
      for (final e in _wlItems ?? const <_LibEntry>[])
        if (e.movie != null)
          RoulettePick.movie(e.movie!)
        else if (e.seriesItem != null)
          RoulettePick.series(e.seriesItem!),
    ];
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => RouletteScreen(pool: pool)));
  }

  Widget _rowFor(_LibEntry e) {
    final key = _keyOf(e);
    final tag = 'poster-$key'; // уникальный тег shared-element (Hero)
    final sel = _selected.contains(key);
    // Режим «Дневник»: доступен в СВОЕЙ библиотеке (не read-only друга).
    final diaryOn = AppPrefs.instance.diaryEnabled && !widget.readOnly;
    if (e.session != null) {
      // Сессия в ленте — из копий эпизодов, каждая копия знает свой просмотр.
      // Дневник сессии — дневник просмотра её первой серии: у сессии из
      // пересмотров это пересмотр, а не первый просмотр серии.
      final firstEp = e.session!.episodes.isNotEmpty
          ? e.session!.episodes.first
          : null;
      final viewId = firstEp?.eventViewId;
      final canDiary =
          diaryOn &&
          firstEp?.season != null &&
          firstEp?.number != null &&
          viewId != null;
      return _SeriesSessionCard(
        session: e.session!,
        selecting: _selecting,
        selected: sel,
        onSelect: () => _onSelect(key),
        readOnly: widget.readOnly,
        onOpen: () => _openSeries(e.session!.series, heroTag: tag),
        revealGroup: _revealed,
        revealId: key,
        heroTag: tag,
        diary: firstEp?.diary,
        onDiary: canDiary
            ? () => showViewingSheet(
                context,
                EpisodeViewingHost(
                  e.session!.series.tvShowId,
                  firstEp!.season!,
                  firstEp.number!,
                ),
                viewId: viewId,
                openDiary: true,
              )
            : null,
      );
    }
    if (e.seriesItem != null) {
      return _WatchlistSeriesRow(
        series: e.seriesItem!,
        selecting: _selecting,
        selected: sel,
        onSelect: () => _onSelect(key),
        onOpen: () => _openSeries(e.seriesItem!, heroTag: tag),
        revealGroup: _revealed,
        revealId: key,
        heroTag: tag,
      );
    }
    if (e.trace != null && e.viewing != null) {
      return _TraceRow(
        movie: e.movie!,
        viewing: e.viewing!,
        part: e.trace!,
        onOpen: _selecting ? null : () => _openMovie(e.movie!),
        revealGroup: _revealed,
        revealId: key,
      );
    }
    final paused = e.viewing?.isPaused ?? false;
    return _MovieRow(
      movie: e.movie!,
      viewing: e.viewing,
      rewatchNumber: e.rewatchNumber,
      selecting: _selecting,
      selected: sel,
      onSelect: () => _onSelect(key),
      onOpen: () => _openMovie(e.movie!, heroTag: tag),
      // Кружок у начатого сразу открывает «Когда досмотрели?».
      onFinish: paused && !widget.readOnly
          ? () => showFinishSheet(context, e.movie!, e.viewing!)
          : null,
      revealGroup: _revealed,
      revealId: key,
      heroTag: tag,
      diary: e.viewing?.diary,
      // Значок дневника открывает окно просмотра сразу с раскрытым дневником.
      onDiary: (diaryOn && e.viewing != null)
          ? () => showViewingSheet(
              context,
              MovieViewingHost(e.movie!.uuid),
              viewId: e.viewing!.id,
              openDiary: true,
            )
          : null,
    );
  }

  Widget _posterFor(_LibEntry e, double w) {
    final key = _keyOf(e);
    final tag = 'poster-$key';
    final sel = _selected.contains(key);
    if (e.session != null) {
      final s = e.session!.series;
      return _PosterCell(
        title: s.displayTitle,
        posterUrl: s.displayPoster,
        width: w,
        score: e.session!.avgScore ?? e.session!.series.displayScore,
        favorite: s.favorite,
        series: true,
        youtube: s.isYouTube,
        dropped: s.dropped,
        selecting: _selecting,
        selected: sel,
        episodesSeen: s.episodesSeen,
        totalEpisodes: seriesRun(s) == SeriesRun.caughtUp
            ? s.air?.aired
            : s.totalEpisodes,
        run: seriesRun(s),
        onSelect: () => _onSelect(key),
        onTap: () => _openSeries(s, heroTag: tag),
        heroTag: tag,
      );
    }
    if (e.seriesItem != null) {
      final s = e.seriesItem!;
      return _PosterCell(
        title: s.displayTitle,
        posterUrl: s.displayPoster,
        width: w,
        score: null,
        favorite: s.favorite,
        series: true,
        youtube: s.isYouTube,
        dropped: s.dropped,
        selecting: _selecting,
        selected: sel,
        onSelect: () => _onSelect(key),
        onTap: () => _openSeries(s, heroTag: tag),
        heroTag: tag,
      );
    }
    final m = e.movie!;
    return _PosterCell(
      title: m.displayTitle,
      posterUrl: m.displayPoster,
      width: w,
      score: e.viewing != null ? m.scoreOf(e.viewing!) : null,
      favorite: m.favorite,
      dropped: e.viewing?.drop != null,
      paused: e.viewing?.isPaused ?? false,
      selecting: _selecting,
      selected: sel,
      onSelect: () => _onSelect(key),
      onTap: () => _openMovie(m, heroTag: tag),
      heroTag: tag,
    );
  }

  Widget _bannerFor(_LibEntry e) {
    final key = _keyOf(e);
    final sel = _selected.contains(key);
    if (e.session != null) {
      final s = e.session!.series;
      return _BannerCell(
        title: s.displayTitle,
        posterUrl: s.displayPoster,
        subtitle:
            '${e.session!.rangeLabel} · ${e.session!.count} '
            '${s.isYouTube ? tr('yt_issues_short') : 'сер.'}',
        score: e.session!.avgScore ?? e.session!.series.displayScore,
        favorite: s.favorite,
        series: true,
        youtube: s.isYouTube,
        dropped: s.dropped,
        selecting: _selecting,
        selected: sel,
        onSelect: () => _onSelect(key),
        onTap: () => _openSeries(s),
      );
    }
    if (e.seriesItem != null) {
      final s = e.seriesItem!;
      return _BannerCell(
        title: s.displayTitle,
        posterUrl: s.displayPoster,
        subtitle: tr('act_watchlist'),
        score: null,
        favorite: s.favorite,
        series: true,
        youtube: s.isYouTube,
        dropped: s.dropped,
        selecting: _selecting,
        selected: sel,
        onSelect: () => _onSelect(key),
        onTap: () => _openSeries(s),
      );
    }
    final m = e.movie!;
    final date = e.viewing?.date;
    return _BannerCell(
      title: m.displayTitle,
      posterUrl: m.displayPoster,
      subtitle: [
        if (m.year != null) '${m.year}',
        if (date != null) dateExactWithTime(date),
      ].join(' · '),
      score: e.viewing != null ? m.scoreOf(e.viewing!) : null,
      favorite: m.favorite,
      dropped: e.viewing?.drop != null,
      paused: e.viewing?.isPaused ?? false,
      selecting: _selecting,
      selected: sel,
      onSelect: () => _onSelect(key),
      onTap: () => _openMovie(m),
    );
  }

  // ------------------------------- шапки -------------------------------

  Widget _filterBar() {
    final scheme = Theme.of(context).colorScheme;
    final segs = [
      (_WatchedFilter.all, tr('filter_all')),
      (_WatchedFilter.movies, tr('filter_movies')),
      (_WatchedFilter.series, tr('filter_series')),
    ];
    // Обычная ширина вкладки: подпись плюс поля по 18 dp.
    final labelStyle = DefaultTextStyle.of(context).style.merge(_segLabel);
    final scaler = MediaQuery.textScalerOf(context);
    final natural = [
      for (final s in segs) textWidth(s.$2, labelStyle, scaler: scaler) + 36,
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 2),
      child: Row(
        children: [
          // Три вкладки всегда видны целиком. Есть место — каждая своей
          // обычной ширины; на узком телефоне ужимаются вместе, по доле
          // своей подписи, а не уезжают за край прокрутки.
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: natural.fold<double>(8, (a, b) => a + b),
                ),
                // Подложка без обводки — как у поля поиска; выбранная вкладка
                // залита активным цветом темы (как кнопка «Добавить»).
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Row(
                    children: [
                      for (var i = 0; i < segs.length; i++)
                        _segChip(
                          scheme,
                          segs[i].$1,
                          segs[i].$2,
                          flex: natural[i].round(),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 2),
          if (widget.mode == LibraryMode.watchlist && !widget.readOnly)
            IconButton(
              icon: const Icon(Icons.casino_rounded),
              tooltip: tr('roulette_title'),
              visualDensity: _barDensity,
              onPressed: _openRoulette,
            ),
          _filterButton(),
          _sortButton(),
        ],
      ),
    );
  }

  static const _segLabel = TextStyle(
    fontFamily: AppTheme.bodyFont,
    fontWeight: FontWeight.w700,
    fontSize: 13.5,
  );

  /// Значки рядом с вкладками на узком телефоне плотнее (40 dp вместо 48):
  /// так вкладкам остаётся место под подписи.
  VisualDensity get _barDensity => MediaQuery.sizeOf(context).width < 400
      ? VisualDensity.compact
      : VisualDensity.standard;

  /// [flex] — обычная ширина вкладки: «Все» не забирает треть ряда у
  /// «Сериалов», когда ряд ужимается.
  Widget _segChip(
    ColorScheme scheme,
    _WatchedFilter val,
    String label, {
    required int flex,
  }) {
    final selected = _filter == val;
    return Expanded(
      flex: flex,
      child: GestureDetector(
        onTap: () => setState(() => _filter = val),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
          decoration: BoxDecoration(
            // Тот же цвет, что у primary-действий приложения (FAB «Добавить»).
            color: selected ? scheme.primaryContainer : Colors.transparent,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Center(
            heightFactor: 1,
            child: FitText(
              label,
              style: _segLabel.copyWith(
                color: selected
                    ? scheme.onPrimaryContainer
                    : scheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _sortButton() => PopupMenuButton<LibSort>(
    icon: const Icon(Icons.sort_rounded),
    tooltip: tr('sort'),
    style: ButtonStyle(visualDensity: _barDensity),
    onSelected: _setSort,
    itemBuilder: (context) => [
      for (final s in LibSort.values)
        PopupMenuItem(
          value: s,
          child: Row(
            children: [
              Text(_sortLabel(s)),
              if (_sort == s) ...[
                const Spacer(),
                Icon(
                  Icons.check_rounded,
                  size: 18,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ],
            ],
          ),
        ),
    ],
  );

  String _sortLabel(LibSort s) => switch (s) {
    LibSort.dateNew => tr('sort_date_new'),
    LibSort.dateOld => tr('sort_date_old'),
    LibSort.ratingHigh => tr('sort_rating'),
    LibSort.scoreHigh => tr('sort_my_score'),
    LibSort.runtimeLong => tr('sort_runtime_long'),
    LibSort.runtimeShort => tr('sort_runtime_short'),
    LibSort.titleAz => tr('sort_title'),
    LibSort.yearNew => tr('sort_year'),
  };

  /// Кнопка фильтров с точкой-индикатором, когда фильтр активен.
  Widget _filterButton() {
    final scheme = Theme.of(context).colorScheme;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        IconButton(
          icon: const Icon(Icons.tune_rounded),
          tooltip: tr('filters'),
          visualDensity: _barDensity,
          onPressed: _openFilterSheet,
        ),
        if (_hasAnyFilter)
          Positioned(
            right: _barDensity == VisualDensity.compact ? 6 : 8,
            top: _barDensity == VisualDensity.compact ? 6 : 8,
            child: Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: scheme.primary,
                shape: BoxShape.circle,
                border: Border.all(color: scheme.surface, width: 1.5),
              ),
            ),
          ),
      ],
    );
  }

  /// Нижний лист фильтров: жанры (мультивыбор) + диапазон года выхода.
  void _openFilterSheet() {
    final repo = widget.repository ?? MovieRepository.instance;
    final scheme = Theme.of(context).colorScheme;
    final counts = <String, int>{};
    int? minY, maxY;
    for (final m in repo.movies) {
      for (final g in m.genres) {
        counts[g] = (counts[g] ?? 0) + 1;
      }
      final y = m.year;
      if (y != null && y > 1000) {
        minY = (minY == null || y < minY) ? y : minY;
        maxY = (maxY == null || y > maxY) ? y : maxY;
      }
    }
    final genres = counts.keys.toList()
      ..sort((a, b) => counts[b]!.compareTo(counts[a]!));
    final hasYears = minY != null && maxY != null && maxY > minY;
    final loY = (minY ?? 1950).toDouble();
    final hiY = (maxY ?? DateTime.now().year).toDouble();

    final sel = {..._genreFilter};
    var actor = _actorFilter;
    var range = _yearFilter ?? RangeValues(loY, hiY);
    // На случай, если сохранённый диапазон вышел за границы новой библиотеки.
    range = RangeValues(range.start.clamp(loY, hiY), range.end.clamp(loY, hiY));

    // Лист прокручивается целиком, кнопки внизу стоят на месте. Раньше жанры
    // жили в своём окошке на треть экрана: на телефоне с крупным масштабом
    // оно резало ряды чипов пополам, а «Применить» переносилось на две строки.
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      // Сверху остаётся полоса затемнения: тап по ней закрывает лист.
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.85,
      ),
      backgroundColor: scheme.surfaceContainer,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: scheme.outlineVariant,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  tr('filters'),
                  style: TextStyle(
                    fontFamily: AppTheme.displayFont,
                    fontWeight: FontWeight.w800,
                    fontSize: 20,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.only(top: 8, bottom: 8),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr('filter_actor'),
                          style: TextStyle(
                            fontFamily: AppTheme.displayFont,
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                            color: scheme.primary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: actor == null
                              ? ActionChip(
                                  avatar: const Icon(
                                    Icons.person_search_rounded,
                                    size: 18,
                                  ),
                                  label: Text(tr('filter_actor_pick')),
                                  backgroundColor: scheme.surfaceContainerHigh,
                                  side: BorderSide.none,
                                  labelStyle: TextStyle(
                                    fontFamily: AppTheme.bodyFont,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12.5,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                  onPressed: () async {
                                    final picked = await _pickActor(sheetCtx);
                                    if (picked == null || !sheetCtx.mounted) {
                                      return;
                                    }
                                    setSheet(() => actor = picked);
                                  },
                                )
                              : InputChip(
                                  avatar: const Icon(
                                    Icons.person_rounded,
                                    size: 18,
                                  ),
                                  label: Text(actor!.name),
                                  selected: true,
                                  showCheckmark: false,
                                  selectedColor: scheme.secondaryContainer,
                                  side: BorderSide.none,
                                  labelStyle: TextStyle(
                                    fontFamily: AppTheme.bodyFont,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12.5,
                                    color: scheme.onSecondaryContainer,
                                  ),
                                  onDeleted: () => setSheet(() => actor = null),
                                ),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          tr('filter_genres'),
                          style: TextStyle(
                            fontFamily: AppTheme.displayFont,
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                            color: scheme.primary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (genres.isEmpty)
                          Text(
                            tr('filter_genres_loading'),
                            style: TextStyle(
                              fontFamily: AppTheme.bodyFont,
                              fontSize: 13,
                              color: scheme.onSurfaceVariant,
                            ),
                          )
                        else
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final g in genres)
                                FilterChip(
                                  label: Text(
                                    '${capitalize(g)} · ${counts[g]}',
                                  ),
                                  selected: sel.contains(g),
                                  onSelected: (v) => setSheet(
                                    () => v ? sel.add(g) : sel.remove(g),
                                  ),
                                  showCheckmark: false,
                                  labelStyle: TextStyle(
                                    fontFamily: AppTheme.bodyFont,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12.5,
                                    color: sel.contains(g)
                                        ? scheme.onSecondaryContainer
                                        : scheme.onSurfaceVariant,
                                  ),
                                  selectedColor: scheme.secondaryContainer,
                                  backgroundColor: scheme.surfaceContainerHigh,
                                  side: BorderSide.none,
                                ),
                            ],
                          ),
                        if (hasYears) ...[
                          const SizedBox(height: 18),
                          Row(
                            children: [
                              Text(
                                tr('filter_year'),
                                style: TextStyle(
                                  fontFamily: AppTheme.displayFont,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                  color: scheme.primary,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                '${range.start.round()} – ${range.end.round()}',
                                style: TextStyle(
                                  fontFamily: AppTheme.bodyFont,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                  color: scheme.onSurface,
                                ),
                              ),
                            ],
                          ),
                          RangeSlider(
                            min: loY,
                            max: hiY,
                            divisions: (hiY - loY).round().clamp(1, 200),
                            values: range,
                            labels: RangeLabels(
                              '${range.start.round()}',
                              '${range.end.round()}',
                            ),
                            onChanged: (v) => setSheet(() => range = v),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                ButtonPair(
                  secondaryLabel: tr('reset'),
                  onSecondary: () {
                    Navigator.pop(sheetCtx);
                    setState(() {
                      _genreFilter.clear();
                      _yearFilter = null;
                      _actorFilter = null;
                    });
                  },
                  primaryLabel: tr('apply'),
                  onPrimary: () {
                    Navigator.pop(sheetCtx);
                    setState(() {
                      _actorFilter = actor;
                      _genreFilter
                        ..clear()
                        ..addAll(sel);
                      // Полный диапазон = без фильтра по году.
                      _yearFilter =
                          (!hasYears ||
                              (range.start <= loY && range.end >= hiY))
                          ? null
                          : range;
                    });
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Поиск актёра для фильтра: живой поиск по TMDB, затем его фильмография.
  ///
  /// Фильмография тянется в момент выбора (два запроса: фильмы и сериалы) — так
  /// фильтр сразу видит всю библиотеку, вместо того чтобы ждать, пока каст
  /// дозагрузится для каждой записи по отдельности.
  Future<ActorFilter?> _pickActor(BuildContext ctx) {
    final scheme = Theme.of(ctx).colorScheme;
    var hits = <TmdbPersonHit>[];
    var searching = false;
    var loadingCredits = false;
    var query = '';
    Timer? debounce;

    return showModalBottomSheet<ActorFilter>(
      context: ctx,
      isScrollControlled: true,
      backgroundColor: scheme.surfaceContainer,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheet) {
          Future<void> run(String q) async {
            query = q;
            debounce?.cancel();
            debounce = Timer(const Duration(milliseconds: 350), () async {
              if (q.trim().length < 2) {
                setSheet(() => hits = []);
                return;
              }
              setSheet(() => searching = true);
              final found = await TmdbService.searchPeople(q);
              if (query != q) return; // пока искали, человек набрал другое
              if (!sheetCtx.mounted) return; // лист успели закрыть
              setSheet(() {
                hits = found;
                searching = false;
              });
            });
          }

          Future<void> choose(TmdbPersonHit h) async {
            setSheet(() => loadingCredits = true);
            final credits = await Future.wait([
              TmdbService.personMovieCredits(h.id),
              TmdbService.personTvCredits(h.id),
            ]);
            final filter = ActorFilter(
              personId: h.id,
              name: h.name,
              movieIds: {for (final m in credits[0] as List<TmdbMovie>) m.id},
              seriesIds: {for (final t in credits[1] as List<TmdbSeries>) t.id},
            );
            if (!sheetCtx.mounted) return;
            if (filter.isEmpty) {
              setSheet(() => loadingCredits = false);
              ScaffoldMessenger.of(
                sheetCtx,
              ).showSnackBar(SnackBar(content: Text(tr('actor_no_credits'))));
              return;
            }
            Navigator.pop(sheetCtx, filter);
          }

          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(sheetCtx).viewInsets.bottom,
            ),
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: scheme.outlineVariant,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      tr('actor_search_title'),
                      style: TextStyle(
                        fontFamily: AppTheme.displayFont,
                        fontWeight: FontWeight.w800,
                        fontSize: 20,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      autofocus: true,
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: tr('actor_search_hint'),
                        prefixIcon: const Icon(Icons.search_rounded),
                        filled: true,
                        fillColor: scheme.surfaceContainerHigh,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(18),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      onChanged: run,
                    ),
                    const SizedBox(height: 12),
                    if (loadingCredits || searching)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (hits.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Text(
                          query.trim().length < 2
                              ? tr('actor_search_start')
                              : tr('actor_search_none'),
                          style: TextStyle(
                            fontFamily: AppTheme.bodyFont,
                            fontSize: 13,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    else
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight: MediaQuery.of(sheetCtx).size.height * 0.45,
                        ),
                        child: ListView.builder(
                          shrinkWrap: true,
                          itemCount: hits.length,
                          itemBuilder: (_, i) {
                            final h = hits[i];
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: CircleAvatar(
                                radius: 22,
                                backgroundColor: scheme.surfaceContainerHighest,
                                backgroundImage: h.photoUrl != null
                                    ? CachedNetworkImageProvider(h.photoUrl!)
                                    : null,
                                child: h.photoUrl == null
                                    ? Icon(
                                        Icons.person_rounded,
                                        color: scheme.onSurfaceVariant,
                                      )
                                    : null,
                              ),
                              title: Text(
                                h.name,
                                style: TextStyle(
                                  fontFamily: AppTheme.bodyFont,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14.5,
                                  color: scheme.onSurface,
                                ),
                              ),
                              subtitle: h.knownFor.isEmpty
                                  ? null
                                  : Text(
                                      h.knownFor.take(3).join(' · '),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontFamily: AppTheme.bodyFont,
                                        fontSize: 12.5,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                              onTap: () => choose(h),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ).whenComplete(() => debounce?.cancel());
  }

  Widget _countHeader(BuildContext context, int n) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
    child: Text(
      trf('lib_count', {'n': n}),
      style: TextStyle(
        fontFamily: AppTheme.bodyFont,
        fontSize: 13,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );

  Widget _monthHeader(BuildContext context, DateTime month) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 20, 16, 10),
    child: Text(
      month.year <= 1
          ? tr('when_unknown')
          : trf('watched_month', {
              'month': monthName(month.month),
              'year': month.year,
            }),
      style: TextStyle(
        fontFamily: AppTheme.displayFont,
        fontWeight: FontWeight.w800,
        fontSize: 21,
        letterSpacing: -0.4,
        color: Theme.of(context).colorScheme.onSurface,
      ),
    ),
  );

  /// Разбивает элементы месяца на дни (сохраняя их порядок) — для дневных
  /// разделителей. Элементы уже отсортированы по дате, поэтому первое появление
  /// ключа задаёт порядок дней.
  List<MapEntry<DateTime, List<_LibEntry>>> _groupByDay(List<_LibEntry> es) {
    final map = <String, List<_LibEntry>>{};
    final days = <String, DateTime>{};
    for (final e in es) {
      final d = e.date;
      final key = d == null ? 'x' : '${d.year}-${d.month}-${d.day}';
      map.putIfAbsent(key, () => []).add(e);
      days[key] = d == null ? DateTime(1) : DateTime(d.year, d.month, d.day);
    }
    return [for (final k in map.keys) MapEntry(days[k]!, map[k]!)];
  }

  /// Мини-разделитель дня: дата («24 июня 2026» либо «24.06.2026») + линия.
  Widget _dayDivider(BuildContext context, DateTime day) {
    final scheme = Theme.of(context).colorScheme;
    final label = day.year <= 1
        ? tr('when_unknown')
        : (AppPrefs.instance.numericDates ? numericDate(day) : longDate(day));
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 2),
      child: Row(
        children: [
          Text(
            label,
            style: TextStyle(
              fontFamily: AppTheme.bodyFont,
              fontWeight: FontWeight.w700,
              fontSize: 12.5,
              letterSpacing: 0.2,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Divider(
              height: 1,
              thickness: 1,
              color: scheme.surfaceContainerHighest,
            ),
          ),
        ],
      ),
    );
  }
}

/// Предрассчитанная секция ленты «Просмотрено» (мемоизируется в _computeWatched).
/// [month] == null — плоский вид без заголовков (сортировка не по дате); тогда
/// [days] тоже null, а элементы лежат в [entries]. Для помесячного вида [days]
/// содержит разбивку по дням (каждый день → свои записи).
class _MonthSection {
  final DateTime? month;
  final List<MapEntry<DateTime, List<_LibEntry>>>? days;
  final List<_LibEntry> entries;
  const _MonthSection(this.month, this.days, this.entries);
}

/// Строка плоской ленты «Просмотрено» для ленивой отрисовки одним SliverList.
sealed class _FeedRow {
  const _FeedRow();
}

class _FeedMonth extends _FeedRow {
  final DateTime month;
  const _FeedMonth(this.month);
}

class _FeedDay extends _FeedRow {
  final DateTime day;
  const _FeedDay(this.day);
}

class _FeedItem extends _FeedRow {
  final _LibEntry entry;
  const _FeedItem(this.entry);
}

/// Ряд постеров (режим «Постеры») — до [cols] карточек в строке.
class _FeedGrid extends _FeedRow {
  final List<_LibEntry> entries;
  const _FeedGrid(this.entries);
}

/// Внутренняя обёртка для элемента библиотеки (фильм-просмотр / сериал-сессия).
class _LibEntry {
  final LibraryMovie? movie;
  final Viewing? viewing;
  final int? rewatchNumber;
  final EpisodeSession? session;

  /// Сериал в «Буду смотреть» (без сессии — ещё не начат).
  final LibrarySeries? seriesItem;

  /// Номер прошлого захода: запись — строка «начал» или «продолжил».
  final int? trace;
  _LibEntry.movie(this.movie, {this.viewing, this.rewatchNumber, this.trace})
    : session = null,
      seriesItem = null;
  _LibEntry.session(this.session)
    : movie = null,
      viewing = null,
      rewatchNumber = null,
      seriesItem = null,
      trace = null;
  _LibEntry.series(this.seriesItem)
    : movie = null,
      viewing = null,
      rewatchNumber = null,
      session = null,
      trace = null;

  DateTime? get date => session != null
      ? session!.start
      : (trace != null ? viewing!.parts[trace!].date : viewing?.date);
  double? get score => session != null
      ? (session!.avgScore ?? session!.series.displayScore)
      : (viewing != null ? movie!.scoreOf(viewing!) : movie?.currentScore);
  String get title => session != null
      ? session!.series.displayTitle
      : (seriesItem != null ? seriesItem!.displayTitle : movie!.displayTitle);
  int? get year => (session != null || seriesItem != null) ? null : movie!.year;

  /// Рейтинг источника (TMDB/ПоискКино) — чужая оценка, не моя.
  double? get rating => session != null
      ? session!.series.kpRating
      : (seriesItem != null ? seriesItem!.kpRating : movie?.kpRating);

  /// Длительность фильма. У сериала её нет: сортировка по времени уводит такие
  /// записи вниз, как и записи без года.
  int? get runtimeMin => movie?.runtimeMin;
}

/// Карточка-постер для сетки (режим «Постеры»).
class _PosterCell extends StatelessWidget {
  final String title;
  final String? posterUrl;
  final double width;
  final double? score;
  final bool favorite;
  final bool series;

  /// Цикл с YouTube: значок ролика вместо телевизора.
  final bool youtube;
  final bool dropped;

  /// Начатый просмотр: на постере значок паузы.
  final bool paused;
  final bool selecting;
  final bool selected;
  final VoidCallback? onSelect;
  final VoidCallback onTap;

  /// Прогресс сериала (для кольца на постере). null — не сериал / не показывать.
  final int? episodesSeen;
  final int? totalEpisodes;

  /// Досмотрен или догнан: на постере флажок или стрелки вместо кольца.
  final SeriesRun run;
  final String? heroTag;
  const _PosterCell({
    required this.title,
    required this.posterUrl,
    required this.width,
    required this.onTap,
    this.score,
    this.favorite = false,
    this.series = false,
    this.youtube = false,
    this.dropped = false,
    this.paused = false,
    this.selecting = false,
    this.selected = false,
    this.onSelect,
    this.episodesSeen,
    this.totalEpisodes,
    this.run = SeriesRun.watching,
    this.heroTag,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Pressable(
      onTap: selecting ? onSelect : onTap,
      onLongPress: onSelect,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              Poster(
                title: title,
                url: posterUrl,
                width: width,
                radius: 16,
                heroTag: heroTag,
              ),
              if (favorite || dropped || paused)
                Positioned(
                  top: 6,
                  left: 6,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 4,
                    children: [
                      if (favorite)
                        Container(
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            color: scheme.primary,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.favorite_rounded,
                            size: 13,
                            color: scheme.onPrimary,
                          ),
                        ),
                      if (dropped) droppedBadge(),
                      if (paused) pausedBadge(scheme),
                    ],
                  ),
                ),
              if (series && episodesSeen == null)
                Positioned(
                  top: 6,
                  right: 6,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: scheme.tertiary,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      youtube
                          ? Icons.smart_display_rounded
                          : Icons.live_tv_rounded,
                      size: 13,
                      color: scheme.onTertiary,
                    ),
                  ),
                ),
              // Прогресс сериала (кольцо + N/M) в нижнем левом углу постера.
              if (series && episodesSeen != null)
                Positioned(
                  bottom: 6,
                  left: 6,
                  child: SeriesProgressPill(
                    seen: episodesSeen!,
                    total: totalEpisodes,
                    run: run,
                  ),
                ),
              if (score != null)
                Positioned(bottom: 6, right: 6, child: _scorePill(score!)),
              if (selecting) _selectOverlay(scheme, selected, 16),
            ],
          ),
          const SizedBox(height: 6),
          FitText(
            title,
            maxLines: 2,
            style: TextStyle(
              fontFamily: AppTheme.displayFont,
              fontWeight: FontWeight.w700,
              fontSize: 12.5,
              height: 1.1,
              color: scheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

/// Широкая карточка-баннер (режим «Баннеры»): постер во всю ширину + оверлей.
class _BannerCell extends StatelessWidget {
  final String title;
  final String? posterUrl;
  final String? subtitle;
  final double? score;
  final bool favorite;
  final bool series;

  /// Цикл с YouTube: значок ролика вместо телевизора.
  final bool youtube;
  final bool dropped;

  /// Начатый просмотр: в углу значок паузы.
  final bool paused;
  final bool selecting;
  final bool selected;
  final VoidCallback? onSelect;
  final VoidCallback onTap;
  const _BannerCell({
    required this.title,
    required this.posterUrl,
    required this.onTap,
    this.subtitle,
    this.score,
    this.favorite = false,
    this.series = false,
    this.youtube = false,
    this.dropped = false,
    this.paused = false,
    this.selecting = false,
    this.selected = false,
    this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Material(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: selecting ? onSelect : onTap,
          onLongPress: onSelect,
          child: SizedBox(
            height: 168,
            width: double.infinity,
            child: Stack(
              fit: StackFit.expand,
              children: [
                _cover(context, scheme),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.05),
                        Colors.black.withValues(alpha: 0.65),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 12,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FitText(
                        title,
                        maxLines: 2,
                        style: const TextStyle(
                          fontFamily: AppTheme.displayFont,
                          fontWeight: FontWeight.w800,
                          fontSize: 19,
                          height: 1.05,
                          color: Colors.white,
                        ),
                      ),
                      if (subtitle != null && subtitle!.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppTheme.bodyFont,
                            fontSize: 12.5,
                            color: Colors.white.withValues(alpha: 0.85),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (favorite || series || dropped || paused)
                  Positioned(
                    top: 12,
                    left: 12,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (series) ...[
                          Icon(
                            youtube
                                ? Icons.smart_display_rounded
                                : Icons.live_tv_rounded,
                            size: 20,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 8),
                        ],
                        if (favorite) ...[
                          const Icon(
                            Icons.favorite_rounded,
                            size: 20,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 8),
                        ],
                        if (dropped)
                          const Icon(
                            Icons.heart_broken_rounded,
                            size: 20,
                            color: kDroppedColor,
                          ),
                        if (paused)
                          const Icon(
                            Icons.pause_circle_rounded,
                            size: 20,
                            color: Colors.white,
                          ),
                      ],
                    ),
                  ),
                if (score != null)
                  Positioned(top: 12, right: 12, child: _scorePill(score!)),
                if (selecting) _selectOverlay(scheme, selected, 22),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _cover(BuildContext context, ColorScheme scheme) {
    if (posterUrl != null && posterUrl!.isNotEmpty) {
      return CachedNetworkImage(
        imageUrl: posterUrl!,
        fit: BoxFit.cover,
        alignment: Alignment.topCenter,
        memCacheWidth:
            (MediaQuery.sizeOf(context).width *
                    MediaQuery.devicePixelRatioOf(context))
                .round(),
        placeholder: (c, _) => Container(color: scheme.surfaceContainerHighest),
        errorWidget: (c, u, e) =>
            Container(color: scheme.surfaceContainerHighest),
      );
    }
    return Container(
      color: scheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Icon(
        Icons.movie_rounded,
        size: 44,
        color: scheme.onSurfaceVariant,
      ),
    );
  }
}

/// Индикатор выбора (режим выделения): заполненный кружок с галочкой, когда
/// выбрано, иначе полупрозрачное кольцо-подсказка.
Widget _selectCheck(ColorScheme scheme, bool selected, {double size = 30}) {
  return AnimatedContainer(
    duration: const Duration(milliseconds: 150),
    curve: Curves.easeOut,
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: selected ? scheme.primary : Colors.black.withValues(alpha: 0.35),
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white, width: 2),
    ),
    child: selected
        ? Icon(Icons.check_rounded, size: size * 0.6, color: scheme.onPrimary)
        : null,
  );
}

/// Оверлей выбора поверх постера/баннера: затемнение + рамка + галочка по центру.
Widget _selectOverlay(ColorScheme scheme, bool selected, double radius) {
  return Positioned.fill(
    child: IgnorePointer(
      child: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(radius),
                color: selected
                    ? scheme.primary.withValues(alpha: 0.30)
                    : Colors.black.withValues(alpha: 0.12),
                border: selected
                    ? Border.all(color: scheme.primary, width: 3)
                    : null,
              ),
            ),
          ),
          Center(child: _selectCheck(scheme, selected)),
        ],
      ),
    ),
  );
}

/// Пилюля оценки в цвете балла (красный→золото).
Widget _scorePill(double score) {
  final c = scoreColor(score);
  final on = onScoreColor(score);
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: c,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.star_rounded, size: 13, color: on),
        const SizedBox(width: 2),
        Text(
          score.toStringAsFixed(1),
          style: TextStyle(
            fontFamily: AppTheme.displayFont,
            fontWeight: FontWeight.w800,
            fontSize: 12,
            color: on,
          ),
        ),
      ],
    ),
  );
}

/// Блок сессии сериала во вкладке «Просмотрено»: серии, просмотренные подряд,
/// одной карточкой (как фильм) + список серий внутри, у каждой своя оценка.
class _SeriesSessionCard extends StatelessWidget {
  final EpisodeSession session;
  final bool selecting;
  final bool selected;
  final VoidCallback? onSelect;

  /// Read-only (библиотека друга): серии не кликабельны для оценки, открытие —
  /// через [onOpen] (read-only просмотр сериала).
  final bool readOnly;
  final VoidCallback? onOpen;
  final Set<Object>? revealGroup;
  final Object? revealId;
  final String? heroTag;

  /// Дневник этой сессии просмотра + открытие панели (режим «Дневник»).
  final DiaryEntry? diary;
  final VoidCallback? onDiary;
  const _SeriesSessionCard({
    required this.session,
    this.selecting = false,
    this.selected = false,
    this.onSelect,
    this.readOnly = false,
    this.onOpen,
    this.revealGroup,
    this.revealId,
    this.heroTag,
    this.diary,
    this.onDiary,
  });

  LibrarySeries get s => session.series;

  /// Шапка финала ведёт в статистику сериала: итог по сезонам, время, паузы.
  Future<void> _openStats(BuildContext context) async {
    final id = s.tmdbId;
    final seasons = id == null ? <TmdbSeason>[] : await TmdbService.seasons(id);
    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            SeriesStatsScreen(series: s, seasons: seasons, tmdbId: id),
      ),
    );
  }

  /// Серий в ленте не больше этого, остальные открываются на экране сериала.
  static const _maxEpisodes = 12;

  /// Внешние углы группы: как у соседних карточек фильмов, а не 28, как в
  /// настройках, иначе лента выглядит неровной.
  static const double _outerRadius = 22;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final start = session.start;
    final color = selected
        ? scheme.primaryContainer
        : scheme.surfaceContainerHigh;
    // В этой сессии сериал досмотрен или догнан: шапка заливается цветом
    // статуса, а строка серий меняется на итог (вариант B макета).
    final ms = milestoneOf(session);
    final finale = ms?.finale ?? false;
    final headColor = ms == null || selected
        ? color
        : finale
        ? scheme.primaryContainer
        : scheme.surfaceContainerHighest;
    final headFg = finale && !selected
        ? scheme.onPrimaryContainer
        : scheme.onSurface;
    final headFgVariant = finale && !selected
        ? scheme.onPrimaryContainer
        : scheme.onSurfaceVariant;
    final VoidCallback openSeries =
        onOpen ??
        (finale
            ? () => _openStats(context)
            : () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => SeriesScreen(series: s)),
              ));
    // Серии от последней к первой (новые сверху).
    final shown = session.episodes.reversed.take(_maxEpisodes).toList();
    final hidden = session.episodes.length - shown.length;
    final count = 1 + shown.length + (hidden > 0 ? 1 : 0);

    // Шапка и каждая серия лежат отдельными блоками, как пункты настроек:
    // между ними зазор, линии нет. Форму блока задаёт его место в группе.
    Widget block(int index, Widget child, {Color? fill}) => Padding(
      padding: EdgeInsets.only(top: index == 0 ? 0 : SettingsGroup.gap),
      child: Material(
        color: fill ?? color,
        borderRadius: groupBlockRadius(index, count, outer: _outerRadius),
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
    );

    final header = InkWell(
      onTap: selecting ? onSelect : openSeries,
      onLongPress: onSelect,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          children: [
            Stack(
              children: [
                Poster(
                  title: s.displayTitle,
                  url: s.displayPoster,
                  width: 58,
                  heroTag: heroTag,
                ),
                Positioned(
                  left: 4,
                  top: 4,
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: ms == null
                          ? scheme.tertiary
                          : finale
                          ? scheme.primary
                          : scheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      ms == null
                          ? (s.isYouTube
                                ? Icons.smart_display_rounded
                                : Icons.live_tv_rounded)
                          : finale
                          ? Icons.flag_rounded
                          : Icons.update_rounded,
                      size: 12,
                      color: ms == null
                          ? scheme.onTertiary
                          : finale
                          ? scheme.onPrimary
                          : scheme.onSecondaryContainer,
                    ),
                  ),
                ),
                if (selecting) _selectOverlay(scheme, selected, 12),
                if (!selecting && onDiary != null)
                  Positioned(
                    left: 2,
                    bottom: 2,
                    child: _DiaryBadge(diary: diary, onTap: onDiary!),
                  ),
              ],
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  FitText(
                    s.displayTitle,
                    maxLines: 2,
                    style: TextStyle(
                      fontFamily: AppTheme.displayFont,
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                      height: 1.1,
                      color: headFg,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    // Итог бывает длинным («94 серии за 3 месяца») и
                    // переносится, тогда флажок встаёт у первой строки.
                    crossAxisAlignment: ms != null
                        ? CrossAxisAlignment.start
                        : CrossAxisAlignment.center,
                    children: [
                      if (ms != null)
                        Padding(
                          padding: const EdgeInsets.only(right: 5, top: 1),
                          child: Icon(
                            finale ? Icons.flag_rounded : Icons.update_rounded,
                            size: 15,
                            color: headFgVariant,
                          ),
                        ),
                      if (s.favorite)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: Icon(
                            Icons.favorite_rounded,
                            size: 15,
                            color: scheme.primary,
                          ),
                        ),
                      if (s.dropped)
                        const Padding(
                          padding: EdgeInsets.only(right: 6),
                          child: Icon(
                            Icons.heart_broken_rounded,
                            size: 15,
                            color: kDroppedColor,
                          ),
                        ),
                      Flexible(
                        child: Text(
                          ms != null
                              ? milestoneLine(ms, session)
                              : '${session.rangeLabel} · ${session.count} '
                                    '${s.isYouTube ? tr('yt_issues_short') : 'сер.'}',
                          maxLines: ms != null ? 2 : 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppTheme.bodyFont,
                            fontSize: 13,
                            color: headFgVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (start != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      dateExactWithTime(start),
                      style: TextStyle(
                        fontFamily: AppTheme.bodyFont,
                        fontSize: 12,
                        color: headFgVariant.withValues(alpha: 0.85),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            // У финала итог по всему сериалу, а не по последнему вечеру.
            _scoreBadge(
              scheme,
              finale ? s.displayScore : session.avgScore ?? s.displayScore,
            ),
          ],
        ),
      ),
    );

    return Reveal(
      group: revealGroup,
      id: revealId,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            block(0, header, fill: headColor),
            // В режиме выделения гасим внутренние тапы серий (иначе тап
            // открыл бы диалог оценки), а по касанию — переключаем выбор.
            GestureDetector(
              onTap: selecting ? onSelect : null,
              onLongPress: selecting ? onSelect : null,
              behavior: HitTestBehavior.opaque,
              child: AbsorbPointer(
                absorbing: selecting,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < shown.length; i++)
                      block(
                        i + 1,
                        _EpisodeRow(
                          seriesId: s.tvShowId,
                          tvId: s.tmdbId,
                          ep: shown[i],
                          readOnly: readOnly,
                          selected: selected,
                          // Выпуск цикла с YouTube подписан «№4».
                          label: s.youtube != null && shown[i].number != null
                              ? s.youtube!.labelOf(shown[i].number!)
                              : null,
                          youtubeStill: shown[i].number != null
                              ? s.youtube?.entryAt(shown[i].number!)?.still
                              : null,
                          youtubeName:
                              switch (s.youtube?.entryAt(shown[i].number ?? 0)) {
                                final entry? => ytSubtitle(entry.title),
                                _ => null,
                              },
                        ),
                      ),
                    if (hidden > 0)
                      block(
                        count - 1,
                        InkWell(
                          onTap: openSeries,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.expand_more_rounded,
                                  size: 18,
                                  color: scheme.primary,
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  trf('more_episodes', {'n': hidden}),
                                  style: TextStyle(
                                    fontFamily: AppTheme.bodyFont,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                    color: scheme.primary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Строка одного эпизода в блоке сессии: кадр, название, ниже сезон с
/// номером и время, справа оценка (тап — окно просмотра).
class _EpisodeRow extends StatefulWidget {
  final String seriesId;

  /// Сериал в TMDB: по нему берутся кадр и название серии.
  final int? tvId;
  final Episode ep;
  final bool readOnly;

  /// Карточка выделена: блок залит `primaryContainer`, и значок с оценкой
  /// берут `primary`, иначе они сливаются с фоном.
  final bool selected;

  /// Своя подпись вместо «S1·E3»: у выпуска цикла с YouTube «№4».
  final String? label;

  /// Кадр выпуска цикла с YouTube вместо кадра TMDB.
  final String? youtubeStill;

  /// Название выпуска цикла с YouTube (слова в скобках после номера).
  final String? youtubeName;
  const _EpisodeRow({
    required this.seriesId,
    this.tvId,
    required this.ep,
    this.readOnly = false,
    this.selected = false,
    this.label,
    this.youtubeStill,
    this.youtubeName,
  });

  @override
  State<_EpisodeRow> createState() => _EpisodeRowState();
}

class _EpisodeRowState extends State<_EpisodeRow> {
  @override
  void initState() {
    super.initState();
    _ask();
  }

  @override
  void didUpdateWidget(_EpisodeRow old) {
    super.didUpdateWidget(old);
    if (old.tvId != widget.tvId || old.ep.season != widget.ep.season) _ask();
  }

  /// Кадр и название сезона — из кэша, за пропущенным сезоном в TMDB.
  void _ask() {
    final tvId = widget.tvId, season = widget.ep.season;
    if (widget.youtubeStill != null || tvId == null || season == null) return;
    EpisodeCache.instance.want(tvId, season);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: EpisodeCache.instance,
      builder: (context, _) {
        final tvId = widget.tvId;
        final season = widget.ep.season, number = widget.ep.number;
        final known = tvId != null && season != null && number != null;
        return _row(
          context,
          still:
              widget.youtubeStill ??
              (known
                  ? EpisodeCache.instance.stillOf(tvId, season, number)
                  : null),
          name:
              widget.youtubeName ??
              (known ? EpisodeCache.instance.nameOf(tvId, season, number) : null),
        );
      },
    );
  }

  Widget _row(BuildContext context, {String? still, String? name}) {
    final ep = widget.ep;
    final selected = widget.selected;
    final scheme = Theme.of(context).colorScheme;
    final sc = ep.score;
    final chipFg = sc == null
        ? scheme.onSurfaceVariant
        : selected
        ? scheme.onPrimary
        : scheme.onPrimaryContainer;
    final label = widget.label ?? ep.label;
    // Вторая строка: сезон с номером и время; без названия номер встаёт
    // наверх, а внизу остаётся время.
    final details = [
      if (name != null) label,
      if (ep.watchedAt != null) hhmm(ep.watchedAt!),
    ].join(' · ');
    // Строка — содержимое своего блока, форму и обрезку даёт блок.
    return InkWell(
      onTap: widget.readOnly ? null : () => _openViewing(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
        child: Row(
          children: [
            // Кадр серии; пока его нет — заглушка со значком play.
            EpisodeStill(url: still, selected: selected),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Длинное название переносится на вторую строку, а не
                  // режется до «Красный…» на узком экране.
                  Text(
                    name ?? label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTheme.bodyFont,
                      fontWeight: FontWeight.w700,
                      fontSize: 14.5,
                      height: 1.25,
                      color: scheme.onSurface,
                    ),
                  ),
                  if (details.isNotEmpty || ep.rewatchOrdinal >= 2) ...[
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        // Номер и время короткие, их не режем: кегль ужимается.
                        Flexible(
                          child: FitText(
                            details,
                            minScale: 0.75,
                            style: TextStyle(
                              fontFamily: AppTheme.bodyFont,
                              fontSize: 12,
                              height: 1.25,
                              color: scheme.onSurfaceVariant.withValues(
                                alpha: 0.85,
                              ),
                            ),
                          ),
                        ),
                        // Бейдж повтора «↻ N» — на самой серии (номер просмотра).
                        if (ep.rewatchOrdinal >= 2) ...[
                          const SizedBox(width: 6),
                          _rewatchChip(scheme, ep.rewatchOrdinal),
                        ],
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: sc == null
                    ? scheme.surfaceContainerHighest
                    : selected
                    ? scheme.primary
                    : scheme.primaryContainer,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    sc != null ? Icons.star_rounded : Icons.star_border_rounded,
                    size: 14,
                    color: chipFg,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    sc != null ? sc.toStringAsFixed(1) : '—',
                    style: TextStyle(
                      fontFamily: AppTheme.displayFont,
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                      color: chipFg,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Окно просмотра серии: строка в ленте — копия одного просмотра, за ней
  /// стоит его id.
  void _openViewing(BuildContext context) {
    final ep = widget.ep;
    final season = ep.season, number = ep.number, viewId = ep.eventViewId;
    if (season == null || number == null || viewId == null) return;
    showViewingSheet(
      context,
      EpisodeViewingHost(widget.seriesId, season, number),
      viewId: viewId,
    );
  }
}

/// Бейдж оценки. Если оценки нет: в «Буду смотреть» ([addMode]) — «+»
/// (добавить просмотр), в «Просмотрено» — звезда (поставить оценку).
Widget _scoreBadge(
  ColorScheme scheme,
  double? score, {
  bool addMode = false,
  bool dropped = false,
}) {
  // Брошенная попытка без оценки: надломленное сердце вместо пустой звезды.
  if (score == null && dropped) {
    return Container(
      width: 46,
      height: 46,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: kDroppedColor,
        shape: BoxShape.circle,
      ),
      child: const Icon(
        Icons.heart_broken_rounded,
        color: Colors.white,
        size: 22,
      ),
    );
  }
  if (score == null) {
    return Container(
      width: 46,
      height: 46,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        shape: BoxShape.circle,
      ),
      child: Icon(
        addMode ? Icons.add_rounded : Icons.star_border_rounded,
        color: scheme.onSurfaceVariant,
        size: 24,
      ),
    );
  }
  return Container(
    width: 46,
    height: 46,
    alignment: Alignment.center,
    decoration: BoxDecoration(color: scoreColor(score), shape: BoxShape.circle),
    child: Text(
      score.toStringAsFixed(1),
      style: TextStyle(
        fontFamily: AppTheme.displayFont,
        fontWeight: FontWeight.w800,
        fontSize: 15,
        color: onScoreColor(score),
      ),
    ),
  );
}

class _MovieRow extends StatelessWidget {
  final LibraryMovie movie;

  /// Конкретный просмотр (для вкладки «Просмотрено»). null во «Буду смотреть».
  final Viewing? viewing;

  /// Номер повторного просмотра (2, 3, …); null — если это первый просмотр.
  final int? rewatchNumber;

  final bool selecting;
  final bool selected;
  final VoidCallback? onSelect;

  /// Открытие карточки (переопределяет дефолт). Для read-only библиотеки друга.
  final VoidCallback? onOpen;
  final Set<Object>? revealGroup;
  final Object? revealId;
  final String? heroTag;

  /// Дневник этого просмотра + открытие панели (режим «Дневник»). null — выкл.
  final DiaryEntry? diary;
  final VoidCallback? onDiary;

  /// Кружок справа у начатого просмотра: «Досмотрел». null — кружок только
  /// значок (библиотека друга).
  final VoidCallback? onFinish;

  const _MovieRow({
    required this.movie,
    this.viewing,
    this.rewatchNumber,
    this.selecting = false,
    this.selected = false,
    this.onSelect,
    this.onOpen,
    this.revealGroup,
    this.revealId,
    this.heroTag,
    this.diary,
    this.onDiary,
    this.onFinish,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final meta = [
      if (movie.year != null) '${movie.year}',
      if (movie.runtimeMin != null)
        humanDuration(Duration(minutes: movie.runtimeMin!)),
    ].join(' · ');
    final date = viewing?.date;
    final score = viewing != null ? movie.scoreOf(viewing!) : null;
    // Брошенная попытка (вариант Л2 макета KADR-1): карточка в тон «Брошено»,
    // под датой минута, ниже причины блоком.
    final drop = viewing?.drop;
    // Начатая попытка (вариант Г2 макета «Фильм в несколько заходов»):
    // карточка в тон основного цвета, под датой сколько посмотрел.
    final pause = viewing?.pause;

    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Stack(
          children: [
            Poster(
              title: movie.displayTitle,
              url: movie.displayPoster,
              width: 58,
              heroTag: heroTag,
            ),
            if (selecting) _selectOverlay(scheme, selected, 12),
            if (!selecting && onDiary != null)
              Positioned(
                left: 2,
                bottom: 2,
                child: _DiaryBadge(diary: diary, onTap: onDiary!),
              ),
          ],
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              FitText(
                movie.displayTitle,
                maxLines: 2,
                style: TextStyle(
                  fontFamily: AppTheme.displayFont,
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                  height: 1.1,
                  color: scheme.onSurface,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  if (movie.emotions.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Text(
                        movie.emotions.first.emoji,
                        style: const TextStyle(fontSize: 15),
                      ),
                    ),
                  if (movie.favorite)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Icon(
                        Icons.favorite_rounded,
                        size: 15,
                        color: scheme.primary,
                      ),
                    ),
                  Flexible(
                    child: Text(
                      meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AppTheme.bodyFont,
                        fontSize: 13,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
              if (date != null || rewatchNumber != null) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    if (date != null)
                      Flexible(
                        child: Text(
                          dateExactWithTime(date),
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppTheme.bodyFont,
                            fontSize: 12,
                            color: scheme.onSurfaceVariant.withValues(
                              alpha: 0.85,
                            ),
                          ),
                        ),
                      ),
                    if (rewatchNumber != null) ...[
                      if (date != null) const SizedBox(width: 8),
                      _rewatchChip(scheme, rewatchNumber!),
                    ],
                  ],
                ),
              ],
              if (drop != null) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(
                      Icons.heart_broken_rounded,
                      size: 15,
                      color: kDroppedColor,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        drop.atMin != null
                            ? trf('drop_feed_at', {'n': drop.atMin!})
                            : tr('dropped_plain'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: AppTheme.bodyFont,
                          fontWeight: FontWeight.w600,
                          fontSize: 12.5,
                          color: kDroppedColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              if (pause != null) ...[
                const SizedBox(height: 6),
                _PauseProgress(pause: pause, runtimeMin: movie.runtimeMin),
              ],
            ],
          ),
        ),
        const SizedBox(width: 10),
        if (pause != null)
          _finishBadge(scheme)
        else
          _scoreBadge(
            scheme,
            score,
            addMode: viewing == null,
            dropped: drop != null,
          ),
      ],
    );

    return Reveal(
      group: revealGroup,
      id: revealId,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
        child: Material(
          color: selected
              ? scheme.primaryContainer
              : (drop != null
                    ? dropTint(scheme)
                    : pause != null
                    ? pauseTint(scheme)
                    : scheme.surfaceContainerHigh),
          borderRadius: BorderRadius.circular(22),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: selecting
                ? onSelect
                : (onOpen ?? () => showMovieSheet(context, movie)),
            onLongPress: onSelect,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: drop == null || drop.reasons.isEmpty
                  ? row
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        row,
                        Container(
                          margin: const EdgeInsets.only(top: 10),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: dropTint(
                              scheme,
                              base: scheme.surface,
                              alpha: 0.08,
                            ),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: DropReasonPills(drop.reasons),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }

  /// Кружок начатого просмотра вместо оценки: «Досмотрел».
  Widget _finishBadge(ColorScheme scheme) {
    final circle = Container(
      width: 46,
      height: 46,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: scheme.primary, shape: BoxShape.circle),
      child: Icon(Icons.task_alt_rounded, size: 24, color: scheme.onPrimary),
    );
    final finish = onFinish;
    if (finish == null || selecting) return circle;
    return Tooltip(
      message: tr('drop_finished'),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: finish,
        child: circle,
      ),
    );
  }
}

/// Сколько посмотрено у начатого просмотра: полоса и «52 из 137 мин». Без
/// длительности фильма только минута.
class _PauseProgress extends StatelessWidget {
  final PauseMark pause;
  final int? runtimeMin;
  const _PauseProgress({required this.pause, required this.runtimeMin});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final at = pause.atMin;
    final rt = runtimeMin;
    final knownRt = rt != null && rt > 0 && rt <= 600;
    final style = TextStyle(
      fontFamily: AppTheme.bodyFont,
      fontWeight: FontWeight.w600,
      fontSize: 12.5,
      color: scheme.primary,
    );
    if (at == null || !knownRt) {
      return Text(
        at == null ? tr('pause_chip') : trf('pause_feed_at', {'n': at}),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
    }
    // Подпись важнее полосы: на узком экране она ужимается последней, а
    // полоса берёт остаток.
    return LayoutBuilder(
      builder: (context, c) => Row(
        spacing: 8,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                value: (at / rt).clamp(0.0, 1.0),
                minHeight: 4,
                color: scheme.primary,
                backgroundColor: scheme.surfaceContainerHighest,
              ),
            ),
          ),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: c.maxWidth * 0.7),
            child: Text(
              trf('pause_feed_of', {'n': at, 'm': rt}),
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
        ],
      ),
    );
  }
}

/// Строка прошлого захода в ленте (вариант Ф3 макета «Фильм в несколько
/// заходов»): маленький постер, название и «начал · до 52-й мин», справа
/// время. Тап открывает карточку фильма.
class _TraceRow extends StatelessWidget {
  final LibraryMovie movie;
  final Viewing viewing;
  final int part;
  final VoidCallback? onOpen;
  final Set<Object>? revealGroup;
  final Object? revealId;
  const _TraceRow({
    required this.movie,
    required this.viewing,
    required this.part,
    required this.onOpen,
    this.revealGroup,
    this.revealId,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final p = viewing.parts[part];
    final what = tr(part == 0 ? 'trace_started' : 'trace_continued');
    final line = p.toMin != null
        ? trf('trace_at', {'what': what, 'n': p.toMin!})
        : what;
    return Reveal(
      group: revealGroup,
      id: revealId,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
        child: Material(
          color: scheme.surfaceContainer,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onOpen,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 14, 8),
              child: Row(
                spacing: 12,
                children: [
                  Poster(
                    title: movie.displayTitle,
                    url: movie.displayPoster,
                    width: 34,
                    radius: 8,
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      spacing: 2,
                      children: [
                        Text(
                          movie.displayTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppTheme.displayFont,
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                            color: scheme.onSurface,
                          ),
                        ),
                        Text(
                          line,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppTheme.bodyFont,
                            fontWeight: FontWeight.w600,
                            fontSize: 12.5,
                            color: scheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (p.date != null)
                    Text(
                      hhmm(p.date!),
                      style: TextStyle(
                        fontFamily: AppTheme.bodyFont,
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Бейдж повтора «↻ N» — номер просмотра (2-й, 3-й…). Общий для фильмов и серий.
Widget _rewatchChip(ColorScheme scheme, int n) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
  decoration: BoxDecoration(
    color: scheme.tertiaryContainer,
    borderRadius: BorderRadius.circular(12),
  ),
  child: Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.repeat_rounded, size: 13, color: scheme.onTertiaryContainer),
      const SizedBox(width: 3),
      Text(
        '$n',
        style: TextStyle(
          fontFamily: AppTheme.displayFont,
          fontWeight: FontWeight.w800,
          fontSize: 12,
          color: scheme.onTertiaryContainer,
        ),
      ),
    ],
  ),
);

/// Маленький бейдж дневника в углу постера в ленте «Просмотрено»: пусто — тусклая
/// иконка (тап → добавить запись); есть запись — эмодзи настроения (тап → правка).
class _DiaryBadge extends StatelessWidget {
  final DiaryEntry? diary;
  final VoidCallback onTap;
  const _DiaryBadge({this.diary, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final has = diary != null && diary!.isNotEmpty;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: 24,
        height: 24,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: has ? scheme.primary : scheme.surface.withValues(alpha: 0.82),
          shape: BoxShape.circle,
          border: Border.all(color: scheme.surface, width: 1.5),
          boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 3)],
        ),
        child: has && diary!.moods.isNotEmpty
            ? Text(diary!.moods.first, style: const TextStyle(fontSize: 12))
            : Icon(
                has ? Icons.auto_stories_rounded : Icons.edit_note_rounded,
                size: 14,
                color: has ? scheme.onPrimary : scheme.onSurfaceVariant,
              ),
      ),
    );
  }
}

/// Строка сериала в списке «Буду смотреть» (постер + название + тап → экран сериала).
class _WatchlistSeriesRow extends StatelessWidget {
  final LibrarySeries series;
  final bool selecting;
  final bool selected;
  final VoidCallback? onSelect;
  final VoidCallback? onOpen;
  final Set<Object>? revealGroup;
  final Object? revealId;
  final String? heroTag;
  const _WatchlistSeriesRow({
    required this.series,
    this.selecting = false,
    this.selected = false,
    this.onSelect,
    this.onOpen,
    this.revealGroup,
    this.revealId,
    this.heroTag,
  });

  /// Начатый сериал показывает прогресс, ещё не начатый — «Буду смотреть».
  String _subtitle(LibrarySeries s) {
    if (s.episodes.isEmpty) return tr('act_watchlist');
    final total = s.totalEpisodes ?? 0;
    return total > 0
        ? trf('seen_of', {'n': s.episodes.length, 'm': total})
        : trf('episodes_n', {'n': s.episodes.length});
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Reveal(
      group: revealGroup,
      id: revealId,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
        child: Material(
          color: selected
              ? scheme.primaryContainer
              : scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(22),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: selecting
                ? onSelect
                : (onOpen ??
                      () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              SeriesScreen(series: series, heroTag: heroTag),
                        ),
                      )),
            onLongPress: onSelect,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                children: [
                  Stack(
                    children: [
                      Poster(
                        title: series.displayTitle,
                        url: series.displayPoster,
                        width: 58,
                      ),
                      Positioned(
                        left: 4,
                        top: 4,
                        child: Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color: scheme.tertiary,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(
                            series.isYouTube
                                ? Icons.smart_display_rounded
                                : Icons.live_tv_rounded,
                            size: 12,
                            color: scheme.onTertiary,
                          ),
                        ),
                      ),
                      if (selecting) _selectOverlay(scheme, selected, 12),
                    ],
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FitText(
                          series.displayTitle,
                          maxLines: 2,
                          style: TextStyle(
                            fontFamily: AppTheme.displayFont,
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                            height: 1.1,
                            color: scheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            if (series.favorite)
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: Icon(
                                  Icons.favorite_rounded,
                                  size: 15,
                                  color: scheme.primary,
                                ),
                              ),
                            Text(
                              _subtitle(series),
                              style: TextStyle(
                                fontFamily: AppTheme.bodyFont,
                                fontSize: 13,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: scheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
