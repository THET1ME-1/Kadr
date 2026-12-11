import 'package:flutter_test/flutter_test.dart';
import 'package:kadr/models/library_entry.dart';
import 'package:kadr/services/movie_repository.dart';
import 'package:kadr/services/sync/sync_merge.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Свои списки: фильмы и сериалы в своём порядке, описание, удаление и
/// синхронизация, которая не возвращает убранное.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('модель', () {
    test('старый список без id и позиций читается из movieUuids', () {
      final l = MovieList.fromJson({
        'name': 'Топ',
        'movieUuids': ['a', 'b'],
      });
      expect(l.id, 'l:Топ');
      expect(l.items, [movieRef('a'), movieRef('b')]);
      expect(l.movieUuids, ['a', 'b']);
    });

    test('сериалы лежат в позициях, старым версиям уходят только фильмы', () {
      final l = MovieList(
        id: 'l1',
        name: 'Марвел',
        items: [movieRef('a'), seriesRef('s1'), movieRef('b')],
      );
      final j = l.toJson();
      expect(j['items'], ['m:a', 's:s1', 'm:b']);
      expect(j['movieUuids'], ['a', 'b']);
      expect(MovieList.fromJson(j).seriesIds, ['s1']);
    });
  });

  group('слияние', () {
    Map<String, dynamic> side(List<MovieList> lists) => {
      'lists': [for (final l in lists) l.toJson()],
    };
    List<MovieList> merged(Map<String, dynamic> a, Map<String, dynamic> b) => [
      for (final j in mergeSnapshots(a, b, SyncStats())['lists'] as List)
        MovieList.fromJson((j as Map).cast<String, dynamic>()),
    ];

    test('правленые с двух сторон: побеждает позднее целиком', () {
      final a = side([
        MovieList(
          id: 'l1',
          name: 'Топ',
          items: ['m:a', 'm:b'],
          editedAt: DateTime(2026, 1, 1),
        ),
      ]);
      final b = side([
        MovieList(
          id: 'l1',
          name: 'Топ',
          description: 'лучшее',
          items: ['m:b'],
          editedAt: DateTime(2026, 2, 1),
        ),
      ]);
      for (final r in [merged(a, b), merged(b, a)]) {
        expect(r.single.items, ['m:b'], reason: 'убранное не возвращается');
        expect(r.single.description, 'лучшее');
      }
    });

    test('удалённый список не воскресает', () {
      final a = side([
        MovieList(
          id: 'l1',
          name: 'Топ',
          deleted: true,
          editedAt: DateTime(2026, 3, 1),
        ),
      ]);
      final b = side([
        MovieList(
          id: 'l1',
          name: 'Топ',
          items: ['m:a'],
          editedAt: DateTime(2026, 1, 1),
        ),
      ]);
      expect(merged(a, b).single.deleted, isTrue);
      expect(merged(b, a).single.deleted, isTrue);
    });

    test('список от старой версии без id сливается с тем же по имени', () {
      final a = side([
        MovieList(
          id: 'l1',
          name: 'Топ',
          items: ['m:a'],
          editedAt: DateTime(2026, 1, 1),
        ),
      ]);
      final legacy = {
        'lists': [
          {
            'name': 'Топ',
            'movieUuids': ['a', 'z'],
          },
        ],
      };
      final r = merged(a, legacy);
      expect(r.length, 1);
      expect(r.single.id, 'l1');
      expect(r.single.items, ['m:a', 'm:z']);
    });

    test('две старые версии: позиции складываются, как раньше', () {
      final r = merged(
        {
          'lists': [
            {
              'name': 'Топ',
              'movieUuids': ['a'],
            },
          ],
        },
        {
          'lists': [
            {
              'name': 'Топ',
              'movieUuids': ['x'],
            },
          ],
        },
      );
      expect(r.single.movieUuids.toSet(), {'a', 'x'});
    });
  });

  group('репозиторий', () {
    MovieRepository repo() => MovieRepository.detached({
      'movies': [
        LibraryMovie(uuid: 'a', title: 'A').toJson(),
        LibraryMovie(uuid: 'b', title: 'B').toJson(),
      ],
      'series': [LibrarySeries(tvShowId: 's1', title: 'S').toJson()],
    });

    test(
      'список с фильмом и сериалом, перестановка и убрать с возвратом',
      () async {
        final r = repo();
        final l = await r.createList('Марвел', description: 'по порядку');
        await r.toggleInList(l.id, movieRef('a'));
        await r.toggleInList(l.id, seriesRef('s1'));
        await r.toggleInList(l.id, movieRef('b'));
        expect(r.listById(l.id)!.items, ['m:a', 's:s1', 'm:b']);
        expect(r.listsForRef(seriesRef('s1')).map((x) => x.id), [l.id]);

        await r.moveInList(l.id, movieRef('b'), 0);
        expect(r.listById(l.id)!.items, ['m:b', 'm:a', 's:s1']);

        final at = await r.removeFromList(l.id, seriesRef('s1'));
        expect(r.listById(l.id)!.items, ['m:b', 'm:a']);
        await r.insertIntoList(l.id, seriesRef('s1'), at!);
        expect(r.listById(l.id)!.items, ['m:b', 'm:a', 's:s1']);
        expect(r.listById(l.id)!.editedAt, isNotNull);
      },
    );

    test('удаление списка прячет его, «Вернуть» возвращает', () async {
      final r = repo();
      final l = await r.createList('Топ');
      await r.deleteList(l.id);
      expect(r.lists, isEmpty);
      await r.restoreList(l.id);
      expect(r.lists.single.name, 'Топ');
    });

    test('переименование и описание', () async {
      final r = repo();
      final l = await r.createList('Топ');
      await r.updateList(l.id, name: 'Лучшее', description: 'за год');
      expect(r.listById(l.id)!.name, 'Лучшее');
      expect(r.listById(l.id)!.description, 'за год');
    });
  });
}
