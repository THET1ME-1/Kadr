import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/strings.dart';
import '../../services/movie_repository.dart';
import '../../theme/app_theme.dart';

/// Лист «Списки» у фильма или сериала: галочка у каждого своего списка и
/// поле нового списка, куда позиция [ref] ляжет сразу.
Future<void> showListPicker(BuildContext context, String ref) {
  final scheme = Theme.of(context).colorScheme;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: scheme.surfaceContainer,
    builder: (_) => _ListPicker(ref: ref),
  );
}

class _ListPicker extends StatefulWidget {
  final String ref;
  const _ListPicker({required this.ref});

  @override
  State<_ListPicker> createState() => _ListPickerState();
}

class _ListPickerState extends State<_ListPicker> {
  final _repo = MovieRepository.instance;
  final _name = TextEditingController();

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

  Future<void> _create() async {
    final n = _name.text.trim();
    if (n.isEmpty) return;
    HapticFeedback.selectionClick();
    await _repo.createList(n, withRef: widget.ref);
    _name.clear();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: _repo,
      builder: (context, _) {
        final lists = _repo.lists;
        return SafeArea(
          child: Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                  child: Text(
                    tr('manage_lists'),
                    style: TextStyle(
                      fontFamily: AppTheme.displayFont,
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                      color: scheme.onSurface,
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
                        CheckboxListTile(
                          value: l.items.contains(widget.ref),
                          title: Text(
                            l.name,
                            style: const TextStyle(
                              fontFamily: AppTheme.bodyFont,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: Text(trn('list_items', l.items.length)),
                          onChanged: (_) {
                            HapticFeedback.selectionClick();
                            _repo.toggleInList(l.id, widget.ref);
                          },
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                  child: Row(
                    spacing: 10,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _name,
                          textCapitalization: TextCapitalization.sentences,
                          onSubmitted: (_) => _create(),
                          decoration: InputDecoration(hintText: tr('new_list')),
                        ),
                      ),
                      FilledButton(
                        onPressed: _name.text.trim().isEmpty ? null : _create,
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
    );
  }
}
