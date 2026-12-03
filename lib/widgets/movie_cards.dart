import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../models/library_entry.dart';
import '../screens/movie_sheet.dart';
import '../screens/series_screen.dart';
import '../services/movie_repository.dart';
import '../services/tmdb_service.dart';
import '../theme/app_theme.dart';
import '../utils/score.dart';
import 'fit_text.dart';
import 'poster.dart';
import 'pressable.dart';

/// Кружок справа в строке фильма из TMDB: ваша оценка цветом шкалы, а если
/// фильм просмотрен без оценки — галочка. При повторных просмотрах в углу
/// приписка «×N».
class _WatchedBadge extends StatelessWidget {
  final LibraryMovie movie;
  const _WatchedBadge({required this.movie});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final score = movie.currentScore;
    final views = movie.viewCount;
    final circle = Container(
      width: 42,
      height: 42,
      alignment: Alignment.center,
      decoration: BoxDecoration(
          color: score != null ? scoreColor(score) : scheme.primary,
          shape: BoxShape.circle),
      child: score != null
          ? Text(score.toStringAsFixed(1),
              style: TextStyle(
                  fontFamily: AppTheme.displayFont,
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                  color: onScoreColor(score)))
          : Icon(Icons.check_rounded, size: 22, color: scheme.onPrimary),
    );
    if (views < 2) return circle;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        circle,
        Positioned(
          right: -2,
          bottom: -2,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(
                color: scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(20)),
            child: Text('×$views',
                style: TextStyle(
                    fontFamily: AppTheme.displayFont,
                    fontWeight: FontWeight.w800,
                    fontSize: 9.5,
                    color: scheme.onSurfaceVariant)),
          ),
        ),
      ],
    );
  }
}

/// Бейдж «Брошено» — мягко-красный кружок с надломленным сердцем.
Widget droppedBadge() => Container(
      padding: const EdgeInsets.all(5),
      decoration:
          const BoxDecoration(color: kDroppedColor, shape: BoxShape.circle),
      child: const Icon(Icons.heart_broken_rounded, size: 14, color: Colors.white),
    );

/// Бейдж «Начат» — кружок основного цвета со значком паузы.
Widget pausedBadge(ColorScheme scheme) => Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(color: scheme.primary, shape: BoxShape.circle),
      child: Icon(Icons.pause_rounded, size: 14, color: scheme.onPrimary),
    );

/// Бейджи статуса поверх постера в лентах: сердечко (если в избранном) — левее,
/// затем галочка+оценка (просмотрено) или закладка (в списке).
Widget statusBadges(ColorScheme scheme, LibraryMovie? lib) {
  if (lib == null) return const SizedBox.shrink();
  final badges = <Widget>[];
  if (lib.favorite) {
    badges.add(Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(color: scheme.primary, shape: BoxShape.circle),
      child: Icon(Icons.favorite_rounded, size: 14, color: scheme.onPrimary),
    ));
  }
  if (lib.isDropped) {
    badges.add(droppedBadge());
  } else if (!lib.hasFullViewing && lib.pausedViewing != null) {
    badges.add(pausedBadge(scheme));
  } else if (lib.isWatched) {
    final sc = lib.currentScore;
    badges.add(Container(
      padding: EdgeInsets.symmetric(horizontal: sc != null ? 8 : 5, vertical: 4),
      decoration: BoxDecoration(
          color: scheme.primary, borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.check_rounded, size: 14, color: scheme.onPrimary),
          if (sc != null) ...[
            const SizedBox(width: 3),
            Text(sc.toStringAsFixed(1),
                style: TextStyle(
                    fontFamily: AppTheme.displayFont,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                    color: scheme.onPrimary)),
          ],
        ],
      ),
    ));
  } else if (lib.status == LibraryStatus.watchlist) {
    badges.add(Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
          color: scheme.secondaryContainer, shape: BoxShape.circle),
      child: Icon(Icons.bookmark_rounded,
          size: 14, color: scheme.onSecondaryContainer),
    ));
  }
  if (badges.isEmpty) return const SizedBox.shrink();
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 0; i < badges.length; i++) ...[
        if (i > 0) const SizedBox(width: 4),
        badges[i],
      ],
    ],
  );
}

/// Карточка-постер фильма для лент (Обзор/В кино/жанр). Тап → карточка фильма.
class DiscoverMovieCard extends StatelessWidget {
  final TmdbMovie movie;
  final double width;
  const DiscoverMovieCard({super.key, required this.movie, required this.width});

  /// Высота подписи под постером у этой карточки и у [DiscoverSeriesCard]:
  /// отступ, название в две строки, строка с оценкой и годом. Растёт вместе
  /// с системным шрифтом: зашитые 48 dp на двухстрочном названии обрезали
  /// год, а на крупном шрифте и половину названия.
  static double textHeight(BuildContext context) {
    final s = MediaQuery.textScalerOf(context);
    final title = s.scale(13) * 1.1 * 2;
    final meta = s.scale(12) * 1.4;
    return (6 + title + 2 + (meta > 14 ? meta : 14) + 2).ceilToDouble();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final lib = MovieRepository.instance.findMovieForTmdb(movie);
    return SizedBox(
      width: width,
      child: Pressable(
        onTap: () => showMovieSheet(
            context, MovieRepository.instance.ensureFromTmdb(movie)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                Poster(
                    title: movie.title,
                    url: movie.posterUrl,
                    width: width,
                    radius: 16),
                Positioned(top: 6, right: 6, child: statusBadges(scheme, lib)),
              ],
            ),
            const SizedBox(height: 6),
            FitText(movie.title,
                maxLines: 2,
                style: TextStyle(
                    fontFamily: AppTheme.displayFont,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    height: 1.1,
                    color: scheme.onSurface)),
            const SizedBox(height: 2),
            Row(
              children: [
                if (movie.rating != null && movie.rating! > 0) ...[
                  Icon(Icons.star_rounded, size: 13, color: scheme.primary),
                  const SizedBox(width: 2),
                  Text(movie.rating!.toStringAsFixed(1),
                      style: TextStyle(
                          fontFamily: AppTheme.bodyFont,
                          fontSize: 12,
                          color: scheme.onSurfaceVariant)),
                  const SizedBox(width: 6),
                ],
                if (movie.year != null)
                  Text('${movie.year}',
                      style: TextStyle(
                          fontFamily: AppTheme.bodyFont,
                          fontSize: 12,
                          color: scheme.onSurfaceVariant)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Карточка-постер сериала для ленты «Сериалы». Тап → экран серий.
class DiscoverSeriesCard extends StatelessWidget {
  final TmdbSeries series;
  final double width;

  /// Подписать «Сериал» после года — для смешанной выдачи поиска.
  final bool showKind;
  const DiscoverSeriesCard(
      {super.key,
      required this.series,
      required this.width,
      this.showKind = false});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final lib = MovieRepository.instance.seriesByTmdb(series.id);
    final seen = lib?.episodes.length ?? 0;
    return SizedBox(
      width: width,
      child: Pressable(
        onTap: () {
          final s = MovieRepository.instance.ensureSeriesFromTmdb(series);
          Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => SeriesScreen(series: s)));
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                Poster(
                    title: series.title,
                    url: series.posterUrl,
                    width: width,
                    radius: 16),
                if (lib != null && (lib.favorite || lib.dropped))
                  Positioned(
                    top: 6,
                    left: 6,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (lib.favorite)
                          Container(
                            padding: const EdgeInsets.all(5),
                            decoration: BoxDecoration(
                                color: scheme.primary, shape: BoxShape.circle),
                            child: Icon(Icons.favorite_rounded,
                                size: 14, color: scheme.onPrimary),
                          ),
                        if (lib.favorite && lib.dropped)
                          const SizedBox(width: 4),
                        if (lib.dropped) droppedBadge(),
                      ],
                    ),
                  ),
                if (seen > 0)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 4),
                      decoration: BoxDecoration(
                          color: scheme.tertiary,
                          borderRadius: BorderRadius.circular(20)),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.live_tv_rounded,
                              size: 13, color: scheme.onTertiary),
                          const SizedBox(width: 3),
                          Text('$seen',
                              style: TextStyle(
                                  fontFamily: AppTheme.displayFont,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12,
                                  color: scheme.onTertiary)),
                        ],
                      ),
                    ),
                  ),
                // «Буду смотреть»: сериал в списке, но ещё не начат — как у фильмов.
                if (seen == 0 && (lib?.watchlist ?? false))
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                          color: scheme.secondaryContainer,
                          shape: BoxShape.circle),
                      child: Icon(Icons.bookmark_rounded,
                          size: 14, color: scheme.onSecondaryContainer),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            FitText(series.title,
                maxLines: 2,
                style: TextStyle(
                    fontFamily: AppTheme.displayFont,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    height: 1.1,
                    color: scheme.onSurface)),
            const SizedBox(height: 2),
            Row(
              children: [
                if (series.rating != null && series.rating! > 0) ...[
                  Icon(Icons.star_rounded, size: 13, color: scheme.primary),
                  const SizedBox(width: 2),
                  Text(series.rating!.toStringAsFixed(1),
                      style: TextStyle(
                          fontFamily: AppTheme.bodyFont,
                          fontSize: 12,
                          color: scheme.onSurfaceVariant)),
                  const SizedBox(width: 6),
                ],
                if (series.year != null)
                  Text('${series.year}',
                      style: TextStyle(
                          fontFamily: AppTheme.bodyFont,
                          fontSize: 12,
                          color: scheme.onSurfaceVariant)),
                // В общей выдаче поиска фильмы и сериалы стоят вперемешку:
                // сериал подписан словом, фильм — нет.
                if (showKind)
                  Flexible(
                    child: Text(
                        '${series.year != null ? ' · ' : ''}${tr('grid_series')}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontFamily: AppTheme.bodyFont,
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                            color: scheme.tertiary)),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Строка сериала для списков (сериалография персоны): постер + название +
/// счётчик просмотренных серий либо кнопка «Буду смотреть». Тап → экран серий.
class TmdbSeriesRow extends StatelessWidget {
  final TmdbSeries series;
  const TmdbSeriesRow({super.key, required this.series});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final repo = MovieRepository.instance;
    final lib = repo.seriesByTmdb(series.id);
    final seen = lib?.episodes.length ?? 0;
    final inWatchlist = lib?.watchlist ?? false;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
      child: Material(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            final s = repo.ensureSeriesFromTmdb(series);
            Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => SeriesScreen(series: s)));
          },
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                Poster(title: series.title, url: series.posterUrl, width: 52),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(series.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontFamily: AppTheme.displayFont,
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                              height: 1.1,
                              color: scheme.onSurface)),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          if (lib != null && lib.favorite)
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: Icon(Icons.favorite_rounded,
                                  size: 14, color: scheme.primary),
                            ),
                          if (series.rating != null && series.rating! > 0) ...[
                            Icon(Icons.star_rounded,
                                size: 13, color: scheme.primary),
                            const SizedBox(width: 2),
                            Text(series.rating!.toStringAsFixed(1),
                                style: TextStyle(
                                    fontFamily: AppTheme.bodyFont,
                                    fontSize: 12.5,
                                    color: scheme.onSurfaceVariant)),
                            const SizedBox(width: 8),
                          ],
                          if (series.year != null)
                            Text('${series.year}',
                                style: TextStyle(
                                    fontFamily: AppTheme.bodyFont,
                                    fontSize: 12.5,
                                    color: scheme.onSurfaceVariant)),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                // Начатый сериал показывает число просмотренных серий, остальные
                // тапом уходят в «Буду смотреть» — как строка фильма.
                if (seen > 0)
                  Container(
                    height: 42,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                        color: scheme.tertiary,
                        borderRadius: BorderRadius.circular(21)),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.live_tv_rounded,
                            size: 15, color: scheme.onTertiary),
                        const SizedBox(width: 4),
                        Text('$seen',
                            style: TextStyle(
                                fontFamily: AppTheme.displayFont,
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                                color: scheme.onTertiary)),
                      ],
                    ),
                  )
                else
                  IconButton(
                    onPressed: () {
                      final s = repo.ensureSeriesFromTmdb(series);
                      repo.toggleSeriesWatchlist(s.tvShowId);
                    },
                    style: IconButton.styleFrom(
                      backgroundColor: inWatchlist
                          ? scheme.secondaryContainer
                          : scheme.surfaceContainerHighest,
                      foregroundColor: inWatchlist
                          ? scheme.onSecondaryContainer
                          : scheme.onSurfaceVariant,
                    ),
                    icon: Icon(inWatchlist
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_add_outlined),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Строка фильма для списков (фильмография персоны): постер + название + быстрая
/// кнопка «Буду смотреть»/«Просмотрено». Тап по строке → карточка фильма.
class TmdbMovieRow extends StatelessWidget {
  final TmdbMovie movie;
  const TmdbMovieRow({super.key, required this.movie});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final repo = MovieRepository.instance;
    final lib = repo.findMovieForTmdb(movie);
    final watched = lib?.isWatched ?? false;
    final dropped = lib?.isDropped ?? false;
    final inWatchlist = lib?.status == LibraryStatus.watchlist;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
      child: Material(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => showMovieSheet(context, repo.ensureFromTmdb(movie)),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                Poster(title: movie.title, url: movie.posterUrl, width: 52),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(movie.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontFamily: AppTheme.displayFont,
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                              height: 1.1,
                              color: scheme.onSurface)),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          if (lib != null && lib.favorite)
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: Icon(Icons.favorite_rounded,
                                  size: 14, color: scheme.primary),
                            ),
                          if (movie.rating != null && movie.rating! > 0) ...[
                            Icon(Icons.star_rounded,
                                size: 13, color: scheme.primary),
                            const SizedBox(width: 2),
                            Text(movie.rating!.toStringAsFixed(1),
                                style: TextStyle(
                                    fontFamily: AppTheme.bodyFont,
                                    fontSize: 12.5,
                                    color: scheme.onSurfaceVariant)),
                            const SizedBox(width: 8),
                          ],
                          if (movie.year != null)
                            Text('${movie.year}',
                                style: TextStyle(
                                    fontFamily: AppTheme.bodyFont,
                                    fontSize: 12.5,
                                    color: scheme.onSurfaceVariant)),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                // Быстрое действие: просмотренный показывает вашу оценку
                // (галочка — только когда оценки нет), остальные тапом уходят
                // в «Буду смотреть».
                if (watched)
                  _WatchedBadge(movie: lib!)
                // Брошенный: надломленное сердце, чтобы не начать его снова.
                else if (dropped)
                  Container(
                    width: 42,
                    height: 42,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                        color: kDroppedColor, shape: BoxShape.circle),
                    child: const Icon(Icons.heart_broken_rounded,
                        size: 20, color: Colors.white),
                  )
                else
                  IconButton(
                    onPressed: () {
                      final m = repo.ensureFromTmdb(movie);
                      repo.toggleWatchlist(m.uuid);
                    },
                    style: IconButton.styleFrom(
                      backgroundColor: inWatchlist
                          ? scheme.secondaryContainer
                          : scheme.surfaceContainerHighest,
                      foregroundColor: inWatchlist
                          ? scheme.onSecondaryContainer
                          : scheme.onSurfaceVariant,
                    ),
                    icon: Icon(inWatchlist
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_add_outlined),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
