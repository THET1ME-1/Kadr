import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/strings.dart';
import '../models/library_entry.dart';
import '../models/social.dart';
import '../services/movie_repository.dart';
import '../services/social/social_api.dart';
import '../services/social/social_controller.dart';
import '../services/store.dart';
import '../theme/app_theme.dart';
import '../widgets/fit_text.dart';
import '../widgets/undo_snack.dart';
import 'lists/list_detail_screen.dart';
import 'lists/list_edit_screen.dart';
import 'lists/list_items.dart';
import 'social/shared_list_screen.dart';

/// Системный список: подпись, значок и позиции.
class _System {
  final String title;
  final IconData icon;
  final List<String> Function() refs;
  const _System(this.title, this.icon, this.refs);
}

enum _ListsSort { recent, title, size }

/// Экран «Списки»: системные каруселью сверху, свои и совместные сеткой
/// карточек с обложкой из постеров и полосой «сколько посмотрено».
class ListsScreen extends StatefulWidget {
  const ListsScreen({super.key});

  @override
  State<ListsScreen> createState() => _ListsScreenState();
}

class _ListsScreenState extends State<ListsScreen> {
  final _repo = MovieRepository.instance;
  final _query = TextEditingController();
  var _searching = false;
  var _sort = _ListsSort.recent;
  List<SharedListSummary> _shared = const [];

  @override
  void initState() {
    super.initState();
    _query.addListener(() => setState(() {}));
    Store.instance.getString('listsSort').then((v) {
      final s = _ListsSort.values.where((e) => e.name == v).firstOrNull;
      if (s != null && mounted) setState(() => _sort = s);
    });
    _loadShared();
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _loadShared() async {
    final t = SocialController.instance.token;
    if (t == null) return;
    try {
      final lists = await SocialApi.instance.sharedLists(t);
      if (mounted) setState(() => _shared = lists);
    } catch (_) {
      // Нет сети — совместные просто не показываем, свои на месте.
    }
  }

  List<_System> get _systems => [
    _System(
      tr('nav_watchlist'),
      Icons.bookmark_rounded,
      () => [
        for (final m in _repo.watchlist) movieRef(m.uuid),
        for (final s in _repo.watchlistSeries) seriesRef(s.tvShowId),
      ],
    ),
    _System(
      tr('act_favorite'),
      Icons.favorite_rounded,
      () => [
        for (final m in _repo.favorites) movieRef(m.uuid),
        for (final s in _repo.favoriteSeries) seriesRef(s.tvShowId),
      ],
    ),
    _System(
      tr('watched_movies'),
      Icons.movie_rounded,
      () => [for (final m in _repo.watched) movieRef(m.uuid)],
    ),
    _System(
      tr('watched_series'),
      Icons.live_tv_rounded,
      () => [for (final s in _repo.watchedSeries) seriesRef(s.tvShowId)],
    ),
  ];

  void _setSort(_ListsSort s) {
    setState(() => _sort = s);
    Store.instance.setString('listsSort', s.name);
  }

  Future<void> _create() async {
    final l = await openListEdit(context);
    if (l == null || !mounted) return;
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => ListDetailScreen(listId: l.id)));
  }

  Future<void> _createShared() async {
    final c = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('sl_create')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Text(tr('sl_create_hint')),
            TextField(
              controller: c,
              autofocus: true,
              onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
              decoration: InputDecoration(hintText: tr('list_name')),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, c.text.trim()),
            child: Text(tr('create')),
          ),
        ],
      ),
    );
    c.dispose();
    final t = SocialController.instance.token;
    if (name == null || name.isEmpty || t == null) return;
    try {
      final id = await SocialApi.instance.createList(t, name);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => SharedListScreen(listId: id, initialName: name),
        ),
      );
      _loadShared();
    } catch (_) {}
  }

  /// Удержание своего списка: изменить или удалить с «Вернуть».
  void _listActions(MovieList l) {
    final scheme = Theme.of(context).colorScheme;
    HapticFeedback.mediumImpact();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: scheme.surfaceContainer,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_rounded),
              title: Text(tr('list_edit')),
              onTap: () {
                Navigator.pop(sheet);
                openListEdit(context, list: l);
              },
            ),
            ListTile(
              leading: Icon(Icons.delete_outline_rounded, color: scheme.error),
              title: Text(
                tr('delete_list'),
                style: TextStyle(color: scheme.error),
              ),
              onTap: () async {
                Navigator.pop(sheet);
                await _repo.deleteList(l.id);
                if (!mounted) return;
                ScaffoldMessenger.of(context)
                  ..clearSnackBars()
                  ..showSnackBar(
                    undoSnackBar(
                      text: trf('list_deleted', {'name': l.name}),
                      label: tr('view_restore'),
                      onUndo: () => _repo.restoreList(l.id),
                    ),
                  );
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final loggedIn = SocialController.instance.isLoggedIn;
    return ListenableBuilder(
      listenable: Listenable.merge([_repo, SocialController.instance]),
      builder: (context, _) {
        final q = _query.text.trim().toLowerCase();
        final own = [
          for (final l in _repo.lists)
            if (q.isEmpty || l.name.toLowerCase().contains(q)) l,
        ];
        final items = {for (final l in own) l.id: resolveItems(l.items)};
        switch (_sort) {
          case _ListsSort.recent:
            own.sort(
              (a, b) => (b.editedAt ?? DateTime(0)).compareTo(
                a.editedAt ?? DateTime(0),
              ),
            );
          case _ListsSort.title:
            own.sort((a, b) => a.name.compareTo(b.name));
          case _ListsSort.size:
            own.sort((a, b) => b.items.length.compareTo(a.items.length));
        }
        final shared = [
          for (final s in _shared)
            if (q.isEmpty || s.name.toLowerCase().contains(q)) s,
        ];
        return Scaffold(
          appBar: AppBar(
            title: _searching
                ? TextField(
                    controller: _query,
                    autofocus: true,
                    decoration: InputDecoration(
                      hintText: tr('list_name'),
                      border: InputBorder.none,
                      filled: false,
                    ),
                  )
                : FitText(tr('drawer_lists')),
            actions: [
              IconButton(
                tooltip: MaterialLocalizations.of(context).searchFieldLabel,
                onPressed: () => setState(() {
                  _searching = !_searching;
                  if (!_searching) _query.clear();
                }),
                icon: Icon(
                  _searching ? Icons.close_rounded : Icons.search_rounded,
                ),
              ),
              if (loggedIn)
                IconButton(
                  tooltip: tr('sl_create'),
                  onPressed: _createShared,
                  icon: const Icon(Icons.group_add_rounded),
                ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: _create,
            icon: const Icon(Icons.add_rounded),
            label: Text(tr('create_list')),
          ),
          body: CustomScrollView(
            slivers: [
              if (q.isEmpty)
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 200,
                    child: CarouselView.weighted(
                      flexWeights: const [3, 2, 1],
                      itemSnapping: true,
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      onTap: (i) {
                        final s = _systems[i];
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ListDetailScreen.system(
                              title: s.title,
                              refs: s.refs,
                            ),
                          ),
                        );
                      },
                      children: [
                        for (final s in _systems) _SystemTile(system: s),
                      ],
                    ),
                  ),
                ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 22, 8, 10),
                sliver: SliverToBoxAdapter(
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          tr('my_lists'),
                          style: TextStyle(
                            fontFamily: AppTheme.displayFont,
                            fontWeight: FontWeight.w700,
                            fontSize: 17,
                            color: scheme.onSurface,
                          ),
                        ),
                      ),
                      PopupMenuButton<_ListsSort>(
                        initialValue: _sort,
                        onSelected: _setSort,
                        itemBuilder: (_) => [
                          for (final (s, key) in [
                            (_ListsSort.recent, 'lists_sort_recent'),
                            (_ListsSort.title, 'list_sort_title'),
                            (_ListsSort.size, 'lists_sort_size'),
                          ])
                            PopupMenuItem(value: s, child: Text(tr(key))),
                        ],
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            spacing: 6,
                            children: [
                              Icon(
                                Icons.sort_rounded,
                                size: 20,
                                color: scheme.primary,
                              ),
                              Text(
                                tr(switch (_sort) {
                                  _ListsSort.recent => 'lists_sort_recent',
                                  _ListsSort.title => 'list_sort_title',
                                  _ListsSort.size => 'lists_sort_size',
                                }),
                                style: TextStyle(
                                  fontFamily: AppTheme.bodyFont,
                                  fontWeight: FontWeight.w700,
                                  color: scheme.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (own.isEmpty && shared.isEmpty)
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverToBoxAdapter(
                    child: Text(
                      tr('no_lists_yet'),
                      style: TextStyle(
                        fontFamily: AppTheme.bodyFont,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
                sliver: SliverLayoutBuilder(
                  builder: (context, box) {
                    final w = box.crossAxisExtent;
                    final cols = (w / 200).floor().clamp(2, 6);
                    final cell = (w - (cols - 1) * 12) / cols;
                    return SliverGrid(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: cols,
                        mainAxisSpacing: 16,
                        crossAxisSpacing: 12,
                        childAspectRatio: cell / (cell + 84),
                      ),
                      delegate: SliverChildListDelegate([
                        for (final l in own)
                          _ListCard(
                            name: l.name,
                            items: items[l.id]!,
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => ListDetailScreen(listId: l.id),
                              ),
                            ),
                            onLongPress: () => _listActions(l),
                          ),
                        for (final s in shared)
                          _ListCard(
                            name: s.name,
                            items: const [],
                            shared: s,
                            onTap: () async {
                              await Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => SharedListScreen(
                                    listId: s.id,
                                    initialName: s.name,
                                  ),
                                ),
                              );
                              _loadShared();
                            },
                          ),
                      ]),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Системный список в карусели: обложка и подпись-таблетка на ней.
class _SystemTile extends StatelessWidget {
  final _System system;
  const _SystemTile({required this.system});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final refs = system.refs();
    final items = resolveItems(refs.take(4));
    return Stack(
      fit: StackFit.expand,
      children: [
        ListCover(
          items: items,
          radius: 0,
          empty: ColoredBox(
            color: scheme.secondaryContainer,
            child: Icon(
              system.icon,
              size: 40,
              color: scheme.onSecondaryContainer,
            ),
          ),
        ),
        Positioned(
          left: 10,
          right: 10,
          bottom: 10,
          child: LayoutBuilder(
            builder: (context, box) {
              final wide = box.maxWidth > 150;
              // Краешек карусели: места хватает только на значок.
              if (box.maxWidth < 90) {
                return Align(
                  alignment: Alignment.bottomLeft,
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: scheme.secondaryContainer,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      system.icon,
                      size: 18,
                      color: scheme.onSecondaryContainer,
                    ),
                  ),
                );
              }
              return Align(
                alignment: Alignment.bottomLeft,
                child: Container(
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: scheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 6,
                    children: [
                      Icon(
                        system.icon,
                        size: 18,
                        color: scheme.onSecondaryContainer,
                      ),
                      Flexible(
                        child: Text(
                          wide
                              ? '${system.title} · ${refs.length}'
                              : '${refs.length}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppTheme.bodyFont,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                            color: scheme.onSecondaryContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Карточка своего или совместного списка: квадратная обложка, имя,
/// счёт и полоса просмотренного.
class _ListCard extends StatelessWidget {
  final String name;
  final List<ListItem> items;
  final SharedListSummary? shared;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  const _ListCard({
    required this.name,
    required this.items,
    this.shared,
    required this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final stats = ListStats.of(items);
    final sh = shared;
    final meta = sh != null
        ? '${trf('sl_members_n', {'n': sh.members})} · ${trn('list_items', sh.items)}'
        : stats.total == 0
        ? trn('list_items', 0)
        // «Посмотрено 7 из 10» уже называет размер списка.
        : trf('list_seen_of', {'a': stats.seen, 'b': stats.total});
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ListCover(
                  items: items,
                  empty: ColoredBox(
                    color: sh != null
                        ? scheme.tertiaryContainer
                        : scheme.surfaceContainerHigh,
                    child: Icon(
                      sh != null
                          ? Icons.groups_rounded
                          : Icons.playlist_play_rounded,
                      size: 40,
                      color: sh != null
                          ? scheme.onTertiaryContainer
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                if (sh != null)
                  Positioned(
                    left: 8,
                    top: 8,
                    child: Container(
                      height: 28,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: scheme.tertiaryContainer,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 4,
                        children: [
                          Icon(
                            Icons.groups_rounded,
                            size: 16,
                            color: scheme.onTertiaryContainer,
                          ),
                          Text(
                            tr('list_shared'),
                            style: TextStyle(
                              fontFamily: AppTheme.bodyFont,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                              color: scheme.onTertiaryContainer,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Text(
            name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: AppTheme.displayFont,
              fontWeight: FontWeight.w700,
              fontSize: 14,
              height: 1.2,
              color: scheme.onSurface,
            ),
          ),
          Text(
            meta,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: AppTheme.bodyFont,
              fontSize: 12,
              color: scheme.onSurfaceVariant,
            ),
          ),
          if (sh == null && stats.total > 0)
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: SizedBox(
                height: 6,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(color: scheme.surfaceContainerHighest),
                    FractionallySizedBox(
                      alignment: AlignmentDirectional.centerStart,
                      widthFactor: stats.progress,
                      child: ColoredBox(color: scheme.primary),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
