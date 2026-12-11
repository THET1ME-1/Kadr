import 'package:flutter/material.dart';

import '../../l10n/strings.dart';
import '../../models/diary_book.dart';
import '../../services/movie_repository.dart';
import '../../theme/app_theme.dart';
import '../../utils/diary_catalog.dart';
import '../../widgets/diary/diary_parts.dart';
import '../../widgets/fit_text.dart';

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
                        kPlaceIcons[p.icon] ?? Icons.place_rounded,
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
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          TextField(
            controller: _name,
            autofocus: widget.place == null,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: tr('place_name')),
          ),
          const SizedBox(height: 22),
          Text(tr('place_icon'), style: label()),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, box) {
              final cols = (box.maxWidth / 64).floor().clamp(5, 10);
              return GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: cols,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                children: [
                  for (final e in kPlaceIcons.entries)
                    Material(
                      color: e.key == _icon
                          ? scheme.secondaryContainer
                          : scheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(18),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => setState(() => _icon = e.key),
                        child: Icon(
                          e.value,
                          color: e.key == _icon
                              ? scheme.onSecondaryContainer
                              : scheme.onSurface,
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 22),
          Text(tr('place_preview'), style: label()),
          const SizedBox(height: 10),
          DiaryRow(
            height: 44,
            children: [
              DiaryChip(
                icon: kPlaceIcons[_icon],
                label: name.isEmpty ? tr('diary_add_place') : name,
                selected: true,
                onTap: () {},
              ),
              for (final p in kBuiltinPlaces.take(2))
                DiaryChip(icon: p.icon, label: tr(p.labelKey), onTap: () {}),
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
