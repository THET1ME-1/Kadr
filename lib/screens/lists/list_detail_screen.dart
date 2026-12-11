import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/strings.dart';
import '../../services/movie_repository.dart';
import '../../theme/app_theme.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/poster.dart';
import '../../widgets/undo_snack.dart';
import 'list_edit_screen.dart';
import 'list_items.dart';
import 'list_picker_sheet.dart';
import '../when_watched_sheet.dart';

enum _Filter { all, unseen, seen }

enum _Sort { own, title, score, year }

/// Экран одного списка. Свой список — по [listId]: правка, порядок,
/// добавление и «Убрать из списка». Системный (избранное, «Буду смотреть»)
/// — по [refs] и [title], только смотреть и открывать.
class ListDetailScreen extends StatefulWidget {
  final String? listId;
  final String? title;
  final List<String> Function()? refs;
  const ListDetailScreen({super.key, required String this.listId})
    : title = null,
      refs = null;
  const ListDetailScreen.system({
    super.key,
    required String this.title,
    required this.refs,
  }) : listId = null;

  @override
  State<ListDetailScreen> createState() => _ListDetailScreenState();
}

class _ListDetailScreenState extends State<ListDetailScreen> {
  final _repo = MovieRepository.instance;
  var _filter = _Filter.all;
  var _sort = _Sort.own;
  var _reorder = false;

  bool get _own => widget.listId != null;

  List<ListItem> _shown(List<ListItem> all) {
    final out = [
      for (final i in all)
        if (_filter == _Filter.all || (_filter == _Filter.seen) == i.seen) i,
    ];
    switch (_sort) {
      case _Sort.own:
        break;
      case _Sort.title:
        out.sort((a, b) => a.title.compareTo(b.title));
      case _Sort.score:
        out.sort((a, b) => (b.score ?? -1).compareTo(a.score ?? -1));
      case _Sort.year:
        out.sort((a, b) => (b.year ?? 0).compareTo(a.year ?? 0));
    }
    return out;
  }

  Future<void> _deleteList() async {
    final l = _repo.listById(widget.listId!)!;
    final messenger = ScaffoldMessenger.of(context);
    await _repo.deleteList(l.id);
    if (!mounted) return;
    Navigator.of(context).pop();
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        undoSnackBar(
          text: trf('list_deleted', {'name': l.name}),
          label: tr('view_restore'),
          onUndo: () => _repo.restoreList(l.id),
        ),
      );
  }

  Future<void> _remove(ListItem it) async {
    final id = widget.listId!;
    final at = await _repo.removeFromList(id, it.ref);
    if (at == null || !mounted) return;
    HapticFeedback.selectionClick();
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        undoSnackBar(
          text: trf('list_removed', {'title': it.title}),
          label: tr('view_restore'),
          onUndo: () => _repo.insertIntoList(id, it.ref, at),
        ),
      );
  }

  /// Удержание позиции: что с ней сделать. Удаления из базы здесь нет.
  void _actions(ListItem it, int place) {
    final scheme = Theme.of(context).colorScheme;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: scheme.surfaceContainer,
      builder: (sheet) {
        Widget act(IconData icon, String key, VoidCallback onTap) => ListTile(
          leading: Icon(icon),
          title: Text(
            tr(key),
            style: const TextStyle(
              fontFamily: AppTheme.bodyFont,
              fontWeight: FontWeight.w600,
            ),
          ),
          onTap: () {
            Navigator.pop(sheet);
            onTap();
          },
        );
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Row(
                  spacing: 14,
                  children: [
                    Poster(
                      title: it.title,
                      url: it.poster,
                      width: 52,
                      radius: 10,
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 4,
                        children: [
                          Text(
                            it.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AppTheme.displayFont,
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                              color: scheme.onSurface,
                            ),
                          ),
                          Text(
                            [
                              if (it.year != null) '${it.year}',
                              if (_own) trf('list_place_n', {'n': place + 1}),
                              if (it.score != null)
                                '★ ${it.score!.toStringAsFixed(1)}',
                            ].join(' · '),
                            style: TextStyle(
                              fontFamily: AppTheme.bodyFont,
                              fontSize: 13,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              act(
                Icons.open_in_new_rounded,
                'list_act_open',
                () => it.open(context),
              ),
              if (_own)
                act(Icons.swap_vert_rounded, 'list_act_move', () {
                  setState(() {
                    _sort = _Sort.own;
                    _filter = _Filter.all;
                    _reorder = true;
                  });
                }),
              act(
                Icons.playlist_add_rounded,
                'list_act_other',
                () => showListPicker(context, it.ref),
              ),
              // Отметка фильма тем же окном, что в карточке. У сериала
              // просмотр отмечается сериями, на его экране.
              if (it.movie != null)
                act(
                  Icons.check_rounded,
                  'mark_watched',
                  () => showWhenWatchedSheet(context, it.movie!),
                ),
              if (_own)
                act(
                  Icons.remove_circle_outline_rounded,
                  'list_act_remove',
                  () => _remove(it),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                child: Text(
                  tr('list_base_hint'),
                  style: TextStyle(
                    fontFamily: AppTheme.bodyFont,
                    fontSize: 12.5,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: _repo,
      builder: (context, _) {
        final list = _own ? _repo.listById(widget.listId!) : null;
        final refs = list?.items ?? widget.refs?.call() ?? const [];
        final all = resolveItems(refs);
        final shown = _shown(all);
        final stats = ListStats.of(all);
        final title = list?.name ?? widget.title ?? '';
        return Scaffold(
          floatingActionButton: _own && !_reorder
              ? FloatingActionButton.extended(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ListAddScreen(listId: widget.listId!),
                    ),
                  ),
                  icon: const Icon(Icons.add_rounded),
                  label: Text(tr('list_add')),
                )
              : null,
          body: CustomScrollView(
            slivers: [
              SliverAppBar(
                pinned: true,
                expandedHeight: all.isEmpty ? null : 200,
                title: _reorder ? Text(tr('list_reorder')) : null,
                // Значки поверх постеров — в тональных кружках, иначе
                // теряются на светлых кадрах.
                actionsIconTheme: IconThemeData(
                  color: scheme.onSecondaryContainer,
                ),
                leading: Padding(
                  padding: const EdgeInsets.all(6),
                  child: IconButton.filledTonal(
                    tooltip: MaterialLocalizations.of(
                      context,
                    ).backButtonTooltip,
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                ),
                actions: [
                  if (all.isNotEmpty && !_reorder)
                    PopupMenuButton<_Sort>(
                      tooltip: tr('list_sort_own'),
                      initialValue: _sort,
                      onSelected: (s) => setState(() => _sort = s),
                      style: IconButton.styleFrom(
                        backgroundColor: scheme.secondaryContainer,
                      ),
                      icon: const Icon(Icons.swap_vert_rounded),
                      itemBuilder: (_) => [
                        for (final (s, key) in [
                          (_Sort.own, 'list_sort_own'),
                          (_Sort.title, 'list_sort_title'),
                          (_Sort.score, 'list_sort_score'),
                          (_Sort.year, 'list_sort_year'),
                        ])
                          if (_own || s != _Sort.own)
                            PopupMenuItem(value: s, child: Text(tr(key))),
                      ],
                    ),
                  if (_reorder)
                    TextButton(
                      onPressed: () => setState(() => _reorder = false),
                      child: Text(tr('done')),
                    )
                  else if (_own)
                    PopupMenuButton<String>(
                      style: IconButton.styleFrom(
                        backgroundColor: scheme.secondaryContainer,
                      ),
                      onSelected: (v) async {
                        switch (v) {
                          case 'edit':
                            await openListEdit(context, list: list);
                          case 'order':
                            setState(() {
                              _sort = _Sort.own;
                              _filter = _Filter.all;
                              _reorder = true;
                            });
                          case 'delete':
                            await _deleteList();
                        }
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: 'edit',
                          child: Text(tr('list_edit')),
                        ),
                        PopupMenuItem(
                          value: 'order',
                          child: Text(tr('list_reorder')),
                        ),
                        PopupMenuItem(
                          value: 'delete',
                          child: Text(tr('delete_list')),
                        ),
                      ],
                    ),
                ],
                flexibleSpace: all.isEmpty
                    ? null
                    : FlexibleSpaceBar(
                        background: Stack(
                          fit: StackFit.expand,
                          children: [
                            ListCover(items: all, row: true, radius: 0),
                            DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    scheme.surface.withValues(alpha: 0.25),
                                    scheme.surface.withValues(alpha: 0.45),
                                    scheme.surface,
                                  ],
                                  stops: const [0, 0.5, 1],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontFamily: AppTheme.displayFont,
                          fontWeight: FontWeight.w800,
                          fontSize: 24,
                          height: 1.15,
                          letterSpacing: -0.5,
                          color: scheme.onSurface,
                        ),
                      ),
                      if (list?.description != null)
                        Text(
                          list!.description!,
                          style: TextStyle(
                            fontFamily: AppTheme.bodyFont,
                            fontSize: 14,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      if (all.isNotEmpty) _StatsRow(stats: stats),
                      // Фильтр на всю ширину: сортировка ушла в шапку,
                      // иначе «Не смотрел» переносился на две строки.
                      if (all.isNotEmpty && !_reorder)
                        SegmentedButton<_Filter>(
                          showSelectedIcon: false,
                          segments: [
                            for (final (f, key) in [
                              (_Filter.all, 'list_f_all'),
                              (_Filter.unseen, 'list_f_unseen'),
                              (_Filter.seen, 'list_f_seen'),
                            ])
                              ButtonSegment(
                                value: f,
                                label: Text(
                                  tr(key),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          selected: {_filter},
                          onSelectionChanged: (s) =>
                              setState(() => _filter = s.first),
                        ),
                    ],
                  ),
                ),
              ),
              if (all.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: EmptyState(
                    icon: Icons.list_alt_rounded,
                    title: tr('list_empty'),
                    subtitle: _own ? tr('list_empty_hint') : '',
                  ),
                )
              else if (_reorder)
                SliverReorderableList(
                  itemCount: all.length,
                  onReorder: (from, to) {
                    final ref = all[from].ref;
                    _repo.moveInList(
                      widget.listId!,
                      ref,
                      to > from ? to - 1 : to,
                    );
                  },
                  itemBuilder: (context, i) => _ReorderRow(
                    key: ValueKey(all[i].ref),
                    item: all[i],
                    index: i,
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
                  sliver: SliverLayoutBuilder(
                    builder: (context, box) {
                      final w = box.crossAxisExtent;
                      final cols = (w / 130).floor().clamp(3, 8);
                      final cell = (w - (cols - 1) * 8) / cols;
                      return SliverGrid(
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: cols,
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 8,
                          childAspectRatio: cell / (cell * 1.5 + 42),
                        ),
                        delegate: SliverChildBuilderDelegate((context, i) {
                          final it = shown[i];
                          final place = all.indexOf(it);
                          return _PosterCell(
                            item: it,
                            width: cell,
                            number: _sort == _Sort.own && _own
                                ? place + 1
                                : null,
                            onTap: () => it.open(context),
                            onLongPress: () => _actions(it, place),
                          );
                        }, childCount: shown.length),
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

/// Три плитки итогов: посмотрено, средняя, сколько часов осталось.
class _StatsRow extends StatelessWidget {
  final ListStats stats;
  const _StatsRow({required this.stats});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget tile(String big, String? unit, String label, {bool accent = false}) {
      final fg = accent ? scheme.onPrimaryContainer : scheme.onSurface;
      return Expanded(
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          decoration: BoxDecoration(
            color: accent
                ? scheme.primaryContainer
                : scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: big),
                      if (unit != null)
                        TextSpan(
                          text: unit,
                          style: TextStyle(
                            fontSize: 14,
                            color: fg.withValues(alpha: 0.7),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTheme.bodyFont,
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                  color: accent
                      ? fg.withValues(alpha: 0.85)
                      : scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return DefaultTextStyle.merge(
      style: TextStyle(
        fontFamily: AppTheme.displayFont,
        fontWeight: FontWeight.w800,
        fontSize: 22,
        color: scheme.onSurface,
      ),
      child: Row(
        spacing: 8,
        children: [
          tile(
            '${stats.seen}',
            ' / ${stats.total}',
            tr('list_stat_seen'),
            accent: true,
          ),
          if (stats.average != null)
            tile(stats.average!.toStringAsFixed(1), null, tr('list_stat_avg')),
          if (stats.leftHours > 0)
            tile(
              '${stats.leftHours}',
              ' ${tr('list_hours')}',
              tr('list_stat_left'),
            ),
        ],
      ),
    );
  }
}

/// Постер в сетке списка: номер в своём порядке, оценка, пометка сериала.
class _PosterCell extends StatelessWidget {
  final ListItem item;
  final double width;
  final int? number;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  const _PosterCell({
    required this.item,
    required this.width,
    this.number,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget pill(Widget child, Color bg) => Container(
      height: 24,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: child,
    );
    return GestureDetector(
      onTap: onTap,
      onLongPress: () {
        HapticFeedback.mediumImpact();
        onLongPress();
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          Stack(
            children: [
              Poster(
                title: item.title,
                url: item.poster,
                width: width,
                radius: 16,
              ),
              if (number != null)
                Positioned(
                  left: 6,
                  top: 6,
                  child: pill(
                    Text(
                      '$number',
                      style: TextStyle(
                        fontFamily: AppTheme.bodyFont,
                        fontWeight: FontWeight.w700,
                        fontSize: 11.5,
                        color: scheme.onSurface,
                      ),
                    ),
                    scheme.surfaceContainerLow,
                  ),
                ),
              if (item.isSeries)
                Positioned(
                  right: 6,
                  top: 6,
                  child: pill(
                    Text(
                      tr('list_tv'),
                      style: TextStyle(
                        fontFamily: AppTheme.bodyFont,
                        fontWeight: FontWeight.w700,
                        fontSize: 11,
                        color: scheme.onTertiaryContainer,
                      ),
                    ),
                    scheme.tertiaryContainer,
                  ),
                ),
              if (item.seen && item.score != null)
                Positioned(
                  right: 6,
                  bottom: 6,
                  child: pill(
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 2,
                      children: [
                        Icon(
                          Icons.star_rounded,
                          size: 14,
                          color: scheme.onPrimaryContainer,
                        ),
                        Text(
                          item.score!.toStringAsFixed(1),
                          style: TextStyle(
                            fontFamily: AppTheme.displayFont,
                            fontWeight: FontWeight.w800,
                            fontSize: 11.5,
                            color: scheme.onPrimaryContainer,
                          ),
                        ),
                      ],
                    ),
                    scheme.primaryContainer,
                  ),
                ),
            ],
          ),
          Text(
            item.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: AppTheme.bodyFont,
              fontWeight: FontWeight.w600,
              fontSize: 12.5,
              height: 1.2,
              color: scheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

/// Строка режима перестановки: номер, постер, название, ручка.
class _ReorderRow extends StatelessWidget {
  final ListItem item;
  final int index;
  const _ReorderRow({super.key, required this.item, required this.index});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      child: ListTile(
        leading: SizedBox(
          width: 72,
          child: Row(
            spacing: 10,
            children: [
              SizedBox(
                width: 22,
                child: Text(
                  '${index + 1}',
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    fontFamily: AppTheme.displayFont,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              Poster(title: item.title, url: item.poster, width: 36, radius: 8),
            ],
          ),
        ),
        title: Text(
          item.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontFamily: AppTheme.bodyFont,
            fontWeight: FontWeight.w600,
          ),
        ),
        trailing: ReorderableDragStartListener(
          index: index,
          child: const Padding(
            padding: EdgeInsets.all(8),
            child: Icon(Icons.drag_handle_rounded),
          ),
        ),
      ),
    );
  }
}
