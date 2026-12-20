import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadr/services/episode_cache.dart';
import 'package:kadr/widgets/episode_still.dart';
import 'package:kadr/l10n/locale_controller.dart';
import 'package:kadr/models/library_entry.dart';
import 'package:kadr/screens/library_tab.dart';
import 'package:kadr/services/movie_repository.dart';
import 'package:kadr/theme/app_theme.dart';
import 'package:kadr/widgets/settings_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Три серии одним вечером: в ленте это одна сессия сериала.
MovieRepository _repo({SeriesAir? air, int? tmdbId}) {
  final series = LibrarySeries(
    tvShowId: 'got',
    title: 'Игра Престолов',
    tmdbId: tmdbId,
    air: air,
    episodes: [
      Episode(
        season: 7,
        number: 2,
        watchedAt: DateTime(2026, 9, 14, 19, 56),
        score: 8.5,
      ),
      Episode(
        season: 7,
        number: 3,
        watchedAt: DateTime(2026, 9, 14, 21, 57),
        score: 9,
      ),
      Episode(
        season: 7,
        number: 4,
        watchedAt: DateTime(2026, 9, 14, 22, 52),
        score: 9,
      ),
    ],
  );
  // Круг через JSON: так же данные попадают в ленту из файла.
  return MovieRepository.detached(
    jsonDecode(
          jsonEncode({
            'series': [series.toJson()],
          }),
        )
        as Map<String, dynamic>,
  );
}

Material _blockOf(WidgetTester tester, String text) => tester.widget<Material>(
  find.ancestor(of: find.text(text), matching: find.byType(Material)).first,
);

Rect _blockRect(WidgetTester tester, String text) => tester.getRect(
  find.ancestor(of: find.text(text), matching: find.byType(Material)).first,
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('сессия сериала: шапка и каждая серия своим блоком', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => LocaleController.instance.setCode('ru'));

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(AppTheme.defaultSeed),
        home: Scaffold(
          body: LibraryTab(
            mode: LibraryMode.watched,
            repository: _repo(),
            readOnly: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    const outer = Radius.circular(22);
    const inner = Radius.circular(SettingsGroup.innerRadius);
    expect(
      _blockOf(tester, 'Игра Престолов').borderRadius,
      const BorderRadius.vertical(top: outer, bottom: inner),
    );
    // Новые серии сверху, последней в группе идёт самая ранняя.
    expect(
      _blockOf(tester, 'S7·E4').borderRadius,
      const BorderRadius.vertical(top: inner, bottom: inner),
    );
    expect(
      _blockOf(tester, 'S7·E3').borderRadius,
      const BorderRadius.vertical(top: inner, bottom: inner),
    );
    expect(
      _blockOf(tester, 'S7·E2').borderRadius,
      const BorderRadius.vertical(top: inner, bottom: outer),
    );

    // Блоки разделяет зазор, линии между шапкой и сериями нет.
    final head = _blockRect(tester, 'Игра Престолов');
    final first = _blockRect(tester, 'S7·E4');
    final second = _blockRect(tester, 'S7·E3');
    expect(first.top - head.bottom, SettingsGroup.gap);
    expect(second.top - first.bottom, SettingsGroup.gap);
    expect(
      find.descendant(
        of: find
            .ancestor(
              of: find.text('Игра Престолов'),
              matching: find.byType(Material),
            )
            .first,
        matching: find.byType(Divider),
      ),
      findsNothing,
    );

    // У каждой серии кадр 16:9; без TMDB — заглушка того же размера с play.
    for (final label in ['S7·E4', 'S7·E3', 'S7·E2']) {
      final block = find
          .ancestor(of: find.text(label), matching: find.byType(Material))
          .first;
      final still = find.descendant(
        of: block,
        matching: find.byType(EpisodeStill),
      );
      expect(still, findsOneWidget, reason: label);
      expect(
        tester.getSize(still),
        const Size(EpisodeStill.width, EpisodeStill.height),
        reason: label,
      );
      expect(
        find.descendant(
          of: still,
          matching: find.byIcon(Icons.play_arrow_rounded),
        ),
        findsOneWidget,
        reason: label,
      );
    }
    expect(find.byType(SettingsIconChip), findsNothing);
    expect(find.byType(CachedNetworkImage), findsNothing);
  });

  testWidgets('кадр и название серии из кэша сезона, номер под названием', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    EpisodeCache.instance.debugReset();
    addTearDown(EpisodeCache.instance.debugReset);
    await tester.runAsync(() => LocaleController.instance.setCode('ru'));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'eps.1399.7',
      jsonEncode({
        'at': DateTime.now().toIso8601String(),
        'full': true,
        'l': 'ru-RU',
        's': {'2': '/two.jpg', '3': '/three.jpg', '4': '/four.jpg'},
        'n': {'2': 'Сыны гарпии', '4': 'Восточный дозор'},
      }),
    );
    await tester.runAsync(EpisodeCache.instance.load);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(AppTheme.defaultSeed),
        home: Scaffold(
          body: LibraryTab(
            mode: LibraryMode.watched,
            repository: _repo(tmdbId: 1399),
            readOnly: true,
          ),
        ),
      ),
    );
    await tester.pump();

    final urls = tester
        .widgetList<CachedNetworkImage>(find.byType(CachedNetworkImage))
        .map((image) => image.imageUrl)
        .toList();
    expect(urls, [
      'https://image.tmdb.org/t/p/w300/four.jpg',
      'https://image.tmdb.org/t/p/w300/three.jpg',
      'https://image.tmdb.org/t/p/w300/two.jpg',
    ]);

    // С названием: оно сверху, сезон с номером и время — строкой ниже.
    expect(find.text('Восточный дозор'), findsOneWidget);
    expect(find.text('S7·E4 · 22:52'), findsOneWidget);
    expect(find.text('Сыны гарпии'), findsOneWidget);
    expect(find.text('S7·E2 · 19:56'), findsOneWidget);
    final title = tester.getRect(find.text('Восточный дозор'));
    final details = tester.getRect(find.text('S7·E4 · 22:52'));
    expect(details.top, greaterThanOrEqualTo(title.bottom));
    // Без названия номер наверху, внизу только время.
    expect(find.text('S7·E3'), findsOneWidget);
    expect(find.text('21:57'), findsOneWidget);
  });

  test('заглушки TMDB «Эпизод 5» за название не считаются', () {
    for (final name in ['Эпизод 5', 'Episode 12', 'Folge 3', 'Épisode 1']) {
      expect(isPlaceholderEpisodeName(name), isTrue, reason: name);
    }
    for (final name in ['Восточный дозор', 'Эпизод IV', 'Серия ошибок']) {
      expect(isPlaceholderEpisodeName(name), isFalse, reason: name);
    }
  });

  test('сезон перепрашивается при смене языка', () async {
    EpisodeCache.instance.debugReset();
    addTearDown(EpisodeCache.instance.debugReset);
    await LocaleController.instance.setCode('ru');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'eps.9.1',
      jsonEncode({
        'at': DateTime.now().toIso8601String(),
        'full': true,
        'l': 'ru-RU',
        's': {'1': '/a.jpg'},
        'n': {'1': 'Пилот'},
      }),
    );
    await EpisodeCache.instance.load();
    expect(EpisodeCache.instance.needsFetch(9, 1), isFalse);
    expect(EpisodeCache.instance.nameOf(9, 1, 1), 'Пилот');

    await LocaleController.instance.setCode('en');
    addTearDown(() => LocaleController.instance.setCode('ru'));
    expect(EpisodeCache.instance.needsFetch(9, 1), isTrue);
    // Пока ответа нет, старое остаётся на месте.
    expect(EpisodeCache.instance.nameOf(9, 1, 1), 'Пилот');
  });

  test('сезон без части кадров перепроверяется через неделю', () async {
    EpisodeCache.instance.debugReset();
    addTearDown(EpisodeCache.instance.debugReset);
    await LocaleController.instance.setCode('ru');
    final prefs = await SharedPreferences.getInstance();
    final old = DateTime.now().subtract(const Duration(days: 8));
    await prefs.setString(
      'eps.5.1',
      jsonEncode({
        'at': old.toIso8601String(),
        'l': 'ru-RU',
        's': {'1': '/a.jpg'},
      }),
    );
    await prefs.setString(
      'eps.5.2',
      jsonEncode({
        'at': old.toIso8601String(),
        'full': true,
        'l': 'ru-RU',
        's': {'1': '/b.jpg'},
      }),
    );
    await EpisodeCache.instance.load();

    expect(
      EpisodeCache.instance.stillOf(5, 1, 1),
      'https://image.tmdb.org/t/p/w300/a.jpg',
    );
    expect(EpisodeCache.instance.stillOf(5, 1, 2), isNull);
    expect(EpisodeCache.instance.needsFetch(5, 1), isTrue);
    expect(EpisodeCache.instance.needsFetch(5, 2), isFalse);
  });

  Future<ColorScheme> pumpFeed(WidgetTester tester, SeriesAir air) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => LocaleController.instance.setCode('ru'));
    final theme = AppTheme.dark(AppTheme.defaultSeed);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(
          body: LibraryTab(
            mode: LibraryMode.watched,
            repository: _repo(air: air),
            readOnly: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return theme.colorScheme;
  }

  testWidgets('финал: шапка залита акцентом, вместо серий итог', (
    tester,
  ) async {
    final scheme = await pumpFeed(
      tester,
      const SeriesAir(status: 'Ended', aired: 3, lastSeason: 7),
    );
    expect(find.text('Финал · 3\u00A0серии за\u00A0один\u00A0день'), findsOneWidget);
    expect(find.textContaining('E2–E4'), findsNothing);
    expect(_blockOf(tester, 'Игра Престолов').color, scheme.primaryContainer);
    expect(find.byIcon(Icons.flag_rounded), findsWidgets);
    // Серии остаются обычными блоками.
    expect(_blockOf(tester, 'S7·E4').color, scheme.surfaceContainerHigh);
  });

  testWidgets('догнал: шапка тише финала и говорит, что ждём', (tester) async {
    final scheme = await pumpFeed(
      tester,
      const SeriesAir(status: 'Returning Series', aired: 3, lastSeason: 7),
    );
    expect(find.text('Догнал · ждём 8-й сезон'), findsOneWidget);
    expect(
      _blockOf(tester, 'Игра Престолов').color,
      scheme.surfaceContainerHighest,
    );
    expect(find.byIcon(Icons.update_rounded), findsWidgets);
  });

  testWidgets('сериал ещё смотрят: шапка как раньше', (tester) async {
    final scheme = await pumpFeed(
      tester,
      const SeriesAir(status: 'Returning Series', aired: 5, lastSeason: 7),
    );
    expect(find.textContaining('E2–E4'), findsOneWidget);
    expect(_blockOf(tester, 'Игра Престолов').color, scheme.surfaceContainerHigh);
  });

  testWidgets('финал: оценка в шапке по всему сериалу, а не за вечер', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => LocaleController.instance.setCode('ru'));
    final series = LibrarySeries(
      tvShowId: 'got',
      title: 'Игра Престолов',
      air: const SeriesAir(status: 'Ended', aired: 2, lastSeason: 1),
      episodes: [
        Episode(season: 1, number: 1, watchedAt: DateTime(2026, 9, 1, 20), score: 6),
        Episode(season: 1, number: 2, watchedAt: DateTime(2026, 9, 14, 20), score: 9),
      ],
    );
    final repo = MovieRepository.detached(
      jsonDecode(jsonEncode({'series': [series.toJson()]}))
          as Map<String, dynamic>,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(AppTheme.defaultSeed),
        home: Scaffold(
          body: LibraryTab(
            mode: LibraryMode.watched,
            repository: repo,
            readOnly: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final head = find
        .ancestor(
          of: find.textContaining('Финал'),
          matching: find.byType(Material),
        )
        .first;
    expect(find.descendant(of: head, matching: find.text('7.5')), findsOneWidget);
    expect(find.descendant(of: head, matching: find.text('9.0')), findsNothing);
  });
}
