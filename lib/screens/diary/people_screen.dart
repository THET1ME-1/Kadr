import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/strings.dart';
import '../../models/diary_book.dart';
import '../../models/social.dart';
import '../../services/movie_repository.dart';
import '../../services/social/social_controller.dart';
import '../../theme/app_theme.dart';
import '../../utils/diary_catalog.dart';
import '../../widgets/diary/diary_parts.dart';
import '../../widgets/fit_text.dart';

/// Открывает выбор людей. Возвращает новый выбор (id строки «С кем») или
/// null, если человек ушёл назад.
Future<Set<String>?> openPeopleScreen(
  BuildContext context,
  Set<String> selected,
) => Navigator.of(context).push<Set<String>>(
  MaterialPageRoute(builder: (_) => PeopleScreen(selected: selected)),
);

/// Заводит или правит человека. Возвращает сохранённого или null.
Future<DiaryPerson?> openPersonEdit(
  BuildContext context, {
  DiaryPerson? person,
  String? name,
}) => Navigator.of(context).push<DiaryPerson>(
  MaterialPageRoute(
    builder: (_) => PersonEditScreen(person: person, name: name),
  ),
);

/// Друг, которого стоит связать с человеком дневника: имя совпадает
/// целиком или первым словом, и человек не говорил «это другой».
({DiaryPerson person, SocialUser friend})? linkSuggestion() {
  final book = MovieRepository.instance.diaryBook;
  final linked = {
    for (final p in book.livePeople)
      if (p.friendId != null) p.friendId!,
  };
  String first(String s) => s.trim().toLowerCase().split(RegExp(r'\s+')).first;
  for (final f in SocialController.instance.friends.friends) {
    if (linked.contains(f.user.id)) continue;
    for (final p in book.livePeople) {
      if (p.friendId != null || p.notFriends.contains(f.user.id)) continue;
      if (p.name.trim().isEmpty) continue;
      if (first(p.name) == first(f.user.displayName)) {
        return (person: p, friend: f.user);
      }
    }
  }
  return null;
}

/// «С кем смотрел»: поиск, подсказка связать друга и список с галочками.
class PeopleScreen extends StatefulWidget {
  final Set<String> selected;
  const PeopleScreen({super.key, required this.selected});

  @override
  State<PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends State<PeopleScreen> {
  final _repo = MovieRepository.instance;
  late final Set<String> _sel = {...widget.selected};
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

  void _toggle(String id) {
    HapticFeedback.selectionClick();
    setState(() => _sel.contains(id) ? _sel.remove(id) : _sel.add(id));
  }

  Future<void> _add([String? name]) async {
    final p = await openPersonEdit(context, name: name);
    if (p == null || !mounted) return;
    setState(() {
      _sel.add(p.id);
      _search.clear();
    });
  }

  Future<void> _edit(DiaryPeopleItem item) async {
    final p = item.person;
    if (p == null) return;
    await openPersonEdit(context, person: p);
    if (mounted && _repo.diaryBook.person(p.id)?.deleted == true) {
      setState(() => _sel.remove(p.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: Listenable.merge([_repo, SocialController.instance]),
      builder: (context, _) {
        final usage = _repo.diaryUsage();
        final q = _search.text.trim().toLowerCase();
        final all = diaryPeople()
          ..sort((a, b) {
            final c = (usage.people[b.id] ?? 0) - (usage.people[a.id] ?? 0);
            return c != 0 ? c : a.name.compareTo(b.name);
          });
        final shown = q.isEmpty
            ? all
            : [
                for (final i in all)
                  if (i.name.toLowerCase().contains(q) ||
                      (i.friend?.displayName.toLowerCase().contains(q) ??
                          false))
                    i,
              ];
        final exact = all.any((i) => i.name.toLowerCase() == q);
        final hint = linkSuggestion();
        return Scaffold(
          appBar: AppBar(
            title: FitText(tr('people_title')),
            actions: [
              IconButton(
                tooltip: tr('person_new'),
                onPressed: _add,
                icon: const Icon(Icons.add_rounded),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              SearchBar(
                controller: _search,
                hintText: tr('people_search'),
                elevation: const WidgetStatePropertyAll(0),
                backgroundColor: WidgetStatePropertyAll(
                  scheme.surfaceContainerHigh,
                ),
                leading: const Padding(
                  padding: EdgeInsets.only(left: 4),
                  child: Icon(Icons.search_rounded),
                ),
              ),
              const SizedBox(height: 14),
              if (hint != null && q.isEmpty) ...[
                _LinkCard(person: hint.person, friend: hint.friend),
                const SizedBox(height: 14),
              ],
              if (q.isNotEmpty && !exact) ...[
                Material(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(20),
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    leading: Icon(
                      Icons.person_add_alt_1_rounded,
                      color: scheme.onPrimaryContainer,
                    ),
                    title: Text(
                      trf('people_add_named', {'q': _search.text.trim()}),
                      style: TextStyle(
                        fontFamily: AppTheme.bodyFont,
                        fontWeight: FontWeight.w700,
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                    onTap: () => _add(_search.text.trim()),
                  ),
                ),
                const SizedBox(height: 14),
              ],
              ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Column(
                  spacing: 2,
                  children: [
                    for (final i in shown)
                      _PersonRow(
                        item: i,
                        selected: _sel.contains(i.id),
                        meta: (usage.people[i.id] ?? 0) > 0
                            ? trn('people_together', usage.people[i.id]!)
                            : tr('people_never'),
                        onTap: () => _toggle(i.id),
                        onLongPress: () => _edit(i),
                      ),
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
        );
      },
    );
  }
}

class _PersonRow extends StatelessWidget {
  final DiaryPeopleItem item;
  final bool selected;
  final String meta;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  const _PersonRow({
    required this.item,
    required this.selected,
    required this.meta,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final friend = item.friend;
    return Material(
      color: scheme.surfaceContainer,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 68),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
            child: Row(
              spacing: 14,
              children: [
                PersonAvatar(item: item, size: 44),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 3,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            item.name,
                            style: TextStyle(
                              fontFamily: AppTheme.bodyFont,
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                              color: scheme.onSurface,
                            ),
                          ),
                          if (friend != null)
                            Container(
                              height: 22,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                              decoration: BoxDecoration(
                                color: scheme.primaryContainer,
                                borderRadius: BorderRadius.circular(11),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                spacing: 3,
                                children: [
                                  Icon(
                                    Icons.link_rounded,
                                    size: 13,
                                    color: scheme.onPrimaryContainer,
                                  ),
                                  Text(
                                    friend.displayName,
                                    style: TextStyle(
                                      fontFamily: AppTheme.bodyFont,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 11.5,
                                      color: scheme.onPrimaryContainer,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                      Text(
                        meta,
                        style: TextStyle(
                          fontFamily: AppTheme.bodyFont,
                          fontSize: 12.5,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Checkbox(value: selected, onChanged: (_) => onTap()),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// «Лиза теперь у тебя в друзьях. Это Лиза из дневника?»
class _LinkCard extends StatelessWidget {
  final DiaryPerson person;
  final SocialUser friend;
  const _LinkCard({required this.person, required this.friend});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final repo = MovieRepository.instance;
    final fg = scheme.onTertiaryContainer;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          Row(
            spacing: 12,
            children: [
              PersonAvatar(
                item: DiaryPeopleItem(
                  id: person.id,
                  name: person.name,
                  color: person.color,
                  friend: friend,
                ),
                size: 48,
              ),
              Expanded(
                child: Text(
                  trf('people_link_q', {
                    'friend': friend.displayName,
                    'name': person.name,
                  }),
                  style: TextStyle(
                    fontFamily: AppTheme.bodyFont,
                    fontWeight: FontWeight.w600,
                    fontSize: 14.5,
                    height: 1.35,
                    color: fg,
                  ),
                ),
              ),
            ],
          ),
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: () =>
                      repo.linkPersonToFriend(person.id, friend.id),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                    backgroundColor: fg,
                    foregroundColor: scheme.tertiaryContainer,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  child: FittedBox(child: Text(tr('people_link_yes'))),
                ),
              ),
              Expanded(
                child: FilledButton(
                  onPressed: () => repo.rejectFriendLink(person.id, friend.id),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                    backgroundColor: fg.withValues(alpha: 0.14),
                    foregroundColor: fg,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  child: FittedBox(child: Text(tr('people_link_no'))),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Новый человек или правка: имя, цвет и друг в Kadr.
class PersonEditScreen extends StatefulWidget {
  final DiaryPerson? person;
  final String? name;
  const PersonEditScreen({super.key, this.person, this.name});

  @override
  State<PersonEditScreen> createState() => _PersonEditScreenState();
}

class _PersonEditScreenState extends State<PersonEditScreen> {
  final _repo = MovieRepository.instance;
  late final _name = TextEditingController(
    text: widget.person?.name ?? widget.name ?? '',
  );
  late int _color =
      widget.person?.color ??
      _repo.diaryBook.people.length % kPersonColors.length;
  late String? _friend = widget.person?.friendId;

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

  /// Друзья, которых можно связать: свободные и уже связанный с этим.
  List<SocialUser> get _friends {
    final taken = {
      for (final p in _repo.diaryBook.livePeople)
        if (p.friendId != null && p.id != widget.person?.id) p.friendId!,
    };
    return [
      for (final f in SocialController.instance.friends.friends)
        if (!taken.contains(f.user.id)) f.user,
    ];
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    final id = widget.person?.id ?? personIdFromName(name);
    final old = _repo.diaryBook.person(id);
    // Новый человек с уже занятым именем — это тот же человек: связь с
    // другом не затираем, если здесь друга не выбрали.
    final keep = widget.person == null && old != null && !old.deleted;
    final p = DiaryPerson(
      id: id,
      name: name,
      color: _color,
      friendId: _friend ?? (keep ? old.friendId : null),
      notFriends: [...?old?.notFriends],
    );
    await _repo.savePerson(p);
    if (mounted) Navigator.of(context).pop(p);
  }

  Future<void> _delete() async {
    final p = widget.person!;
    await _repo.deletePerson(p.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(trf('person_deleted', {'name': p.name}))),
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final friends = _friends;
    final preview = DiaryPeopleItem(
      id: '',
      name: _name.text.trim(),
      color: _color,
      friend: friends.where((f) => f.id == _friend).firstOrNull,
    );
    TextStyle label() => TextStyle(
      fontFamily: AppTheme.bodyFont,
      fontWeight: FontWeight.w600,
      fontSize: 12.5,
      color: scheme.onSurfaceVariant,
    );
    return Scaffold(
      appBar: AppBar(
        leading: const CloseButton(),
        title: FitText(
          tr(widget.person == null ? 'person_new' : 'person_edit'),
        ),
        actions: [
          if (widget.person != null)
            IconButton(
              tooltip: tr('person_delete'),
              onPressed: _delete,
              icon: const Icon(Icons.delete_outline_rounded),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Center(child: PersonAvatar(item: preview, size: 104)),
          const SizedBox(height: 24),
          TextField(
            controller: _name,
            autofocus: widget.person == null && widget.name == null,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(labelText: tr('person_name')),
          ),
          const SizedBox(height: 22),
          Text(tr('person_color'), style: label()),
          const SizedBox(height: 10),
          Row(
            spacing: 10,
            children: [
              for (var i = 0; i < kPersonColors.length; i++)
                Expanded(
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: Semantics(
                      button: true,
                      selected: i == _color,
                      child: GestureDetector(
                        onTap: () => setState(() => _color = i),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          decoration: BoxDecoration(
                            color: kPersonColors[i].$1,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: i == _color
                                  ? scheme.primary
                                  : Colors.transparent,
                              width: 3,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (friends.isNotEmpty) ...[
            const SizedBox(height: 22),
            Text(tr('person_friend'), style: label()),
            const SizedBox(height: 10),
            DiaryRow(
              height: 96,
              spacing: 14,
              children: [
                _FriendOption(
                  label: tr('person_not_friend'),
                  selected: _friend == null,
                  onTap: () => setState(() => _friend = null),
                ),
                for (final f in friends)
                  _FriendOption(
                    label: f.displayName,
                    item: DiaryPeopleItem(
                      id: f.id,
                      name: f.displayName,
                      color: _color,
                      friend: f,
                    ),
                    selected: _friend == f.id,
                    onTap: () => setState(() => _friend = f.id),
                  ),
              ],
            ),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: FilledButton(
          onPressed: _name.text.trim().isEmpty ? null : _save,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
          child: Text(tr('save')),
        ),
      ),
    );
  }
}

class _FriendOption extends StatelessWidget {
  final String label;
  final DiaryPeopleItem? item;
  final bool selected;
  final VoidCallback onTap;
  const _FriendOption({
    required this.label,
    this.item,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        onTap: onTap,
        child: SizedBox(
          width: 76,
          child: Column(
            spacing: 6,
            children: [
              Container(
                width: 60,
                height: 60,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? scheme.primary : Colors.transparent,
                    width: 2.5,
                  ),
                ),
                child: item != null
                    ? PersonAvatar(item: item!, size: 50)
                    : CircleAvatar(
                        radius: 25,
                        backgroundColor: scheme.surfaceContainerHigh,
                        child: Icon(
                          Icons.remove_circle_outline_rounded,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
              ),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTheme.bodyFont,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  fontSize: 12,
                  color: scheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
