import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/strings.dart';
import '../../theme/app_theme.dart';
import '../../utils/diary_catalog.dart';
import '../../widgets/fit_text.dart';

/// Открывает экран всех значков. Возвращает ключ выбранного или null.
Future<String?> openIconPicker(BuildContext context, {String? selected}) =>
    Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => IconPickerScreen(selected: selected)),
    );

/// Все значки Material с поиском: сверху подходящие местам, ниже все
/// остальные. Ищет по русским словам мест и по английским названиям.
class IconPickerScreen extends StatefulWidget {
  final String? selected;
  const IconPickerScreen({super.key, this.selected});

  @override
  State<IconPickerScreen> createState() => _IconPickerScreenState();
}

class _IconPickerScreenState extends State<IconPickerScreen> {
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// Ключи, подходящие запросу: сначала по русским словам, затем по
  /// названию («local_cafe» ищется и как «local cafe»).
  List<String> _found(String q) {
    final byTag = [
      for (final e in kPlaceIconTags.entries)
        if (e.value.contains(q)) e.key,
    ];
    return [
      ...byTag,
      for (final k in kMaterialIcons.keys)
        if (!byTag.contains(k) && k.replaceAll('_', ' ').contains(q)) k,
    ];
  }

  void _pick(String key) {
    HapticFeedback.selectionClick();
    Navigator.of(context).pop(key);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final q = _search.text.trim().toLowerCase();
    final found = q.isEmpty ? null : _found(q);
    Widget head(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 4, 10),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: AppTheme.bodyFont,
          fontWeight: FontWeight.w600,
          fontSize: 12.5,
          color: scheme.onSurfaceVariant,
        ),
      ),
    );
    Widget grid(List<String> keys) => SliverGrid(
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 64,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
      ),
      delegate: SliverChildBuilderDelegate(
        (context, i) => _Cell(
          icon: kMaterialIcons[keys[i]] ?? placeIconOf(keys[i]),
          label: keys[i],
          selected: keys[i] == widget.selected,
          onTap: () => _pick(keys[i]),
        ),
        childCount: keys.length,
      ),
    );

    return Scaffold(
      appBar: AppBar(title: FitText(tr('place_icon'))),
      body: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            sliver: SliverToBoxAdapter(
              child: SearchBar(
                controller: _search,
                hintText: tr('icon_search'),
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
          ),
          if (found != null) ...[
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverToBoxAdapter(
                child: head(
                  found.isEmpty
                      ? tr('icon_none')
                      : trf('icon_found_n', {'n': found.length}),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              sliver: grid(found),
            ),
          ] else ...[
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverToBoxAdapter(child: head(tr('icon_for_places'))),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: grid(kPlaceIconTags.keys.toList()),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverToBoxAdapter(
                child: head(trf('icon_all_n', {'n': kMaterialIcons.length})),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              sliver: grid(kMaterialIcons.keys.toList()),
            ),
          ],
        ],
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _Cell({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: label.replaceAll('_', ' '),
      child: Material(
        color: selected ? scheme.primary : scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Icon(
            icon,
            color: selected ? scheme.onPrimary : scheme.onSurface,
          ),
        ),
      ),
    );
  }
}
