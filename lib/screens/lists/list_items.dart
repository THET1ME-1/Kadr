import 'package:flutter/material.dart';

import '../../models/library_entry.dart';
import '../../services/movie_repository.dart';
import '../../widgets/poster.dart';
import '../movie_sheet.dart';
import '../series_screen.dart';

/// Позиция списка, собранная из библиотеки: фильм или сериал.
class ListItem {
  final String ref;
  final LibraryMovie? movie;
  final LibrarySeries? series;
  const ListItem(this.ref, {this.movie, this.series});

  bool get isSeries => series != null;
  // У фильма пустой постер или оценка — это его пустота, а не повод
  // смотреть в сериал: выбор по тому, что за позиция.
  String get title =>
      movie != null ? movie!.displayTitle : series!.displayTitle;
  String? get poster =>
      movie != null ? movie!.displayPoster : series!.displayPoster;
  int? get year => movie != null ? movie!.year : series!.year;
  double? get score =>
      movie != null ? movie!.currentScore : series!.displayScore;

  /// Посмотрен: фильм досмотрен хоть раз, сериал досмотрен до конца.
  bool get seen => movie != null
      ? movie!.isWatched
      : series!.finished || series!.isCompleted;

  /// Длина непросмотренного фильма в минутах; у сериала не считаем.
  int get leftMinutes => movie != null && !seen ? movie!.runtimeMin ?? 0 : 0;

  /// Открывает карточку фильма или экран сериала.
  void open(BuildContext context) {
    if (movie != null) {
      showMovieSheet(context, movie!);
    } else {
      Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => SeriesScreen(series: series!)));
    }
  }
}

/// Позиции по ссылкам; то, чего уже нет в библиотеке, пропускается.
///
/// Словари строятся один раз на вызов: поиск `byUuid` перебирает всю
/// библиотеку, и на «Просмотренных фильмах» (тысяча с лишним позиций)
/// перебор на каждую позицию тормозил каждую перерисовку.
List<ListItem> resolveItems(Iterable<String> refs) {
  final repo = MovieRepository.instance;
  final movies = {for (final m in repo.movies) m.uuid: m};
  final series = {for (final s in repo.series) s.tvShowId: s};
  final out = <ListItem>[];
  for (final r in refs) {
    final id = r.substring(2);
    if (r.startsWith('m:') && movies[id] != null) {
      out.add(ListItem(r, movie: movies[id]));
    } else if (r.startsWith('s:') && series[id] != null) {
      out.add(ListItem(r, series: series[id]));
    }
  }
  return out;
}

/// Итоги списка: сколько посмотрено, средняя оценка, сколько часов осталось.
class ListStats {
  final int total;
  final int seen;
  final double? average;
  final int leftHours;
  const ListStats(this.total, this.seen, this.average, this.leftHours);

  factory ListStats.of(List<ListItem> items) {
    final scores = [
      for (final i in items)
        if (i.score != null) i.score!,
    ];
    final left = items.fold<int>(0, (n, i) => n + i.leftMinutes);
    return ListStats(
      items.length,
      items.where((i) => i.seen).length,
      scores.isEmpty
          ? null
          : (scores.reduce((a, b) => a + b) / scores.length * 10).round() / 10,
      (left / 60).round(),
    );
  }

  double get progress => total == 0 ? 0 : seen / total;
}

/// Ширина постера в обложке, dp. Самая крупная ячейка — половина большой
/// карточки карусели, около 140 dp: запаса хватает на чёткость.
const double kCoverPosterWidth = 160;

/// Обложка из постеров: сетка 2×2, каждый постер обрезан по ячейке.
class ListCover extends StatelessWidget {
  final List<ListItem> items;
  final double radius;

  /// В строку вместо 2×2 (шапка экрана списка).
  final bool row;
  final Widget? empty;
  const ListCover({
    super.key,
    required this.items,
    this.radius = 24,
    this.row = false,
    this.empty,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final shown = items.take(4).toList();
    // Постер всегда одного размера, в ячейку его вписывает FittedBox.
    // Раньше постер брал ширину ячейки, а карусель меняет её каждый кадр:
    // у картинки каждый кадр был новый размер декодирования, она пропадала
    // до заглушки с буквами и грузилась заново — обложки мигали и тормозили.
    Widget cell(int i) => i < shown.length
        ? ClipRect(
            child: FittedBox(
              fit: BoxFit.cover,
              clipBehavior: Clip.hardEdge,
              child: Poster(
                title: shown[i].title,
                url: shown[i].poster,
                width: kCoverPosterWidth,
                radius: 0,
              ),
            ),
          )
        : ColoredBox(color: scheme.surfaceContainerHighest);
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: shown.isEmpty && empty != null
          ? empty!
          : row
          ? Row(
              spacing: 2,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [for (var i = 0; i < 4; i++) Expanded(child: cell(i))],
            )
          : Column(
              spacing: 2,
              children: [
                for (final r in [0, 2])
                  Expanded(
                    child: Row(
                      spacing: 2,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: cell(r)),
                        Expanded(child: cell(r + 1)),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}
