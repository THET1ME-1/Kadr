import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kadr/l10n/locale_controller.dart';
import 'package:kadr/models/library_entry.dart';
import 'package:kadr/screens/library_tab.dart';
import 'package:kadr/services/movie_repository.dart';
import 'package:kadr/theme/app_theme.dart';
import 'package:kadr/widgets/people_row.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Поиск в «Буду смотреть» и «Просмотрено» находит записи и по актёру: имя
/// человека TMDB может отдать латиницей, поэтому человека от названия
/// отличает порядок выдачи `/search/multi`, а записи — фильмография.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  MovieRepository repo() {
    LibraryMovie movie(String uuid, String title, int tmdbId) => LibraryMovie(
      uuid: uuid,
      title: title,
      tmdbId: tmdbId,
      status: LibraryStatus.watchlist,
      enrichTried: true,
    );
    return MovieRepository.detached(
      jsonDecode(
            jsonEncode({
              'movies': [
                movie('a', 'Начало', 27205).toJson(),
                movie('b', 'Довод', 577922).toJson(),
                movie('c', 'Дюна', 438631).toJson(),
              ],
            }),
          )
          as Map<String, dynamic>,
    );
  }

  http.Response json(Object body) => http.Response(
    jsonEncode(body),
    200,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  /// «Нолан» — сверху человек; «Дюна» — сверху фильм.
  http.Response tmdb(http.Request r) {
    final path = r.url.path;
    if (path.endsWith('/search/multi')) {
      final q = r.url.queryParameters['query'];
      return json({
        'total_pages': 1,
        'results': q == 'нолан'
            ? [
                {
                  'media_type': 'person',
                  'id': 525,
                  'name': 'Christopher Nolan',
                  'known_for_department': 'Directing',
                },
                {'media_type': 'movie', 'id': 1, 'title': 'Нолан'},
              ]
            : [
                {'media_type': 'movie', 'id': 438631, 'title': 'Дюна'},
                {'media_type': 'person', 'id': 9, 'name': 'Дюна Иванова'},
              ],
      });
    }
    if (path.endsWith('/person/525/movie_credits')) {
      return json({
        'crew': [
          {'id': 27205, 'title': 'Начало', 'job': 'Director'},
          {'id': 577922, 'title': 'Довод', 'job': 'Director'},
        ],
      });
    }
    if (path.endsWith('/person/525/tv_credits')) return json({'cast': []});
    return http.Response('{}', 404);
  }

  Future<void> search(WidgetTester tester, String query) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => LocaleController.instance.setCode('ru'));
    final library = repo();
    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(AppTheme.defaultSeed),
          home: Scaffold(
            body: LibraryTab(
              mode: LibraryMode.watchlist,
              repository: library,
              query: query,
            ),
          ),
        ),
      );
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }, () => MockClient((r) async => tmdb(r)));
  }

  testWidgets('по имени режиссёра находятся его фильмы', (tester) async {
    await search(tester, 'Нолан');
    expect(find.byType(PeopleRow), findsOneWidget);
    expect(find.text('Christopher Nolan'), findsOneWidget);
    expect(find.text('Начало'), findsOneWidget);
    expect(find.text('Довод'), findsOneWidget);
    expect(find.text('Дюна'), findsNothing);
  });

  testWidgets('запрос-название людей не подмешивает', (tester) async {
    await search(tester, 'Дюна');
    expect(find.byType(PeopleRow), findsNothing);
    expect(find.text('Дюна'), findsOneWidget);
    expect(find.text('Начало'), findsNothing);
  });
}
