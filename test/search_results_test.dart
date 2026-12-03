import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kadr/screens/search_results.dart';
import 'package:kadr/widgets/movie_cards.dart';
import 'package:kadr/widgets/person_card.dart';

http.Response _json(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Future<void> _pumpFrames(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  testWidgets('люди рядом сверху, страница из одних людей пропускается', (
    tester,
  ) async {
    final pages = <int>[];
    await http.runWithClient(
      () async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(body: SearchResults(query: 'Нолан')),
          ),
        );
        await _pumpFrames(tester);
      },
      () => MockClient((r) async {
        final page = int.parse(r.url.queryParameters['page']!);
        pages.add(page);
        if (page == 1) {
          return _json({
            'total_pages': 2,
            'results': [
              {'media_type': 'person', 'id': 1, 'name': 'Кристофер Нолан'},
            ],
          });
        }
        return _json({
          'total_pages': 2,
          'results': [
            {'media_type': 'movie', 'id': 10, 'title': 'Начало'},
            {'media_type': 'tv', 'id': 11, 'name': 'Мир Дикого запада'},
          ],
        });
      }),
    );

    expect(pages.take(2), [1, 2]);
    expect(find.byType(PersonCard), findsOneWidget);
    expect(find.byType(DiscoverMovieCard), findsOneWidget);
    expect(find.byType(DiscoverSeriesCard), findsOneWidget);
    // Сериал в смешанной выдаче подписан.
    expect(find.textContaining('Сериал'), findsOneWidget);
  });

  testWidgets('после сбоя «Повторить» берёт ту же страницу, а не следующую', (
    tester,
  ) async {
    final pages = <int>[];
    var failSecond = true;
    await http.runWithClient(
      () async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(body: SearchResults(query: 'Дюна')),
          ),
        );
        await _pumpFrames(tester);
        // Вторая страница упала: внизу кнопка повтора.
        expect(find.byIcon(Icons.refresh_rounded), findsOneWidget);
        failSecond = false;
        await tester.tap(find.byIcon(Icons.refresh_rounded));
        await _pumpFrames(tester);
      },
      () => MockClient((r) async {
        final page = int.parse(r.url.queryParameters['page']!);
        pages.add(page);
        if (page == 2 && failSecond) {
          throw const SocketException('нет сети');
        }
        return _json({
          'total_pages': 3,
          'results': [
            {'media_type': 'movie', 'id': page, 'title': 'Дюна $page'},
          ],
        });
      }),
    );

    expect(pages.take(3), [1, 2, 2]);
    expect(find.text('Дюна 2'), findsOneWidget);
  });
}
