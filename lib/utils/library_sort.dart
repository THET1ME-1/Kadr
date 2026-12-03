/// Сортировка библиотеки. Вынесена из экрана, чтобы фильмы и сериалы шли одним
/// списком: раньше сериалы приклеивались в конец и терялись за сотнями фильмов.
library;

enum LibSort {
  dateNew,
  dateOld,
  ratingHigh,
  scoreHigh,
  runtimeLong,
  runtimeShort,
  titleAz,
  yearNew,
}

/// Поля, по которым сортируется запись — общие для фильма и сериала.
class SortKeys {
  final String title;
  final int? year;

  /// Рейтинг источника (TMDB/ПоискКино) — чужая оценка.
  final double? rating;

  /// Моя оценка. Отдельно от [rating]: в «Буду смотреть» её обычно нет, а в
  /// «Просмотрено» сортировать хочется именно по ней.
  final double? score;
  final int? runtimeMin;
  final DateTime? addedAt;
  const SortKeys({
    required this.title,
    this.year,
    this.rating,
    this.score,
    this.runtimeMin,
    this.addedAt,
  });
}

/// Порядок записей для выбранного режима. Записи без нужного поля (сериал без
/// даты добавления, фильм без года) уходят вниз — сверху всегда осмысленные.
List<T> sortLibrary<T>(
  List<T> items,
  SortKeys Function(T) keysOf,
  LibSort mode,
) {
  final list = [...items];

  // Сравнение по полю: без значения — вниз; у обоих нет — порядок как был.
  // Раньше две записи без поля роняли ленту на `x!`.
  int by<C extends Comparable<Object>>(C? x, C? y, {bool desc = false}) {
    if (x == null && y == null) return 0;
    if (x == null) return 1;
    if (y == null) return -1;
    return desc ? y.compareTo(x) : x.compareTo(y);
  }

  switch (mode) {
    case LibSort.dateNew:
      list.sort((a, b) => by(keysOf(a).addedAt, keysOf(b).addedAt, desc: true));
    case LibSort.dateOld:
      list.sort((a, b) => by(keysOf(a).addedAt, keysOf(b).addedAt));
    case LibSort.ratingHigh:
      list.sort((a, b) => by(keysOf(a).rating, keysOf(b).rating, desc: true));
    case LibSort.scoreHigh:
      list.sort((a, b) => by(keysOf(a).score, keysOf(b).score, desc: true));
    case LibSort.runtimeLong:
      list.sort(
        (a, b) => by(keysOf(a).runtimeMin, keysOf(b).runtimeMin, desc: true),
      );
    case LibSort.runtimeShort:
      list.sort((a, b) => by(keysOf(a).runtimeMin, keysOf(b).runtimeMin));
    case LibSort.titleAz:
      list.sort(
        (a, b) => keysOf(
          a,
        ).title.toLowerCase().compareTo(keysOf(b).title.toLowerCase()),
      );
    case LibSort.yearNew:
      list.sort((a, b) => by(keysOf(a).year, keysOf(b).year, desc: true));
  }
  return list;
}
