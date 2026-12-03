import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../services/movie_repository.dart';
import '../services/tmdb_service.dart';
import '../widgets/infinite_grid.dart';
import '../widgets/movie_cards.dart';
import '../widgets/people_row.dart';

/// Общая выдача поиска в «Обзоре»: фильмы, сериалы и люди одним списком.
///
/// Запрос один, `/search/multi`. Люди с первой страницы встают рядом над
/// сеткой, фильмы и сериалы идут вперемешку в порядке TMDB, у сериала под
/// постером подпись «Сериал». Ищешь «Нолан» — сверху сам Нолан, ниже его
/// фильмы по названию; ищешь «Дюна» — людей обычно нет, и ряд не рисуется.
///
/// Виджет живёт один запрос: [HomeShell] пересоздаёт его по ключу запроса,
/// поэтому номер страницы TMDB можно держать в состоянии.
class SearchResults extends StatefulWidget {
  final String query;
  const SearchResults({super.key, required this.query});

  @override
  State<SearchResults> createState() => _SearchResultsState();
}

class _SearchResultsState extends State<SearchResults> {
  List<TmdbPersonHit> _people = const [];

  /// Последняя полученная страница TMDB. Не совпадает с номером страницы
  /// сетки: страницу, где нашлись одни люди, пропускаем и берём следующую.
  /// Растёт только после удачного ответа, иначе «Повторить» после сбоя
  /// перескочило бы через несгруженную страницу.
  int _apiPage = 0;
  final _seen = <String>{};

  Future<List<Object>> _load(int page) async {
    if (page == 1) {
      _apiPage = 0;
      _seen.clear();
    }
    while (mounted) {
      final next = _apiPage + 1;
      final result = await TmdbService.searchMulti(widget.query, page: next);
      if (!mounted) break;
      _apiPage = next;
      if (next == 1) setState(() => _people = result.people);
      final fresh = [
        for (final t in result.titles)
          if (_seen.add(_key(t))) t,
      ];
      if (fresh.isNotEmpty || next >= result.totalPages) return fresh;
    }
    return const [];
  }

  static String _key(Object t) =>
      t is TmdbSeries ? 's${t.id}' : 'm${(t as TmdbMovie).id}';

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: MovieRepository.instance,
      builder: (context, _) => InfiniteGrid<Object>(
        reloadKey: widget.query,
        textExtra: DiscoverMovieCard.textHeight(context),
        loader: _load,
        header: _people.isEmpty ? null : _header(context),
        itemBuilder: (context, t, w) => t is TmdbSeries
            ? DiscoverSeriesCard(series: t, width: w, showKind: true)
            : DiscoverMovieCard(movie: t as TmdbMovie, width: w),
      ),
    );
  }

  Widget _header(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      PeopleRow(people: _people),
      PeopleRow.sectionTitle(context, tr('search_titles')),
    ],
  );
}
