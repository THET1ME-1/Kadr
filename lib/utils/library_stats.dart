/// Статистика библиотеки по единым правилам. Её берут экран «Статистика»,
/// итоги года и статистика друга, чтобы одно и то же число не считалось
/// тремя способами.
///
/// Правила:
/// - просмотр — досмотренный просмотр фильма или любой просмотр серии,
///   пересмотры тоже. Брошенная и недосмотренная попытка фильма не
///   просмотр, но её минуты идут во время;
/// - пересмотр — любой просмотр после первого у того же фильма или серии;
/// - время — длительность × просмотры; у серии без длительности — средняя
///   по известным сериям того же сериала; мусорная длительность импорта
///   (больше 10 часов) не в счёт;
/// - даты (годы, месяцы, дни недели, карта, первая отметка) — все
///   просмотры с датой; без даты просмотр идёт в счёт и во время, но не в
///   графики;
/// - оценка названия — последний оценённый просмотр. Сняли оценку с
///   последнего — в счёт идёт прошлая; сняли все — названия нет в средней.
///   Сериал — его итоговая оценка. Фильмы и сериалы считаются наравне;
/// - за год [year] — только просмотры этого года и оценки, поставленные в
///   нём: пересмотр 2026 года не меняет оценку 2025-го.
library;

import '../models/diary_book.dart';
import '../models/library_entry.dart';

class LibraryStats {
  /// Фильмов с досмотренным просмотром.
  int movies = 0;

  /// Досмотренных просмотров фильмов.
  int movieViews = 0;

  /// Разных просмотренных серий.
  int episodes = 0;

  /// Просмотров серий, пересмотры тоже.
  int episodeViews = 0;

  /// Просмотров сверх первого у фильма или серии.
  int rewatches = 0;

  /// Минут у экрана.
  int minutes = 0;

  /// Названий с оценкой и их распределение по 1..10.
  int ratedTitles = 0;
  double _scoreSum = 0;
  final List<int> scoreDist = List.filled(10, 0);

  /// Разница своей оценки и Кинопоиска, только за всё время.
  int kpCount = 0;
  double _kpSum = 0;

  final Map<int, int> byYear = {};
  final List<int> byMonth = List.filled(12, 0);
  final List<int> byWeekday = List.filled(7, 0);

  /// «y-m-d» → просмотров в этот день.
  final Map<String, int> byDay = {};
  DateTime? firstMark;

  /// Дневник: эмодзи, место, человек (id справочника) → сколько раз.
  final Map<String, int> moods = {};
  final Map<String, int> places = {};
  final Map<String, int> people = {};

  int get views => movieViews + episodeViews;
  int get hours => minutes ~/ 60;
  double? get avgScore => ratedTitles == 0 ? null : _scoreSum / ratedTitles;
  double? get kpDelta => kpCount == 0 ? null : _kpSum / kpCount;

  void _rate(double score, double? kp) {
    ratedTitles++;
    _scoreSum += score;
    scoreDist[score.round().clamp(1, 10) - 1]++;
    if (kp != null && kp > 0) {
      kpCount++;
      _kpSum += score - kp;
    }
  }

  void _mark(DateTime d) {
    byYear[d.year] = (byYear[d.year] ?? 0) + 1;
    byMonth[d.month - 1]++;
    byWeekday[d.weekday - 1]++;
    final key = '${d.year}-${d.month}-${d.day}';
    byDay[key] = (byDay[key] ?? 0) + 1;
    if (firstMark == null || d.isBefore(firstMark!)) firstMark = d;
  }
}

/// Длительность без мусора импорта TV Time (там бывали миллионы «минут»).
int? saneRuntime(int? rt) => rt != null && rt > 0 && rt <= 600 ? rt : null;

/// Средняя длительность известных серий сериала — для серий без своей.
int? seriesRuntimeFallback(LibrarySeries s) {
  var sum = 0, n = 0;
  for (final e in s.episodes) {
    final rt = saneRuntime(e.runtimeMin);
    if (rt == null) continue;
    sum += rt;
    n++;
  }
  return n == 0 ? null : (sum / n).round();
}

/// Оценка фильма за год [year]: последний оценённый досмотренный просмотр
/// этого года.
double? movieScoreInYear(LibraryMovie m, int year) {
  double? out;
  for (final v in m.orderedViewings) {
    if (v.isFull && v.date?.year == year && v.score != null) out = v.score;
  }
  return out;
}

/// Считает статистику [movies] и [series]; с [year] — только этот год.
/// [book] связывает друзей из записей дневника с людьми справочника.
LibraryStats computeStats(
  Iterable<LibraryMovie> movies,
  Iterable<LibrarySeries> series, {
  int? year,
  DiaryBook? book,
}) {
  final st = LibraryStats();
  bool inRange(DateTime? d) => year == null || d?.year == year;
  final byFriend = {
    for (final p in book?.livePeople ?? const <DiaryPerson>[])
      if (p.friendId != null) p.friendId!: p.id,
  };

  void diary(DiaryEntry? d, DateTime? at) {
    if (d == null || !inRange(at)) return;
    for (final m in d.moods) {
      st.moods[m] = (st.moods[m] ?? 0) + 1;
    }
    if (d.place != null) st.places[d.place!] = (st.places[d.place!] ?? 0) + 1;
    final who = {
      ...d.personIds,
      for (final f in d.friendIds) byFriend[f] ?? personIdFromFriend(f),
    };
    for (final id in who) {
      st.people[id] = (st.people[id] ?? 0) + 1;
    }
  }

  for (final m in movies) {
    final rt = saneRuntime(m.runtimeMin);
    final ordered = m.orderedViewings;
    // Старая отметка «просмотрено» без единой записи — один просмотр без
    // даты: в счёт только за всё время.
    if (ordered.isEmpty) {
      if (year == null && m.status == LibraryStatus.watched) {
        st.movies++;
        st.movieViews++;
        st.minutes += rt ?? 0;
        final sc = m.currentScore;
        if (sc != null) st._rate(sc, m.kpRating);
      }
      continue;
    }
    var full = 0, fullInRange = 0;
    for (final v in ordered) {
      diary(v.diary, v.date);
      if (!v.isFull) {
        // Брошенная или отложенная попытка: только минуты у экрана.
        final at = v.drop?.atMin ?? v.pause?.atMin;
        if (at != null && inRange(v.date)) {
          st.minutes += at.clamp(0, rt ?? 600);
        }
        continue;
      }
      full++;
      if (!inRange(v.date)) continue;
      fullInRange++;
      st.movieViews++;
      st.minutes += rt ?? 0;
      if (full > 1) st.rewatches++;
      if (v.date != null) st._mark(v.date!);
    }
    if (fullInRange > 0) {
      st.movies++;
      final sc = year == null ? m.currentScore : movieScoreInYear(m, year);
      if (sc != null) st._rate(sc, year == null ? m.kpRating : null);
    }
  }

  for (final s in series) {
    if (s.episodes.isEmpty) continue;
    final fallback = seriesRuntimeFallback(s);
    var seenInRange = false;
    final yearScores = <double>[];
    for (final e in s.episodes) {
      final rt = saneRuntime(e.runtimeMin) ?? fallback ?? 0;
      var counted = false;
      double? lastScore;
      final views = e.orderedViews;
      for (var i = 0; i < views.length; i++) {
        final v = views[i];
        diary(v.diary, v.date);
        if (!inRange(v.date)) continue;
        counted = true;
        st.episodeViews++;
        st.minutes += rt;
        if (i > 0) st.rewatches++;
        if (v.date != null) st._mark(v.date!);
        if (v.score != null) lastScore = v.score;
      }
      if (counted) {
        st.episodes++;
        seenInRange = true;
        if (lastScore != null) yearScores.add(lastScore);
      }
    }
    if (!seenInRange) continue;
    if (year == null) {
      final sc = s.displayScore;
      if (sc != null) st._rate(sc, s.kpRating);
    } else if (yearScores.isNotEmpty) {
      st._rate(yearScores.reduce((a, b) => a + b) / yearScores.length, null);
    }
  }
  return st;
}
