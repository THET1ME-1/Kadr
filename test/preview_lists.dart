// Превью экранов списков в PNG, без телефона:
//   FLUTTER_ROOT=<корень flutter> flutter test test/preview_lists.dart \
//     --dart-define=POSTERS=<папка с jpg>
// Постеры берутся из папки POSTERS (любые картинки 2:3); без неё рисуются
// заглушки. Кладёт build/preview/lists_*.png. В обычный прогон не попадает.

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadr/l10n/locale_controller.dart';
import 'package:kadr/models/library_entry.dart';
import 'package:kadr/screens/lists/list_detail_screen.dart';
import 'package:kadr/screens/lists_screen.dart';
import 'package:kadr/services/movie_repository.dart';
import 'package:kadr/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _out = 'build/preview';
const _posters = String.fromEnvironment('POSTERS');

Future<void> _loadFonts() async {
  Future<void> load(String family, String path) async {
    final f = File(path);
    if (!f.existsSync()) return;
    final loader = FontLoader(family)
      ..addFont(f.readAsBytes().then((b) => ByteData.view(b.buffer)));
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

List<String> _files() => _posters.isEmpty
    ? const []
    : (Directory(_posters)
          .listSync()
          .whereType<File>()
          .map((f) => f.path)
          .where((p) => p.endsWith('.jpg'))
          .toList()
        ..sort());

String _library() {
  final files = _files();
  String? poster(int i) => files.isEmpty ? null : files[i % files.length];
  const titles = [
    'Первый мститель',
    'Капитан Марвел',
    'Железный человек',
    'Железный человек 2',
    'Невероятный Халк',
    'Тор',
    'Мстители',
    'Железный человек 3',
    'Тор 2',
    'Стражи Галактики',
    'Дэдпул',
    'Дюна',
  ];
  return jsonEncode({
    'movies': [
      for (var i = 0; i < titles.length; i++)
        LibraryMovie(
          uuid: 'm$i',
          title: titles[i],
          year: 2011 + i,
          runtimeMin: 125,
          posterUrl: poster(i),
          favorite: i % 3 == 0,
          status: i < 7 ? LibraryStatus.watched : LibraryStatus.watchlist,
          viewings: [
            if (i < 7)
              Viewing(
                id: 'v$i',
                date: DateTime(2026, 1, i + 1),
                score: 7 + i * 0.3,
              ),
          ],
        ).toJson(),
    ],
    'series': [
      LibrarySeries(
        tvShowId: 's1',
        title: 'Агент Картер',
        watchlist: true,
        posterUrl: poster(13),
      ).toJson(),
    ],
    'lists': [
      MovieList(
        id: 'l1',
        name: 'Марвел по порядку',
        description:
            'Вся сага по хронологии событий, сериалы вперемешку с фильмами.',
        items: [
          for (var i = 0; i < 7; i++) movieRef('m$i'),
          seriesRef('s1'),
          movieRef('m7'),
          movieRef('m8'),
        ],
        editedAt: DateTime(2026, 5, 1),
      ).toJson(),
      MovieList(
        id: 'l2',
        name: 'Новогоднее',
        items: [movieRef('m10'), movieRef('m11'), movieRef('m2')],
        editedAt: DateTime(2026, 3, 1),
      ).toJson(),
      MovieList(
        id: 'l3',
        name: 'Пустой список',
        editedAt: DateTime(2026, 1, 1),
      ).toJson(),
    ],
  });
}

late bool _light;

Future<void> _shoot(
  WidgetTester tester,
  String name,
  Widget screen, {
  double height = 844,
  Future<void> Function()? act,
}) async {
  tester.view.physicalSize = Size(390, height);
  tester.view.devicePixelRatio = 1;
  final key = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _light
            ? AppTheme.light(AppTheme.defaultSeed)
            : AppTheme.dark(AppTheme.defaultSeed),
        home: screen,
      ),
    ),
  );
  // Картинки с диска читаются и декодируются вне фейкового времени теста:
  // несколько раз даём реальному времени пройти и перерисовываем кадр.
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 400)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
  if (act != null) {
    await act();
    await tester.pumpAndSettle();
  }
  await tester.runAsync(() async {
    await Directory(_out).create(recursive: true);
    final boundary =
        key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    await File(
      '$_out/lists_${name}_${_light ? 'light' : 'dark'}.png',
    ).writeAsBytes(data!.buffer.asUint8List());
  });
  await tester.pumpWidget(const SizedBox());
  await tester.pumpAndSettle();
}

Future<void> _all(WidgetTester tester) async {
  await _shoot(tester, '01_lists', const ListsScreen());
  await _shoot(
    tester,
    '02_list',
    const ListDetailScreen(listId: 'l1'),
    height: 1300,
  );
  await _shoot(
    tester,
    '03_item',
    const ListDetailScreen(listId: 'l1'),
    act: () => tester.longPress(find.text('Тор').first),
  );
  await _shoot(
    tester,
    '04_unseen',
    const ListDetailScreen(listId: 'l1'),
    act: () => tester.tap(find.text('Не смотрел')),
  );
}

void main() {
  testWidgets('рендер списков', (tester) async {
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      paths,
      (_) async => throw PlatformException(code: 'no-dir'),
    );
    await tester.runAsync(() async {
      await _loadFonts();
      await LocaleController.instance.setCode('ru');
      await MovieRepository.instance.restoreBackup(_library(), merge: false);
    });
    for (final light in [false, true]) {
      _light = light;
      await _all(tester);
    }
  });
}
