import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/strings.dart';
import '../../models/library_entry.dart';
import '../../screens/diary/emotion_screen.dart';
import '../../screens/diary/people_screen.dart';
import '../../screens/diary/places_screen.dart';
import '../../services/movie_repository.dart';
import '../../services/poster_store.dart';
import '../../theme/app_theme.dart';
import '../../utils/diary_catalog.dart';
import '../diary/diary_parts.dart';

export '../diary/diary_parts.dart' show diaryPlaceLabel, diaryPlaceIcon;

/// Дневник одной строкой: эмоции, место, с кем. Пусто, если записи нет.
String diarySummary(DiaryEntry? d) {
  if (d == null || d.isEmpty) return '';
  final names = diaryPeopleNames(d);
  final place = diaryPlaceLabel(d.place);
  return [
    if (d.moods.isNotEmpty) d.moods.join(' '),
    if (place.isNotEmpty) place,
    if (names.isNotEmpty) names.join(', '),
    if (d.moods.isEmpty && place.isEmpty && names.isEmpty) tr('diary_has_note'),
  ].join(' · ');
}

/// Поля дневника просмотра. Эмоции, люди и места — каждая одной строкой,
/// которая листается вбок: выбранное первым, дальше частое. Полный выбор —
/// на своих экранах. Ниже фото и заметка.
///
/// Правит свою копию [initial] и отдаёт её целиком через [onChanged] после
/// каждого изменения. Фото лежит локально, под именем `diary-<photoKey>`.
class DiaryForm extends StatefulWidget {
  final DiaryEntry? initial;
  final String photoKey;
  final ValueChanged<DiaryEntry> onChanged;

  const DiaryForm({
    super.key,
    required this.initial,
    required this.photoKey,
    required this.onChanged,
  });

  @override
  State<DiaryForm> createState() => _DiaryFormState();
}

class _DiaryFormState extends State<DiaryForm> {
  final _repo = MovieRepository.instance;
  late final List<String> _moods = [...?widget.initial?.moods];
  late final Set<String> _people = selectedPeopleOf(widget.initial);
  late String? _place = widget.initial?.place;
  late String? _photoFile = widget.initial?.photoFile;
  late final TextEditingController _note = TextEditingController(
    text: widget.initial?.note ?? '',
  );
  bool _busyPhoto = false;

  /// Порядок строк считается один раз на открытие: иначе выбранный чип
  /// убегал бы из-под пальца.
  late final _usage = _repo.diaryUsage();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _emit() {
    final items = {for (final i in diaryPeople()) i.id: i};
    final names = <String>[];
    final friendIds = <String>[];
    for (final id in _people) {
      final item = items[id];
      // Друг, которого ещё не завели человеком, становится им при выборе.
      final person =
          item?.person ??
          (item?.friend != null
              ? _repo.personForFriend(item!.friend!.id, item.name)
              : _repo.diaryBook.person(id));
      if (person == null) continue;
      names.add(person.name);
      if (person.friendId != null) friendIds.add(person.friendId!);
    }
    final note = _note.text.trim();
    widget.onChanged(
      DiaryEntry(
        moods: [..._moods],
        withWhom: names.isEmpty ? null : names.join(', '),
        friendIds: friendIds,
        personIds: _people.toList(),
        place: _place,
        photoFile: _photoFile,
        note: note.isEmpty ? null : note,
      ),
    );
  }

  void _change(VoidCallback fn) {
    setState(fn);
    _emit();
  }

  Future<void> _allMoods() async {
    final picked = await openEmotionScreen(context, _moods);
    if (picked == null || !mounted) return;
    _change(
      () => _moods
        ..clear()
        ..addAll(picked),
    );
  }

  Future<void> _allPeople() async {
    final picked = await openPeopleScreen(context, _people);
    if (picked == null || !mounted) return;
    _change(
      () => _people
        ..clear()
        ..addAll(picked),
    );
  }

  Future<void> _newPerson() async {
    final p = await openPersonEdit(context);
    if (p == null || !mounted) return;
    _change(() => _people.add(p.id));
  }

  Future<void> _newPlace() async {
    final p = await openPlaceEdit(context);
    if (p == null || !mounted) return;
    _change(() => _place = p.id);
  }

  Future<void> _pickPhoto() async {
    setState(() => _busyPhoto = true);
    try {
      final res = await FilePicker.platform.pickFiles(
        type: FileType.image,
        withData: true,
      );
      if (res == null || res.files.isEmpty) return;
      final f = res.files.single;
      final bytes =
          f.bytes ??
          (f.path != null ? await File(f.path!).readAsBytes() : null);
      if (bytes == null) return;
      final saved = await PosterStore.instance.save(
        'diary-${widget.photoKey}',
        bytes,
        old: _photoFile,
      );
      if (!mounted) return;
      setState(() => _photoFile = saved);
      _emit();
    } catch (_) {
      // Отмена выбора или сбой чтения файла: дневник остаётся как был.
    } finally {
      if (mounted) setState(() => _busyPhoto = false);
    }
  }

  Future<void> _removePhoto() async {
    await PosterStore.instance.delete(_photoFile);
    if (!mounted) return;
    setState(() => _photoFile = null);
    _emit();
  }

  /// Эмоции строки: выбранные, затем частые у человека, затем стартовые.
  List<String> get _moodRow {
    final often = _usage.moods.keys.toList()
      ..sort((a, b) => _usage.moods[b]!.compareTo(_usage.moods[a]!));
    final out = <String>[..._moods];
    for (final e in [...often, ...kStarterMoods]) {
      if (out.length >= 14) break;
      if (!out.contains(e) && moodLabel(e).isNotEmpty) out.add(e);
    }
    return out;
  }

  /// Места строки: выбранное, затем стандартные и свои по частоте.
  List<String> get _placeRow {
    final all = [
      for (final p in kBuiltinPlaces) p.code,
      for (final p in _repo.diaryBook.livePlaces) p.id,
    ]..sort((a, b) => (_usage.places[b] ?? 0).compareTo(_usage.places[a] ?? 0));
    return [
      if (_place != null) _place!,
      for (final c in all)
        if (c != _place) c,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final photo = PosterStore.instance.pathOf(_photoFile);
    final total =
        kMoodGroups.fold<int>(0, (n, g) => n + g.moods.length) +
        _repo.diaryBook.liveMoods.length;
    final people = diaryPeople()
      ..sort((a, b) {
        final sa = _people.contains(a.id) ? 1 : 0;
        final sb = _people.contains(b.id) ? 1 : 0;
        if (sa != sb) return sb - sa;
        return (_usage.people[b.id] ?? 0).compareTo(_usage.people[a.id] ?? 0);
      });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            DiarySectionHead(
              label: tr('diary_emotions'),
              action: trf('diary_all_n', {'n': total}),
              onAction: _allMoods,
            ),
            DiaryRow(
              height: 44,
              children: [
                for (final e in _moodRow)
                  DiaryChip(
                    emoji: e,
                    label: moodLabel(e),
                    selected: _moods.contains(e),
                    onTap: () => _change(
                      () =>
                          _moods.contains(e) ? _moods.remove(e) : _moods.add(e),
                    ),
                  ),
              ],
            ),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            DiarySectionHead(
              label: tr('diary_with'),
              action: tr('diary_all_people'),
              onAction: _allPeople,
            ),
            DiaryRow(
              height: 84,
              spacing: 12,
              children: [
                for (final p in people)
                  _PersonPick(
                    item: p,
                    selected: _people.contains(p.id),
                    onTap: () => _change(
                      () => _people.contains(p.id)
                          ? _people.remove(p.id)
                          : _people.add(p.id),
                    ),
                  ),
                _PersonPick(onTap: _newPerson),
              ],
            ),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            DiarySectionHead(
              label: tr('diary_where'),
              action: tr('diary_my_places'),
              onAction: () => Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const PlacesScreen())),
            ),
            DiaryRow(
              height: 44,
              children: [
                for (final c in _placeRow)
                  DiaryChip(
                    icon: diaryPlaceIcon(c),
                    label: diaryPlaceLabel(c),
                    selected: _place == c,
                    onTap: () => _change(() => _place = _place == c ? null : c),
                  ),
                DiaryChip(
                  icon: Icons.add_rounded,
                  label: tr('diary_add_place'),
                  add: true,
                  onTap: _newPlace,
                ),
              ],
            ),
          ],
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            Semantics(
              button: true,
              label: tr(photo == null ? 'diary_photo_add' : 'diary_photo'),
              child: Material(
                color: scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(18),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: _busyPhoto
                      ? null
                      : (photo == null ? _pickPhoto : _removePhoto),
                  child: SizedBox(
                    width: 72,
                    height: 72,
                    child: photo != null
                        ? Stack(
                            fit: StackFit.expand,
                            children: [
                              Image.file(File(photo), fit: BoxFit.cover),
                              Align(
                                alignment: Alignment.topRight,
                                child: Container(
                                  margin: const EdgeInsets.all(4),
                                  padding: const EdgeInsets.all(2),
                                  decoration: BoxDecoration(
                                    color: scheme.secondaryContainer,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    Icons.close_rounded,
                                    size: 14,
                                    color: scheme.onSecondaryContainer,
                                  ),
                                ),
                              ),
                            ],
                          )
                        : _busyPhoto
                        ? const Center(
                            child: SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          )
                        : Icon(
                            Icons.add_a_photo_rounded,
                            color: scheme.onSurfaceVariant,
                          ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: TextField(
                controller: _note,
                onChanged: (_) => _emit(),
                minLines: 2,
                maxLines: 5,
                style: const TextStyle(
                  fontFamily: AppTheme.bodyFont,
                  fontSize: 14,
                ),
                decoration: InputDecoration(
                  hintText: tr('diary_note_hint'),
                  isDense: true,
                  filled: true,
                  fillColor: scheme.surfaceContainerHighest,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Человек в строке «С кем»: аватар в кольце выбора и имя. Без [item] —
/// кнопка «Новый».
class _PersonPick extends StatelessWidget {
  final DiaryPeopleItem? item;
  final bool selected;
  final VoidCallback onTap;
  const _PersonPick({this.item, this.selected = false, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final it = item;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: SizedBox(
          width: 60,
          child: Column(
            spacing: 6,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 58,
                height: 58,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? scheme.primary : Colors.transparent,
                    width: 2.5,
                  ),
                ),
                child: it == null
                    ? Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: scheme.outline),
                        ),
                        child: Icon(Icons.add_rounded, color: scheme.primary),
                      )
                    : PersonAvatar(
                        item: it,
                        size: 46,
                        linked: it.friend != null,
                      ),
              ),
              Text(
                it?.name ?? tr('diary_new_person'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTheme.bodyFont,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  fontSize: 12,
                  color: it == null
                      ? scheme.primary
                      : selected
                      ? scheme.onSurface
                      : scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
