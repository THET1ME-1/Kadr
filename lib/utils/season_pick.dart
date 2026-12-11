/// С какого сезона открывать экран сериала.
library;

import '../models/library_entry.dart';
import '../services/tmdb_service.dart';
import 'series_finale.dart' show kRunGapDays;

/// Сезон, который человек смотрит сейчас.
///
/// Идёт пересмотр ([activeRewatch]) — сезон последней пересмотренной серии,
/// а если она последняя вышедшая в сезоне, то следующий: пропуски внутри
/// пересмотра камеру не держат. Иначе отправная точка — сезон последней
/// впервые отмеченной серии: самой свежей по дате, а если дат нет, самой
/// дальней по порядку. Пока в этом сезоне досмотрены все вышедшие серии,
/// берётся следующий: человек досмотрел сезон и ждёт продолжения, а не того же
/// сезона с зелёными галочками.
///
/// [seasons] — сезоны в порядке номеров, непустой список (в том виде, в каком
/// их показывает экран: без спецвыпусков и не начавших выходить).
/// [episodesOf] отдаёт серии сезона из TMDB. Пустой ответ значит «не знаем»,
/// и такой сезон досмотренным не считается. [rewatchClosedAt] — когда человек
/// нажал «Закончить пересмотр» ([LibrarySeries.rewatchClosedAt]).
Future<int> pickInitialSeason({
  required List<TmdbSeason> seasons,
  required List<Episode> watched,
  required Future<List<TmdbEpisode>> Function(int season) episodesOf,
  DateTime? now,
  DateTime? rewatchClosedAt,
}) async {
  final numbers = [for (final s in seasons) s.number];
  final at = now ?? DateTime.now();

  final rewatch = activeRewatch(watched,
      shown: numbers.toSet(), now: at, closedAt: rewatchClosedAt);
  if (rewatch != null) {
    final i = numbers.indexOf(rewatch.season);
    final aired = [
      for (final e in await episodesOf(rewatch.season))
        if (_airedBy(e, at)) e.number,
    ];
    final seasonEnd = aired.isNotEmpty &&
        aired.every((n) => n <= rewatch.number);
    return seasonEnd && i + 1 < numbers.length ? numbers[i + 1] : numbers[i];
  }

  final last = _lastWatched(watched, numbers.toSet());
  if (last == null) return numbers.first;

  var i = numbers.indexOf(last);
  while (i + 1 < numbers.length &&
      _finished(numbers[i], await episodesOf(numbers[i]), watched, at)) {
    i++;
  }
  return numbers[i];
}

/// Серия, на которой стоит идущий пересмотр, или null.
///
/// Пересмотр — любой просмотр серии после её первого, с датой. Он идёт, пока
/// самый свежий из них позже всех первых просмотров (новая серия впервые
/// возвращает камеру к краю) и не старше [kRunGapDays]: брошенный пересмотр
/// перестаёт держать камеру сам, как перерыв делит заходы в статистике.
/// Просмотры не позже [closedAt] («Закончить пересмотр») не в счёт.
/// [shown] — сезоны, которые показывает экран; null — все.
({int season, int number})? activeRewatch(
  List<Episode> watched, {
  Set<int>? shown,
  DateTime? now,
  DateTime? closedAt,
}) {
  final at = now ?? DateTime.now();
  DateTime? firstLatest;
  ({int season, int number, DateTime at})? best;
  for (final e in watched) {
    if (e.season == null ||
        e.number == null ||
        (shown != null && !shown.contains(e.season))) {
      continue;
    }
    final views = e.orderedViews;
    final first = views.first.date;
    if (first != null && (firstLatest == null || first.isAfter(firstLatest))) {
      firstLatest = first;
    }
    for (final v in views.skip(1)) {
      final d = v.date;
      if (d == null || (closedAt != null && !d.isAfter(closedAt))) continue;
      if (best == null ||
          d.isAfter(best.at) ||
          (d == best.at &&
              (e.season! > best.season ||
                  (e.season == best.season && e.number! > best.number)))) {
        best = (season: e.season!, number: e.number!, at: d);
      }
    }
  }
  if (best == null) return null;
  if (firstLatest != null && !best.at.isAfter(firstLatest)) return null;
  if (at.difference(best.at).inDays > kRunGapDays) return null;
  return (season: best.season, number: best.number);
}

/// Сезон последней отмеченной серии среди показываемых сезонов.
int? _lastWatched(List<Episode> watched, Set<int> shown) {
  Episode? best;
  for (final e in watched) {
    if (e.season == null || !shown.contains(e.season)) continue;
    if (best == null || _later(e, best)) best = e;
  }
  return best?.season;
}

/// Позже ли [a], чем [b]. Отметка с датой важнее отметки без даты; при равных
/// датах (сезон отмечен целиком одним днём) решает порядок серий.
bool _later(Episode a, Episode b) {
  final da = a.watchedAt, db = b.watchedAt;
  if (da != null && db == null) return true;
  if (da == null && db != null) return false;
  if (da != null && db != null && da != db) return da.isAfter(db);
  final sa = a.season ?? 0, sb = b.season ?? 0;
  if (sa != sb) return sa > sb;
  return (a.number ?? 0) > (b.number ?? 0);
}

/// Досмотрены ли все вышедшие серии сезона.
///
/// Дата выхода проверяется всегда, независимо от настройки «Не отмечать
/// невышедшие серии»: сезон, у которого остались только анонсы, для выбора
/// экрана уже досмотрен.
bool _finished(
  int season,
  List<TmdbEpisode> episodes,
  List<Episode> watched,
  DateTime now,
) {
  final aired = episodes.where((e) => _airedBy(e, now)).toList();
  if (aired.isEmpty) return false;
  final seen = {
    for (final e in watched)
      if (e.season == season && e.number != null) e.number!,
  };
  return aired.every((e) => seen.contains(e.number));
}

/// Неизвестная или непарсимая дата — серия считается вышедшей, как на экране.
bool _airedBy(TmdbEpisode e, DateTime now) {
  final d = DateTime.tryParse(e.airDate ?? '');
  return d == null || !d.isAfter(now);
}
