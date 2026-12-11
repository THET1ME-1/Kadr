import 'package:flutter/material.dart';

import '../../l10n/strings.dart';
import '../../models/diary_book.dart';
import '../../services/movie_repository.dart';
import '../../theme/app_theme.dart';
import '../../utils/diary_catalog.dart';
import '../../widgets/diary/diary_parts.dart';
import '../../widgets/fit_text.dart';
import 'icon_picker_screen.dart';

/// Заводит или правит своё место. Возвращает сохранённое или null.
Future<DiaryPlace?> openPlaceEdit(BuildContext context, {DiaryPlace? place}) =>
    Navigator.of(context).push<DiaryPlace>(
      MaterialPageRoute(builder: (_) => PlaceEditScreen(place: place)),
    );

/// «Мои места»: стандартные и свои, со счётом просмотров. Тап по своему
/// открывает правку.
class PlacesScreen extends StatelessWidget {
  const PlacesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final repo = MovieRepository.instance;
    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        final usage = repo.diaryUsage().places;
        String meta(String code, {bool builtin = false}) {
          final n = usage[code] ?? 0;
          final views = n > 0 ? trn('place_views', n) : tr('place_never');
          return builtin ? '${tr('place_builtin')} · $views' : views;
        }

        Widget row(IconData icon, String name, String sub, VoidCallback? tap) =>
            Material(
              color: scheme.surfaceContainer,
              child: ListTile(
                minTileHeight: 64,
                onTap: tap,
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: scheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    icon,
                    size: 20,
                    color: scheme.onSecondaryContainer,
                  ),
                ),
                title: Text(
                  name,
                  style: const TextStyle(
                    fontFamily: AppTheme.bodyFont,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                subtitle: Text(sub),
                trailing: tap == null
                    ? null
                    : const Icon(Icons.chevron_right_rounded),
              ),
            );

        return Scaffold(
          appBar: AppBar(title: FitText(tr('diary_my_places'))),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => openPlaceEdit(context),
            icon: const Icon(Icons.add_rounded),
            label: Text(tr('diary_add_place')),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Column(
                  spacing: 2,
                  children: [
                    for (final p in kBuiltinPlaces)
                      row(
                        p.icon,
                        tr(p.labelKey),
                        meta(p.code, builtin: true),
                        null,
                      ),
                    for (final p in repo.diaryBook.livePlaces)
                      row(
                        placeIconOf(p.icon),
                        p.name,
                        meta(p.id),
                        () => openPlaceEdit(context, place: p),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Своё место: название и значок, внизу — как оно встанет в дневник.
class PlaceEditScreen extends StatefulWidget {
  final DiaryPlace? place;
  const PlaceEditScreen({super.key, this.place});

  @override
  State<PlaceEditScreen> createState() => _PlaceEditScreenState();
}

class _PlaceEditScreenState extends State<PlaceEditScreen> {
  late final _name = TextEditingController(text: widget.place?.name ?? '');
  late String _icon = widget.place?.icon ?? 'place';

  @override
  void initState() {
    super.initState();
    _name.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    final p = DiaryPlace(
      id:
          widget.place?.id ??
          'p${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}',
      name: name,
      icon: _icon,
    );
    await MovieRepository.instance.savePlace(p);
    if (mounted) Navigator.of(context).pop(p);
  }

  Future<void> _pickIcon() async {
    final key = await openIconPicker(context, selected: _icon);
    if (key != null && mounted) setState(() => _icon = key);
  }

  Future<void> _delete() async {
    await MovieRepository.instance.deletePlace(widget.place!.id);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final name = _name.text.trim();
    TextStyle label() => TextStyle(
      fontFamily: AppTheme.bodyFont,
      fontWeight: FontWeight.w600,
      fontSize: 12.5,
      color: scheme.onSurfaceVariant,
    );
    return Scaffold(
      appBar: AppBar(
        leading: const CloseButton(),
        title: FitText(tr(widget.place == null ? 'place_new' : 'place_edit')),
        actions: [
          if (widget.place != null)
            IconButton(
              tooltip: tr('place_delete'),
              onPressed: _delete,
              icon: const Icon(Icons.delete_outline_rounded),
            ),
        ],
      ),
      // Как «Новый человек»: сверху само место крупно, под ним имя и одна
      // строка значков с прокруткой вбок — без стены плиток в три ряда.
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              width: 104,
              height: 104,
              decoration: BoxDecoration(
                color: scheme.secondaryContainer,
                borderRadius: BorderRadius.circular(32),
              ),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: Icon(
                  placeIconOf(_icon),
                  key: ValueKey(_icon),
                  size: 48,
                  color: scheme.onSecondaryContainer,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            name.isEmpty ? tr('place_new') : name,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: AppTheme.displayFont,
              fontWeight: FontWeight.w700,
              fontSize: 18,
              color: name.isEmpty ? scheme.onSurfaceVariant : scheme.onSurface,
            ),
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _name,
            autofocus: widget.place == null,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: tr('place_name')),
          ),
          const SizedBox(height: 22),
          Text(tr('place_icon'), style: label()),
          const SizedBox(height: 10),
          // Ряд из пяти на всю ширину: поиск по всем значкам, выбранный и
          // три частых для мест.
          Row(
            spacing: 10,
            children: [
              for (final w in <Widget>[
                _IconPick(
                  icon: Icons.search_rounded,
                  search: true,
                  tooltip: tr('icon_search'),
                  onTap: _pickIcon,
                ),
                _IconPick(
                  icon: placeIconOf(_icon),
                  selected: true,
                  onTap: () {},
                ),
                for (final k
                    in kSuggestedPlaceIcons.where((k) => k != _icon).take(3))
                  _IconPick(
                    icon: placeIconOf(k),
                    onTap: () => setState(() => _icon = k),
                  ),
              ])
                Expanded(child: AspectRatio(aspectRatio: 1, child: w)),
            ],
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: FilledButton(
          onPressed: name.isEmpty ? null : _save,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
          child: Text(tr('save')),
        ),
      ),
    );
  }
}

/// Значок места в строке выбора: круг на всю отведённую клетку, выбранный
/// залит акцентом, поиск обведён и открывает экран всех значков.
class _IconPick extends StatelessWidget {
  final IconData icon;
  final bool selected;
  final bool search;
  final String? tooltip;
  final VoidCallback onTap;
  const _IconPick({
    required this.icon,
    this.selected = false,
    this.search = false,
    this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: tooltip,
      child: Material(
        color: selected
            ? scheme.primary
            : search
            ? Colors.transparent
            : scheme.surfaceContainerHigh,
        shape: CircleBorder(
          side: search ? BorderSide(color: scheme.outline) : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox.expand(
            child: Icon(
              icon,
              color: selected
                  ? scheme.onPrimary
                  : search
                  ? scheme.primary
                  : scheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}
