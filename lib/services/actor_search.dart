import 'package:flutter/foundation.dart';

import 'tmdb_service.dart';

/// Кого нашёл поиск по библиотеке и где эти люди снимались.
class ActorSearchResult {
  final List<TmdbPersonHit> people;

  /// `tmdbId` фильмов и сериалов всех найденных людей вместе.
  final Set<int> movieIds;
  final Set<int> seriesIds;

  const ActorSearchResult({
    this.people = const [],
    this.movieIds = const {},
    this.seriesIds = const {},
  });

  static const empty = ActorSearchResult();

  bool matchesMovie(int? tmdbId) => tmdbId != null && movieIds.contains(tmdbId);

  bool matchesSeries(int? tmdbId) =>
      tmdbId != null && seriesIds.contains(tmdbId);
}

/// Поиск актёров для лент «Буду смотреть» и «Просмотрено».
///
/// Человека от названия отличает сам TMDB: запрос идёт в `/search/multi`, и
/// если люди в выдаче стоят выше первого фильма или сериала, ищут человека.
/// Сравнивать имя с запросом нельзя: TMDB часто отдаёт имя латиницей, а
/// пишут его по-русски. Запрос «Дюна» людей сверху не даёт, и лента остаётся
/// поиском по названию.
///
/// Обе ленты живут одновременно и спрашивают одно и то же, поэтому ответ по
/// запросу и фильмография по человеку кэшируются, а одинаковые запросы в
/// полёте склеиваются.
class ActorSearch {
  ActorSearch._();

  /// Больше трёх человек — уже шум однофамильцев.
  static const maxPeople = 3;

  static final _byQuery = <String, Future<ActorSearchResult>>{};
  static final _credits = <int, Future<(Set<int>, Set<int>)>>{};

  static Future<ActorSearchResult> lookup(String query) {
    final q = query.trim().toLowerCase();
    if (q.length < 3) return Future.value(ActorSearchResult.empty);
    return _byQuery[q] ??= _lookup(q).then((r) {
      if (r != null) return r;
      // Сбой сети не кэшируем: следующий набор спросит снова.
      _byQuery.remove(q);
      return ActorSearchResult.empty;
    });
  }

  /// null — сбой сети.
  static Future<ActorSearchResult?> _lookup(String q) async {
    try {
      final page = await TmdbService.searchMulti(q);
      final people = page.people
          .take(page.leadingPeople.clamp(0, maxPeople))
          .toList();
      if (people.isEmpty) return ActorSearchResult.empty;
      final credits = await Future.wait(people.map((p) => _creditsOf(p.id)));
      return ActorSearchResult(
        people: people,
        movieIds: {for (final c in credits) ...c.$1},
        seriesIds: {for (final c in credits) ...c.$2},
      );
    } catch (e) {
      debugPrint('actor search "$q": $e');
      return null;
    }
  }

  static Future<(Set<int>, Set<int>)> _creditsOf(int personId) {
    return _credits[personId] ??= () async {
      final r = await Future.wait([
        TmdbService.personMovieCredits(personId),
        TmdbService.personTvCredits(personId),
      ]);
      final movies = {for (final m in r[0] as List<TmdbMovie>) m.id};
      final series = {for (final s in r[1] as List<TmdbSeries>) s.id};
      // Пустая фильмография чаще значит сбой сети: не запоминаем.
      if (movies.isEmpty && series.isEmpty) _credits.remove(personId);
      return (movies, series);
    }();
  }
}
