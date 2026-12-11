import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/strings.dart';
import '../../models/diary_book.dart';
import '../../services/movie_repository.dart';
import '../../theme/app_theme.dart';
import '../../utils/diary_catalog.dart';
import '../../widgets/diary/diary_parts.dart';
import '../../widgets/diary/mood_animation.dart';
import '../../widgets/fit_text.dart';

/// Открывает экран всех эмоций. Возвращает новый выбор или null, если
/// человек ушёл назад, не нажав «Готово».
Future<List<String>?> openEmotionScreen(
  BuildContext context,
  List<String> selected,
) => Navigator.of(context).push<List<String>>(
  MaterialPageRoute(builder: (_) => EmotionScreen(selected: selected)),
);

/// Все эмоции: поиск, выбранное сверху, вкладки групп и сетка плиток.
class EmotionScreen extends StatefulWidget {
  final List<String> selected;
  const EmotionScreen({super.key, required this.selected});

  @override
  State<EmotionScreen> createState() => _EmotionScreenState();
}

class _EmotionScreenState extends State<EmotionScreen>
    with SingleTickerProviderStateMixin {
  final _repo = MovieRepository.instance;
  late final List<String> _sel = [...widget.selected];
  final _search = TextEditingController();
  late final TabController _tabs = TabController(
    length: kMoodGroups.length + 1,
    vsync: this,
  );

  @override
  void initState() {
    super.initState();
    // Открываемся на группе первой выбранной эмоции.
    final first = _sel.isEmpty ? null : _sel.first;
    final i = kMoodGroups.indexWhere(
      (g) => g.moods.any((m) => m.emoji == first),
    );
    if (i >= 0) {
      _tabs.index = i;
    } else if (first != null && _repo.diaryBook.mood(first) != null) {
      _tabs.index = kMoodGroups.length;
    }
    _search.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _search.dispose();
    _tabs.dispose();
    super.dispose();
  }

  void _toggle(String emoji) {
    HapticFeedback.selectionClick();
    setState(() => _sel.contains(emoji) ? _sel.remove(emoji) : _sel.add(emoji));
  }

  /// Свои эмоции: эмодзи и подпись.
  List<(String, String)> get _mine => [
    for (final m in _repo.diaryBook.liveMoods) (m.emoji, m.label),
  ];

  /// Совпадения поиска по подписям на всех языках каталога и по своим.
  List<(String, String)> _found(String q) {
    final needle = q.toLowerCase();
    return [
      for (final g in kMoodGroups)
        for (final m in g.moods)
          if (m.labels.values.any((l) => l.toLowerCase().contains(needle)) ||
              m.emoji == q)
            (m.emoji, m.label),
      for (final m in _mine)
        if (m.$2.toLowerCase().contains(needle) || m.$1 == q) m,
    ];
  }

  Future<void> _newMood({String? label, DiaryMood? edit}) async {
    final m = await Navigator.of(context).push<DiaryMood>(
      MaterialPageRoute(
        builder: (_) => MoodEditScreen(label: label, mood: edit),
      ),
    );
    if (m == null || !mounted) return;
    setState(() {
      if (!_sel.contains(m.emoji)) _sel.add(m.emoji);
      _search.clear();
      _tabs.index = kMoodGroups.length;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final q = _search.text.trim();
    return ListenableBuilder(
      listenable: _repo,
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: FitText(tr('diary_emotions'))),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: SearchBar(
                controller: _search,
                hintText: tr('emo_search'),
                elevation: const WidgetStatePropertyAll(0),
                backgroundColor: WidgetStatePropertyAll(
                  scheme.surfaceContainerHigh,
                ),
                leading: const Padding(
                  padding: EdgeInsets.only(left: 4),
                  child: Icon(Icons.search_rounded),
                ),
                trailing: [
                  if (q.isNotEmpty)
                    IconButton(
                      onPressed: _search.clear,
                      icon: const Icon(Icons.close_rounded),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: Text(
                trf('emo_selected_n', {'n': _sel.length}),
                style: TextStyle(
                  fontFamily: AppTheme.bodyFont,
                  fontWeight: FontWeight.w600,
                  fontSize: 12.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(left: 16),
              child: _sel.isEmpty
                  ? SizedBox(
                      height: 44,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          tr('emo_none'),
                          style: TextStyle(
                            fontFamily: AppTheme.bodyFont,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    )
                  : DiaryRow(
                      height: 44,
                      children: [
                        for (final e in _sel)
                          InputChip(
                            avatar: MoodAnimation(
                              emoji: e,
                              size: 22,
                              play: true,
                            ),
                            label: Text(moodLabel(e)),
                            selected: true,
                            showCheckmark: false,
                            onDeleted: () => _toggle(e),
                            onPressed: () => _toggle(e),
                          ),
                      ],
                    ),
            ),
            if (q.isEmpty)
              TabBar(
                controller: _tabs,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                tabs: [
                  for (final g in kMoodGroups)
                    _tab(
                      g.name,
                      g.moods.where((m) => _sel.contains(m.emoji)).length,
                    ),
                  _tab(
                    tr('emo_mine'),
                    _mine.where((m) => _sel.contains(m.$1)).length,
                  ),
                ],
              ),
            Expanded(
              child: q.isNotEmpty
                  ? _grid(_found(q), addLabel: q)
                  : TabBarView(
                      controller: _tabs,
                      children: [
                        for (final g in kMoodGroups)
                          _grid([for (final m in g.moods) (m.emoji, m.label)]),
                        _grid(_mine, mine: true),
                      ],
                    ),
            ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: FilledButton(
            onPressed: () => Navigator.of(context).pop(_sel),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            child: Text(
              _sel.isEmpty ? tr('done') : trf('done_n', {'n': _sel.length}),
            ),
          ),
        ),
      ),
    );
  }

  Widget _tab(String name, int n) => Tab(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        Text(name),
        if (n > 0)
          Badge.count(
            count: n,
            backgroundColor: Theme.of(context).colorScheme.primary,
            textColor: Theme.of(context).colorScheme.onPrimary,
          ),
      ],
    ),
  );

  /// Сетка плиток: колонок столько, сколько влезает по 112 dp, но не меньше
  /// трёх. В конце плитка «Своя», а при поиске — «Сделать своей».
  Widget _grid(
    List<(String, String)> items, {
    bool mine = false,
    String? addLabel,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, box) {
        final cols = (box.maxWidth / 112).floor().clamp(3, 8);
        return GridView.count(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          crossAxisCount: cols,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          // Чуть выше ширины: на 320 dp в квадрат не влезали две строки
          // подписи под эмодзи.
          childAspectRatio: 0.86,
          children: [
            for (final (emoji, label) in items)
              _MoodTile(
                emoji: emoji,
                label: label,
                selected: _sel.contains(emoji),
                onTap: () => _toggle(emoji),
                onLongPress: mine
                    ? () => _newMood(edit: _repo.diaryBook.mood(emoji))
                    : null,
              ),
            if (mine || addLabel != null)
              Material(
                color: Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                  side: BorderSide(color: scheme.outline),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => _newMood(label: addLabel),
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      spacing: 6,
                      children: [
                        Icon(
                          Icons.add_rounded,
                          size: 30,
                          color: scheme.primary,
                        ),
                        Text(
                          addLabel == null
                              ? tr('emo_add')
                              : trf('emo_new_from', {'q': addLabel}),
                          textAlign: TextAlign.center,
                          maxLines: 3,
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
                ),
              ),
          ],
        );
      },
    );
  }
}

class _MoodTile extends StatelessWidget {
  final String emoji;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  const _MoodTile({
    required this.emoji,
    required this.label,
    required this.selected,
    required this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = selected ? scheme.onSecondaryContainer : scheme.onSurface;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: selected
            ? scheme.secondaryContainer
            : scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: Stack(
            children: [
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    spacing: 8,
                    children: [
                      // Оживает при выборе: огонь горит, слёзы текут.
                      MoodAnimation(emoji: emoji, size: 40, play: selected),
                      Text(
                        label,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AppTheme.bodyFont,
                          fontWeight: FontWeight.w600,
                          fontSize: 12.5,
                          height: 1.15,
                          color: fg,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (selected)
                Positioned(
                  top: 8,
                  right: 8,
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: scheme.primary,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.check_rounded,
                      size: 15,
                      color: scheme.onPrimary,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Своя эмоция: эмодзи и слово. С [mood] правит и удаляет её.
class MoodEditScreen extends StatefulWidget {
  final String? label;
  final DiaryMood? mood;
  const MoodEditScreen({super.key, this.label, this.mood});

  @override
  State<MoodEditScreen> createState() => _MoodEditScreenState();
}

class _MoodEditScreenState extends State<MoodEditScreen> {
  late final _emoji = TextEditingController(text: widget.mood?.emoji ?? '');
  late final _label = TextEditingController(
    text: widget.mood?.label ?? widget.label ?? '',
  );

  @override
  void initState() {
    super.initState();
    _emoji.addListener(() => setState(() {}));
    _label.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _emoji.dispose();
    _label.dispose();
    super.dispose();
  }

  /// Первый символ поля эмодзи: человек мог ввести два или с пробелом.
  String get _glyph {
    final t = _emoji.text.trim();
    return t.isEmpty ? '' : t.characters.first;
  }

  Future<void> _save() async {
    final e = _glyph, l = _label.text.trim();
    if (e.isEmpty || l.isEmpty) return;
    final repo = MovieRepository.instance;
    final clash =
        moodDef(e) != null ||
        (e != widget.mood?.emoji && repo.diaryBook.mood(e)?.deleted == false);
    if (clash) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(tr('emo_taken'))));
      return;
    }
    if (widget.mood != null && widget.mood!.emoji != e) {
      await repo.deleteMood(widget.mood!.emoji);
    }
    final m = DiaryMood(emoji: e, label: l);
    await repo.saveMood(m);
    if (mounted) Navigator.of(context).pop(m);
  }

  Future<void> _delete() async {
    await MovieRepository.instance.deleteMood(widget.mood!.emoji);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ready = _glyph.isNotEmpty && _label.text.trim().isNotEmpty;
    return Scaffold(
      appBar: AppBar(
        leading: const CloseButton(),
        title: FitText(tr('emo_new_title')),
        actions: [
          if (widget.mood != null)
            IconButton(
              tooltip: tr('emo_delete'),
              onPressed: _delete,
              icon: const Icon(Icons.delete_outline_rounded),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Center(
            child: Container(
              width: 112,
              height: 112,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: scheme.secondaryContainer,
                borderRadius: BorderRadius.circular(28),
              ),
              child: Text(
                _glyph.isEmpty ? '🙂' : _glyph,
                style: const TextStyle(fontSize: 52),
              ),
            ),
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _emoji,
            autofocus: widget.mood == null,
            decoration: InputDecoration(labelText: tr('emo_new_emoji')),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _label,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: tr('emo_new_label')),
            onSubmitted: (_) => _save(),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: FilledButton(
          onPressed: ready ? _save : null,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
          child: Text(tr('save')),
        ),
      ),
    );
  }
}
