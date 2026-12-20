import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadr/l10n/locale_controller.dart';
import 'package:kadr/models/library_entry.dart';
import 'package:kadr/screens/library_tab.dart';
import 'package:kadr/services/episode_cache.dart';
import 'package:kadr/services/movie_repository.dart';
import 'package:kadr/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Строки серий в ленте «Просмотрено»: название, под ним сезон с номером.
/// Запуск: `FLUTTER_ROOT=<корень flutter> flutter test test/preview_feed_rows.dart`,
/// снимки в `build/preview/feed_rows_*.png`. Кадров нет (сеть в тестах
/// закрыта), на их месте заглушки того же размера.
const _out = 'build/preview';

Future<void> _loadFonts() async {
  Future<void> load(String family, String path) async {
    final loader = FontLoader(family)
      ..addFont(File(path).readAsBytes().then((b) => ByteData.view(b.buffer)));
    await loader.load();
  }

  await load('Unbounded', 'assets/fonts/Unbounded.ttf');
  await load('Onest', 'assets/fonts/Onest.ttf');
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root != null) {
    await load(
      'MaterialIcons',
      '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    );
  }
}

MovieRepository _repo() {
  final evening = DateTime(2026, 12, 20);
  final series = LibrarySeries(
    tvShowId: 'mentalist',
    title: 'Менталист',
    tmdbId: 5920,
    episodes: [
      for (final (number, hour, minute, score) in [
        (13, 18, 2, 8.5),
        (14, 18, 48, null),
        (15, 19, 40, 9.0),
        (16, 20, 34, 9.5),
        (17, 22, 11, 9.0),
      ])
        Episode(
          season: 1,
          number: number,
          watchedAt: evening.add(Duration(hours: hour, minutes: minute)),
          score: score,
        ),
    ],
  );
  return MovieRepository.detached(
    jsonDecode(
          jsonEncode({
            'series': [series.toJson()],
          }),
        )
        as Map<String, dynamic>,
  );
}

void main() {
  testWidgets('строки серий с названиями', (tester) async {
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    SharedPreferences.setMockInitialValues({});
    await tester.runAsync(() async {
      await _loadFonts();
      await LocaleController.instance.setCode('ru');
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'eps.5920.1',
        jsonEncode({
          'at': DateTime.now().toIso8601String(),
          'full': true,
          'l': 'ru-RU',
          's': <String, String>{},
          'n': {
            '13': 'Красный',
            '14': 'Кроваво-красный хрусталь и все кроваво-красные пятна',
            '16': 'Красный цвет',
            '17': 'Багровый',
          },
        }),
      );
      EpisodeCache.instance.debugReset();
      await EpisodeCache.instance.load();
    });

    for (final (width, scale) in [(320.0, 1.3), (360.0, 1.0), (411.0, 1.0)]) {
      tester.view.physicalSize = Size(width, 760) * 2;
      tester.view.devicePixelRatio = 2;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: AppTheme.dark(AppTheme.defaultSeed),
            home: Scaffold(
              body: LibraryTab(
                mode: LibraryMode.watched,
                repository: _repo(),
                readOnly: true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await Directory(_out).create(recursive: true);
        final boundary =
            key.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 2);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        await File(
          '$_out/feed_rows_${width.toInt()}_x$scale.png',
        ).writeAsBytes(data!.buffer.asUint8List());
      });
    }
  });
}
