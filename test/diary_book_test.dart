import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kadr/l10n/locale_controller.dart';
import 'package:kadr/models/diary_book.dart';
import 'package:kadr/models/library_entry.dart';
import 'package:kadr/services/movie_repository.dart';
import 'package:kadr/services/sync/sync_merge.dart';
import 'package:kadr/utils/diary_catalog.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Справочники дневника: свои люди, места и эмоции.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Map<String, dynamic> movieWith(DiaryEntry d, {DateTime? at}) => LibraryMovie(
    uuid: 'm1',
    title: 'Фильм',
    status: LibraryStatus.watched,
    viewings: [Viewing(id: 'v1', date: at ?? DateTime(2026, 5, 1), diary: d)],
  ).toJson();

  group('старое поле «с кем»', () {
    test('имена делятся по запятым и «и», предлог снимается', () {
      expect(splitWithWhom('Федя, Мама и Саня'), ['Федя', 'Мама', 'Саня']);
      expect(splitWithWhom('с Мариной'), ['Мариной']);
      expect(splitWithWhom('Федя; федя'), ['Федя']);
      expect(splitWithWhom('  '), isEmpty);
    });

    test('переезжает в справочник людей, повторная загрузка ничего не '
        'добавляет', () {
      final repo = MovieRepository.detached({
        'movies': [movieWith(DiaryEntry(withWhom: 'Федя, Мама'))],
      });
      final people = repo.diaryBook.livePeople.map((p) => p.name).toList();
      expect(people, ['Федя', 'Мама']);
      final d = repo.byUuid('m1')!.viewings.single.diary!;
      expect(d.personIds, [personIdFromName('Федя'), personIdFromName('Мама')]);

      final again = MovieRepository.detached(repo.toJson());
      expect(again.diaryBook.people.length, 2);
      expect(again.byUuid('m1')!.viewings.single.diary!.personIds.length, 2);
    });

    test('запись, где люди уже выбраны, не трогается', () {
      final repo = MovieRepository.detached({
        'movies': [
          movieWith(DiaryEntry(withWhom: 'Федя', personIds: ['n:лиза'])),
        ],
      });
      expect(repo.diaryBook.people, isEmpty);
      expect(repo.byUuid('m1')!.viewings.single.diary!.personIds, ['n:лиза']);
    });
  });

  group('слияние справочников', () {
    Map<String, dynamic> side(
      List<DiaryPerson> people, {
      List<DiaryPlace> places = const [],
      List<DiaryMood> moods = const [],
    }) => {
      'diary': DiaryBook(
        people: people,
        places: [...places],
        moods: [...moods],
      ).toJson(),
    };

    DiaryBook merged(Map<String, dynamic> a, Map<String, dynamic> b) =>
        DiaryBook.fromJson(
          (mergeSnapshots(a, b, SyncStats())['diary'] as Map)
              .cast<String, dynamic>(),
        );

    test('побеждает позднее правленая запись в обе стороны', () {
      final a = side([
        DiaryPerson(id: 'n:лиза', name: 'Лиза', editedAt: DateTime(2026, 1, 1)),
      ]);
      final b = side([
        DiaryPerson(
          id: 'n:лиза',
          name: 'Лиза К.',
          friendId: 'u9',
          editedAt: DateTime(2026, 2, 1),
        ),
      ]);
      for (final r in [merged(a, b), merged(b, a)]) {
        final p = r.people.single;
        expect(p.name, 'Лиза К.');
        expect(p.friendId, 'u9');
      }
    });

    test('удаление на одном устройстве не возвращается со второго', () {
      final a = side([
        DiaryPerson(
          id: 'n:папа',
          name: 'Папа',
          deleted: true,
          editedAt: DateTime(2026, 3, 1),
        ),
      ]);
      final b = side([DiaryPerson(id: 'n:папа', name: 'Папа')]);
      expect(merged(a, b).livePeople, isEmpty);
      expect(merged(b, a).livePeople, isEmpty);
    });

    test('места и эмоции двух сторон складываются', () {
      final a = side(
        const [],
        places: [DiaryPlace(id: 'p1', name: 'Дача', icon: 'cottage')],
        moods: [DiaryMood(emoji: '🫠', label: 'Растаял')],
      );
      final b = side(
        const [],
        places: [DiaryPlace(id: 'p2', name: 'У Феди', icon: 'person')],
      );
      final r = merged(a, b);
      expect(r.places.map((p) => p.name), unorderedEquals(['Дача', 'У Феди']));
      expect(r.moods.single.label, 'Растаял');
    });
  });

  group('каталог эмоций', () {
    test('у каждой эмоции и группы подписи на семи языках', () {
      const langs = ['ru', 'en', 'de', 'fr', 'es', 'it', 'pt'];
      for (final g in kMoodGroups) {
        for (final l in langs) {
          expect(g.names[l]?.trim(), isNotEmpty, reason: '${g.id}/$l');
        }
        for (final m in g.moods) {
          for (final l in langs) {
            expect(m.labels[l]?.trim(), isNotEmpty, reason: '${m.emoji}/$l');
          }
        }
      }
    });

    test('эмодзи не повторяются, старые эмодзи дневника есть', () {
      final all = [
        for (final g in kMoodGroups)
          for (final m in g.moods) m.emoji,
      ];
      expect(all.toSet().length, all.length);
      const old = [
        '😍',
        '😂',
        '🥹',
        '🤯',
        '😱',
        '😎',
        '🤔',
        '😴',
        '😐',
        '😢',
        '🔥',
        '💔',
      ];
      for (final e in old) {
        expect(moodDef(e), isNotNull, reason: e);
      }
      for (final e in kStarterMoods) {
        expect(moodDef(e), isNotNull, reason: e);
      }
    });

    test('подпись берётся на языке интерфейса', () async {
      await LocaleController.instance.setCode('en');
      expect(moodDef('🔥')!.label, 'Epic');
      await LocaleController.instance.setCode('ru');
      expect(moodDef('🔥')!.label, 'Эпично');
    });
  });

  test('подсчёт дневника: эмоции, люди с другом, места и последний раз', () {
    final repo = MovieRepository.detached({
      'movies': [
        movieWith(
          DiaryEntry(
            moods: ['🔥', '🥹'],
            personIds: ['n:мама'],
            friendIds: ['u1'],
            place: 'p1',
          ),
          at: DateTime(2026, 6, 1),
        ),
      ],
      'diary': DiaryBook(
        people: [
          DiaryPerson(id: 'n:мама', name: 'Мама'),
          DiaryPerson(id: 'n:федя', name: 'Федя', friendId: 'u1'),
        ],
      ).toJson(),
    });
    final u = repo.diaryUsage();
    expect(u.moods, {'🔥': 1, '🥹': 1});
    expect(u.people, {'n:мама': 1, 'n:федя': 1});
    expect(u.places, {'p1': 1});
    expect(u.lastWith['n:федя'], DateTime(2026, 6, 1));
  });

  test('человек для друга: связанный находится, новый заводится один раз', () {
    final repo = MovieRepository.detached({
      'diary': DiaryBook(
        people: [DiaryPerson(id: 'n:федя', name: 'Федя', friendId: 'u1')],
      ).toJson(),
    });
    expect(repo.personForFriend('u1', 'Fedya').id, 'n:федя');
    final p = repo.personForFriend('u2', 'Лиза К.');
    expect(p.id, personIdFromFriend('u2'));
    expect(repo.personForFriend('u2', 'Лиза К.'), same(p));
    expect(repo.diaryBook.people.length, 2);
  });

  test('у каждой эмоции каталога есть анимация Noto, файл читается', () {
    for (final g in kMoodGroups) {
      for (final m in g.moods) {
        final asset = moodAnimationAsset(m.emoji);
        expect(asset, isNotNull, reason: m.emoji);
        final f = File(asset!);
        expect(f.existsSync(), isTrue, reason: '${m.emoji}: нет $asset');
        final j = jsonDecode(f.readAsStringSync()) as Map;
        expect(j['layers'], isNotEmpty, reason: '${m.emoji}: пустая анимация');
      }
    }
  });

  test('эмодзи, заменённые на анимированные, сохраняют подпись', () async {
    await LocaleController.instance.setCode('ru');
    expect(moodDef('🕰️')!.label, 'Ностальгия');
    expect(moodDef('🧩')!.label, 'Запутанно');
    expect(moodAnimationAsset('🕰️'), moodAnimationAsset('🥲'));
    expect(moodAnimationAsset('🫠'), isNull, reason: 'своя эмоция — текстом');
  });
}
