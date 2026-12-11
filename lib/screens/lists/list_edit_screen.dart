import 'package:flutter/material.dart';

import '../../l10n/strings.dart';
import '../../models/library_entry.dart';
import '../../services/movie_repository.dart';
import '../../theme/app_theme.dart';
import '../../widgets/fit_text.dart';
import '../../widgets/poster.dart';
import 'list_items.dart';

/// Новый список или правка: название и описание. Возвращает список.
/// С [shared] — имя совместного списка: он живёт на сервере, здесь ничего
/// не сохраняется, экран только возвращает имя в [MovieList.name].
Future<MovieList?> openListEdit(
  BuildContext context, {
  MovieList? list,
  bool shared = false,
}) => Navigator.of(context).push<MovieList>(
  MaterialPageRoute(
    builder: (_) => ListEditScreen(list: list, shared: shared),
  ),
);

class ListEditScreen extends StatefulWidget {
  final MovieList? list;
  final bool shared;
  const ListEditScreen({super.key, this.list, this.shared = false});

  @override
  State<ListEditScreen> createState() => _ListEditScreenState();
}

class _ListEditScreenState extends State<ListEditScreen> {
  late final _name = TextEditingController(text: widget.list?.name ?? '');
  late final _desc = TextEditingController(
    text: widget.list?.description ?? '',
  );

  @override
  void initState() {
    super.initState();
    _name.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final repo = MovieRepository.instance;
    final name = _name.text.trim();
    if (name.isEmpty) return;
    if (widget.shared) {
      Navigator.of(context).pop(MovieList(name: name));
      return;
    }
    MovieList l;
    if (widget.list == null) {
      l = await repo.createList(name, description: _desc.text);
    } else {
      await repo.updateList(
        widget.list!.id,
        name: name,
        description: _desc.text,
      );
      l = repo.listById(widget.list!.id)!;
    }
    if (mounted) Navigator.of(context).pop(l);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: const CloseButton(),
        title: FitText(
          tr(
            widget.shared
                ? 'sl_create'
                : widget.list == null
                ? 'create_list'
                : 'list_edit',
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          if (widget.shared) ...[
            Text(
              tr('sl_create_hint'),
              style: TextStyle(
                fontFamily: AppTheme.bodyFont,
                fontSize: 13.5,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
          ],
          TextField(
            controller: _name,
            autofocus: widget.list == null,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: tr('list_name')),
          ),
          // Описание совместного списка сервер не хранит.
          if (!widget.shared) ...[
            const SizedBox(height: 14),
            TextField(
              controller: _desc,
              minLines: 2,
              maxLines: 5,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: tr('list_desc')),
            ),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: FilledButton(
          onPressed: _name.text.trim().isEmpty ? null : _save,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
          child: Text(tr(widget.list == null ? 'create' : 'save')),
        ),
      ),
    );
  }
}

/// «Добавить в список»: поиск по фильмам и сериалам библиотеки, тап кладёт
/// позицию в список или убирает её.
class ListAddScreen extends StatefulWidget {
  final String listId;
  const ListAddScreen({super.key, required this.listId});

  @override
  State<ListAddScreen> createState() => _ListAddScreenState();
}

class _ListAddScreenState extends State<ListAddScreen> {
  final _repo = MovieRepository.instance;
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

  /// Кандидаты: сначала фильмы и сериалы, которые человек смотрел или
  /// хочет посмотреть, по совпадению в названии.
  List<ListItem> _found() {
    final q = _search.text.trim().toLowerCase();
    bool hit(String a, String b) =>
        q.isEmpty || a.toLowerCase().contains(q) || b.toLowerCase().contains(q);
    return [
      for (final m in _repo.movies)
        if (m.status != LibraryStatus.library && hit(m.displayTitle, m.title))
          ListItem(movieRef(m.uuid), movie: m),
      for (final s in _repo.series)
        if ((s.episodes.isNotEmpty || s.watchlist || s.favorite) &&
            hit(s.displayTitle, s.title))
          ListItem(seriesRef(s.tvShowId), series: s),
    ]..sort((a, b) => a.title.compareTo(b.title));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: _repo,
      builder: (context, _) {
        final list = _repo.listById(widget.listId);
        final found = _found();
        return Scaffold(
          appBar: AppBar(title: FitText(tr('list_add_title'))),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: SearchBar(
                  controller: _search,
                  autoFocus: true,
                  hintText: tr('list_add_search'),
                  elevation: const WidgetStatePropertyAll(0),
                  backgroundColor: WidgetStatePropertyAll(
                    scheme.surfaceContainerHigh,
                  ),
                  leading: const Padding(
                    padding: EdgeInsets.only(left: 4),
                    child: Icon(Icons.search_rounded),
                  ),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 24),
                  itemCount: found.length,
                  itemBuilder: (context, i) {
                    final it = found[i];
                    final inside = list?.items.contains(it.ref) ?? false;
                    return ListTile(
                      leading: Poster(
                        title: it.title,
                        url: it.poster,
                        width: 40,
                        radius: 8,
                      ),
                      title: Text(
                        it.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: AppTheme.bodyFont,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        [
                          if (it.year != null) '${it.year}',
                          if (it.isSeries) tr('list_tv'),
                        ].join(' · '),
                      ),
                      trailing: Icon(
                        inside
                            ? Icons.check_circle_rounded
                            : Icons.add_circle_outline_rounded,
                        color: inside
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                      ),
                      onTap: () => _repo.toggleInList(widget.listId, it.ref),
                    );
                  },
                ),
              ),
            ],
          ),
          bottomNavigationBar: SafeArea(
            minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
              ),
              child: Text(tr('done')),
            ),
          ),
        );
      },
    );
  }
}
