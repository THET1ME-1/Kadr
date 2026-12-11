import 'package:flutter_test/flutter_test.dart';
import 'package:kadr/models/diary_book.dart';
import 'package:kadr/models/library_entry.dart';
import 'package:kadr/utils/library_stats.dart';

/// Правила статистики: что считается просмотром, пересмотром, временем и
/// оценкой при пересмотрах, правках дат, смене и снятии оценки.
void main() {
  LibraryMovie movie(List<Viewing> views, {int? runtime = 100}) => LibraryMovie(
    uuid: 'm',
    title: 'Фильм',
    runtimeMin: runtime,
    status: LibraryStatus.watched,
    viewings: views,
  );

  LibraryStats only(LibraryMovie m, {int? year}) =>
      computeStats([m], const [], year: year);

  group('фильм', () {
    test(
      'пересмотр: один фильм, два просмотра, один пересмотр, время дважды',
      () {
        final s = only(
          movie([
            Viewing(id: 'a', date: DateTime(2025, 3, 1), score: 8),
            Viewing(id: 'b', date: DateTime(2026, 2, 1), score: 6),
          ]),
        );
        expect(s.movies, 1);
        expect(s.movieViews, 2);
        expect(s.rewatches, 1);
        expect(s.minutes, 200);
        expect(s.avgScore, 6, reason: 'оценка — последний оценённый просмотр');
        expect(s.byYear, {2025: 1, 2026: 1});
      },
    );

    test('снятая оценка последнего просмотра: в счёт идёт прошлая', () {
      final s = only(
        movie([
          Viewing(id: 'a', date: DateTime(2025, 3, 1), score: 8),
          Viewing(id: 'b', date: DateTime(2026, 2, 1)),
        ]),
      );
      expect(s.avgScore, 8);
      expect(s.ratedTitles, 1);
    });

    test('сняты все оценки: фильм выпадает из средней и распределения', () {
      final s = only(movie([Viewing(id: 'a', date: DateTime(2025, 3, 1))]));
      expect(s.avgScore, isNull);
      expect(s.ratedTitles, 0);
      expect(s.scoreDist.every((n) => n == 0), isTrue);
      expect(s.movies, 1, reason: 'просмотр остаётся просмотром');
    });

    test('правка даты переносит просмотр в другой год и день недели', () {
      final m = movie([Viewing(id: 'a', date: DateTime(2025, 3, 3))]);
      expect(only(m).byYear, {2025: 1});
      m.viewings.single.date = DateTime(2024, 12, 31);
      final s = only(m);
      expect(s.byYear, {2024: 1});
      expect(s.byMonth[11], 1);
      expect(s.byWeekday[DateTime(2024, 12, 31).weekday - 1], 1);
    });

    test('брошенная попытка: не фильм и не просмотр, но минуты у экрана', () {
      final s = only(
        movie([
          Viewing(
            id: 'a',
            date: DateTime(2026, 1, 1),
            drop: DropMark(atMin: 40),
          ),
        ]),
      );
      expect(s.movies, 0);
      expect(s.movieViews, 0);
      expect(s.minutes, 40);
    });

    test('брошенная попытка, потом досмотрел: пересмотром не считается', () {
      final s = only(
        movie([
          Viewing(
            id: 'a',
            date: DateTime(2026, 1, 1),
            drop: DropMark(atMin: 40),
          ),
          Viewing(id: 'b', date: DateTime(2026, 1, 5), score: 7),
        ]),
      );
      expect(s.movies, 1);
      expect(s.movieViews, 1);
      expect(s.rewatches, 0);
      expect(s.minutes, 140);
    });

    test('просмотр без даты: в счёт и время, но не в графики по датам', () {
      final s = only(movie([Viewing(id: 'u0')]));
      expect(s.movieViews, 1);
      expect(s.minutes, 100);
      expect(s.byYear, isEmpty);
      expect(s.firstMark, isNull);
    });

    test('старая отметка «просмотрено» без просмотров — один просмотр', () {
      final s = only(movie(const []));
      expect(s.movies, 1);
      expect(s.movieViews, 1);
      expect(s.minutes, 100);
    });

    test('мусорная длительность импорта не раздувает время', () {
      final s = only(
        movie([Viewing(id: 'a', date: DateTime(2026))], runtime: 999999),
      );
      expect(s.minutes, 0);
    });
  });

  group('сериал', () {
    LibrarySeries series(List<Episode> eps) =>
        LibrarySeries(tvShowId: 's', title: 'Сериал', episodes: eps);

    test(
      'пересмотр серии: серия одна, просмотров два, обе даты в активности',
      () {
        final s = computeStats(const [], [
          series([
            Episode(
              season: 1,
              number: 1,
              watchedAt: DateTime(2024, 5, 1),
              runtimeMin: 40,
              rewatchViews: [Viewing(date: DateTime(2026, 9, 1))],
            ),
          ]),
        ]);
        expect(s.episodes, 1);
        expect(s.episodeViews, 2);
        expect(s.rewatches, 1);
        expect(s.minutes, 80);
        expect(s.byYear, {2024: 1, 2026: 1});
      },
    );

    test('серия без длительности берёт среднюю по сериалу', () {
      final s = computeStats(const [], [
        series([
          Episode(
            season: 1,
            number: 1,
            watchedAt: DateTime(2026),
            runtimeMin: 40,
          ),
          Episode(
            season: 1,
            number: 2,
            watchedAt: DateTime(2026),
            runtimeMin: 50,
          ),
          Episode(season: 1, number: 3, watchedAt: DateTime(2026)),
        ]),
      ]);
      expect(s.minutes, 40 + 50 + 45);
    });

    test('оценка сериала идёт в среднюю наравне с фильмом', () {
      final s = computeStats(
        [
          movie([Viewing(id: 'a', date: DateTime(2026), score: 6)]),
        ],
        [
          series([
            Episode(season: 1, number: 1, watchedAt: DateTime(2026), score: 9),
          ]),
        ],
      );
      expect(s.ratedTitles, 2);
      expect(s.avgScore, 7.5);
      expect(s.scoreDist[5], 1);
      expect(s.scoreDist[8], 1);
    });
  });

  group('год', () {
    test(
      'оценка года — поставленная в этом году, а не при пересмотре позже',
      () {
        final m = movie([
          Viewing(id: 'a', date: DateTime(2025, 3, 1), score: 9),
          Viewing(id: 'b', date: DateTime(2026, 2, 1), score: 5),
        ]);
        final y25 = only(m, year: 2025), y26 = only(m, year: 2026);
        expect(y25.avgScore, 9);
        expect(y26.avgScore, 5);
        expect(y25.rewatches, 0);
        expect(y26.rewatches, 1, reason: 'второй просмотр фильма — пересмотр');
        expect(y25.minutes, 100);
      },
    );

    test('серии года: только просмотры этого года', () {
      final s = computeStats(const [], [
        LibrarySeries(
          tvShowId: 's',
          title: 'С',
          episodes: [
            Episode(
              season: 1,
              number: 1,
              watchedAt: DateTime(2024, 5, 1),
              runtimeMin: 40,
              rewatchViews: [Viewing(date: DateTime(2026, 9, 1))],
            ),
            Episode(season: 1, number: 2, watchedAt: DateTime(2024, 5, 2)),
          ],
        ),
      ], year: 2026);
      expect(s.episodes, 1);
      expect(s.episodeViews, 1);
      expect(s.minutes, 40);
    });
  });

  test('дневник: эмоции, места и люди, друг через своего человека', () {
    final book = DiaryBook(
      people: [DiaryPerson(id: 'n:федя', name: 'Федя', friendId: 'u1')],
    );
    final s = computeStats(
      [
        movie([
          Viewing(
            id: 'a',
            date: DateTime(2026),
            diary: DiaryEntry(moods: ['🔥'], place: 'home', friendIds: ['u1']),
          ),
          Viewing(
            id: 'b',
            date: DateTime(2026, 2),
            diary: DiaryEntry(
              moods: ['🔥', '😭'],
              place: 'home',
              personIds: ['n:федя'],
            ),
          ),
        ]),
      ],
      const [],
      book: book,
    );
    expect(s.moods, {'🔥': 2, '😭': 1});
    expect(s.places, {'home': 2});
    expect(s.people, {'n:федя': 2});
  });
}
