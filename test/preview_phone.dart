// Служебный прогон: как Kadr выглядит на узких телефонах и с крупным
// системным шрифтом. Имя без суффикса `_test`, в обычный прогон не попадает:
//
//   FLUTTER_ROOT=<корень flutter> flutter test test/preview_phone.dart
//
// Ширины 320, 330 (телефон с увеличенным масштабом экрана) и 360 dp, шрифт
// 1.0 и 1.3. Переполнения ловятся через FlutterError.onError и печатаются
// сводкой в конце; снимки — `build/preview/phone_*.png`.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kadr/l10n/locale_controller.dart';
import 'package:kadr/l10n/strings.dart';
import 'package:kadr/models/social.dart';
import 'package:kadr/screens/discover_tab.dart';
import 'package:kadr/screens/home_shell.dart';
import 'package:kadr/screens/browse_screens.dart';
import 'package:kadr/screens/movie_sheet.dart';
import 'package:kadr/screens/series_screen.dart';
import 'package:kadr/screens/settings_screen.dart';
import 'package:kadr/screens/statistics_screen.dart';
import 'package:kadr/services/movie_repository.dart';
import 'package:kadr/services/social/social_controller.dart';
import 'package:kadr/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _out = 'build/preview';

const _sizes = {
  '320': Size(320, 640),
  '330': Size(330, 705),
  '360': Size(360, 780),
};

const _normalSizes = {'393': Size(393, 852), '411': Size(411, 914)};

const _scales = [1.0, 1.3];

const _genres = [
  'боевик',
  'приключения',
  'комедия',
  'фантастика',
  'драма',
  'триллер',
  'фэнтези',
  'мультфильм',
  'семейный',
  'криминал',
  'мелодрама',
  'ужасы',
  'детектив',
  'документальный',
  'история',
  'военный',
  'музыка',
  'вестерн',
];

/// Ответ `/search/multi` на «Нолан»: двое людей, фильмы и сериал вперемешку.
final _multi = {
  'page': 1,
  'total_pages': 1,
  'results': [
    {
      'media_type': 'person',
      'id': 525,
      'name': 'Кристофер Нолан',
      'known_for_department': 'Directing',
      'known_for': [
        {'title': 'Начало'},
      ],
    },
    {
      'media_type': 'person',
      'id': 1,
      'name': 'Джонатан Нолан',
      'known_for_department': 'Writing',
      'known_for': [
        {'name': 'Мир Дикого запада'},
      ],
    },
    {
      'media_type': 'person',
      'id': 2,
      'name': 'Кристина Нолан-Вестерберг',
      'known_for_department': 'Acting',
      'known_for': [
        {'title': 'Тёмный рыцарь: Возрождение легенды'},
      ],
    },
    {
      'media_type': 'movie',
      'id': 10,
      'title': 'Нолан: от «Преследования» до «Оппенгеймера»',
      'release_date': '2024-05-01',
      'vote_average': 7.4,
    },
    {
      'media_type': 'tv',
      'id': 11,
      'name': 'Нолан и Ко',
      'first_air_date': '2019-03-01',
      'vote_average': 6.8,
    },
    {
      'media_type': 'movie',
      'id': 12,
      'title': 'Проклятие Нолана',
      'release_date': '2003-10-01',
      'vote_average': 5.1,
    },
    {
      'media_type': 'tv',
      'id': 13,
      'name': 'Семейство Ноланов',
      'first_air_date': '2021-01-01',
    },
  ],
};

/// Названия сериала и фильма, которые прогон открывает: только на них
/// подмена отвечает поиском, чтобы фоновое обогащение библиотеки не
/// перекроило остальные записи.
String? _focusSeries, _focusMovie;

const _tvId = 9100, _movieId = 9200;

/// Актёры с длинными именами и ролями — проверка ряда «В ролях».
final _cast = [
  for (final (name, role) in [
    ('Анна-Мария Константинопольская', 'Ведущая импровизации'),
    ('Пётр Иванов', 'Камео'),
    ('Ли Сяолун', 'Он же'),
    ('Мэри-Кейт Олсен-Вандербильт', 'Соседка по комнате'),
    ('Ольга Ким', 'Режиссёр монтажа'),
  ])
    {'id': name.length, 'name': name, 'character': role},
];

http.Response _ok(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

/// Портреты для страницы человека: `build/preview/portrait*.jpg`, если лежат
/// (в гит не идут — это чужие фото). Картинка отдаётся по имени из пути,
/// без файла — основная.
File _portrait(String path) {
  final named = File('build/preview/${path.split('/').last}');
  return named.existsSync() ? named : File('build/preview/portrait.jpg');
}

http.Response _fakeTmdb(http.Request request) {
  final path = request.url.path;
  final query = request.url.queryParameters['query'];
  if (path.endsWith('/search/multi')) return _ok(_multi);
  if (path.contains('/t/p/') && _portrait(path).existsSync()) {
    return http.Response.bytes(
      _portrait(path).readAsBytesSync(),
      200,
      headers: {'content-type': 'image/jpeg'},
    );
  }
  if (path.endsWith('/person/525')) {
    return _ok({
      'id': 525,
      'name': 'Джош Бролин',
      'birthday': '1968-02-12',
      'place_of_birth': 'Santa Monica, Los Angeles, California, USA',
      'known_for_department': 'Acting',
      'profile_path': '/portrait.jpg',
      'biography': 'Джош Джеймс Бролин. Родился в 1968 году в Лос-Анджелесе.',
      'images': {
        'profiles': [
          for (final f in ['portrait.jpg', 'portrait_2.jpg', 'portrait_3.jpg'])
            {'file_path': '/$f'},
        ],
      },
    });
  }
  if (path.endsWith('/person/525/movie_credits')) {
    return _ok({
      'cast': [
        for (var i = 1; i <= 12; i++)
          {
            'id': 700 + i,
            'title': 'Фильм $i',
            'release_date': '20${10 + i}-01-01',
          },
      ],
    });
  }
  if (path.endsWith('/person/525/tv_credits')) return _ok({'cast': []});
  if (path.endsWith('/search/tv') && query == _focusSeries) {
    return _ok({
      'results': [
        {'id': _tvId, 'name': query, 'first_air_date': '2019-01-01'},
      ],
    });
  }
  if (path.endsWith('/search/movie') && query == _focusMovie) {
    final year = request.url.queryParameters['year'];
    return _ok({
      'results': [
        {
          'id': _movieId,
          'title': query,
          'original_title': query,
          'release_date': '${year ?? 2015}-09-24',
          'vote_average': 7.1,
        },
      ],
    });
  }
  if (path.endsWith('/tv/$_tvId')) {
    return _ok({
      'id': _tvId,
      'name': _focusSeries,
      'overview': 'Импровизаторы выходят на сцену без сценария.',
      'first_air_date': '2019-01-01',
      'status': 'Returning Series',
      'genres': [
        {'id': 35, 'name': 'Комедия'},
      ],
      'seasons': [
        for (var n = 1; n <= 6; n++)
          {
            'season_number': n,
            'episode_count': 8,
            'name': 'Сезон $n',
            'air_date': '${2018 + n}-01-01',
          },
      ],
      'last_episode_to_air': {'season_number': 6, 'episode_number': 8},
      'credits': {'cast': _cast},
    });
  }
  final season = RegExp('/tv/$_tvId/season/(\\d+)\$').firstMatch(path);
  if (season != null) {
    final n = int.parse(season.group(1)!);
    return _ok({
      'episodes': [
        for (var e = 1; e <= 8; e++)
          {
            'season_number': n,
            'episode_number': e,
            'name': 'Выпуск $e: очень длинное название серии для проверки',
            'air_date': '${2018 + n}-01-${(e * 3).toString().padLeft(2, '0')}',
            'runtime': 24,
          },
      ],
    });
  }
  if (path.endsWith('/movie/$_movieId')) {
    return _ok({
      'id': _movieId,
      'title': _focusMovie,
      'overview':
          'Семидесятилетний вдовец устраивается стажёром в интернет-магазин.',
      'tagline': 'Опыт никогда не выходит из моды',
      'runtime': 121,
      'budget': 35000000,
      'revenue': 194600000,
      'genres': [
        {'id': 35, 'name': 'комедия'},
        {'id': 18, 'name': 'драма'},
      ],
      'production_countries': [
        {'iso_3166_1': 'US', 'name': 'США'},
      ],
      'credits': {
        'cast': _cast,
        'crew': [
          {'id': 77, 'name': 'Нэнси Мейерс', 'job': 'Director'},
        ],
      },
    });
  }
  _missed.add(path);
  return http.Response('{}', 404);
}

/// Пути, на которые у подмены нет ответа: печатаются в конце прогона.
final _missed = <String>{};

/// Ошибки фреймворка, кроме переполнений: печатаются числом в конце.
var _errors = 0;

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

void main() {
  testWidgets('вёрстка на узких телефонах', (tester) async {
    // Сеть подменена: поиск в «Обзоре» получает готовый ответ TMDB.
    await http.runWithClient(
      () => _run(tester),
      () => MockClient((r) async => _fakeTmdb(r)),
    );
  });
}

Future<void> _run(WidgetTester tester) async {
  {
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    SharedPreferences.setMockInitialValues({});
    final cache = Directory('$_out/cache')..createSync(recursive: true);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async {
        if (call.method == 'getApplicationDocumentsDirectory') {
          throw MissingPluginException();
        }
        return cache.absolute.path;
      },
    );

    // Переполнения копим по экранам, остальное печатаем как есть.
    var screen = '';
    final overflows = <String, Set<String>>{};
    FlutterError.onError = (d) {
      if (d.exception is MissingPluginException) return;
      final text = d.exceptionAsString();
      if (text.contains('overflowed')) {
        final where =
            d.informationCollector
                ?.call()
                .map((e) => e.toString())
                .firstWhere((s) => s.contains('.dart:'), orElse: () => '') ??
            '';
        overflows
            .putIfAbsent(screen, () => {})
            .add('${text.split('\n').first} ${where.trim()}');
        return;
      }
      if (text.contains('HTTP') || text.contains('NetworkImage')) return;
      _errors++;
      FlutterError.presentError(d);
    };

    await tester.runAsync(() async {
      await _loadFonts();
      await LocaleController.instance.setCode('ru');
      final seed = File('tool/personal_seed_backup.json');
      if (seed.existsSync()) {
        // В снимке библиотеки жанров нет: раздаём их по кругу, чтобы лист
        // фильтров выглядел как у живой библиотеки, с дюжиной чипов.
        final data =
            jsonDecode(await seed.readAsString()) as Map<String, dynamic>;
        final movies = (data['movies'] as List).cast<Map<String, dynamic>>();
        for (var i = 0; i < movies.length; i++) {
          movies[i]['genres'] = [
            _genres[i % _genres.length],
            _genres[(i * 7 + 3) % _genres.length],
          ];
        }
        await MovieRepository.instance.importJson(jsonEncode(data));
      }
    });
    SocialController.instance.debugSetSession(
      const SocialUser(
        id: 'me-preview',
        displayName: 'Кинолюб',
        avatarVer: 0,
        friendCode: 'K7QM2X',
        email: 'kino@example.com',
        hasRecovery: true,
      ),
      friends: const FriendsData(),
    );
    final repo = MovieRepository.instance;
    final series = repo.currentlyWatching.isNotEmpty
        ? repo.currentlyWatching.first
        : null;
    final movie = repo.watched.isNotEmpty ? repo.watched.first : null;
    _focusSeries = series?.title;
    _focusMovie = movie?.title;

    Future<void> frames(int ms) async {
      for (var t = 0; t < ms; t += 50) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    // Все ширины и оба масштаба шрифта по-русски плюс немецкий на самом узком:
    // у него самые длинные подписи.
    // Обычные телефоны 393 и 411 dp — с обычным шрифтом: на них узкие
    // раскладки включаться не должны.
    final runs = [
      for (final size in _sizes.entries)
        for (final scale in _scales) (size, scale, 'ru'),
      (_sizes.entries.first, 1.0, 'de'),
      for (final size in _normalSizes.entries) (size, 1.0, 'ru'),
    ];
    for (final (size, scale, lang) in runs) {
      {
        await tester.runAsync(() => LocaleController.instance.setCode(lang));
        final tag =
            '${size.key}_x${scale.toStringAsFixed(1)}'
            '${lang == 'ru' ? '' : '_$lang'}';
        tester.view.physicalSize = size.value * 2;
        tester.view.devicePixelRatio = 2;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        final key = GlobalKey();

        Future<void> shoot(String name) async {
          await tester.runAsync(() async {
            await Directory(_out).create(recursive: true);
            final boundary =
                key.currentContext!.findRenderObject() as RenderRepaintBoundary;
            final image = await boundary.toImage(pixelRatio: 2);
            final data = await image.toByteData(format: ui.ImageByteFormat.png);
            image.dispose();
            await File(
              '$_out/phone_${tag}_$name.png',
            ).writeAsBytes(data!.buffer.asUint8List());
          });
        }

        Widget app(Widget home) => RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: AppTheme.dark(AppTheme.defaultSeed),
            home: home,
          ),
        );

        screen = '$tag главная';
        await tester.pumpWidget(app(const HomeShell()));
        await frames(600);

        Future<void> tab(String label, String name) async {
          screen = '$tag $name';
          await tester.tap(find.byTooltip(label).last);
          await frames(1200);
          await shoot(name);
        }

        await tab(tr('nav_watched'), '1_watched');
        await tab(tr('nav_watchlist'), '2_watchlist');

        screen = '$tag 2b_filters';
        await tester.tap(find.byTooltip(tr('filters')).first);
        await frames(900);
        await shoot('2b_filters');
        // Лист прокручен до конца: год и кнопки.
        await tester.drag(find.byType(FilterChip).first, const Offset(0, -600));
        await frames(600);
        await shoot('2c_filters_end');
        await tester.tapAt(const Offset(10, 10));
        await frames(600);

        await tab(tr('nav_discover'), '3_discover');
        await tab(tr('nav_profile'), '4_profile');

        Future<void> direct(Widget page, String name, {int wait = 1500}) async {
          screen = '$tag $name';
          await tester.pumpWidget(app(page));
          await frames(wait);
          await shoot(name);
        }

        await direct(
          const Scaffold(body: DiscoverTab(query: 'Нолан')),
          '3b_search',
        );
        await direct(const SettingsScreen(), '5_settings');
        // Экран листается вниз короткими шагами: в кадр попадают серии,
        // «В ролях» и кнопки под шапкой.
        Future<void> scrolled(String name, int steps) async {
          for (var i = 0; i < steps; i++) {
            await tester.dragFrom(
              Offset(size.value.width / 2, size.value.height * 0.7),
              const Offset(0, -220),
            );
            await frames(300);
          }
          await shoot(name);
        }

        if (series != null) {
          await direct(SeriesScreen(series: series), '6_series', wait: 3000);
          await scrolled('6b_series_down', 2);
          await scrolled('6c_series_more', 3);
        }
        if (movie != null) {
          await direct(MovieScreen(movie: movie), '7_movie', wait: 2000);
          await scrolled('7b_movie_down', 3);
          await scrolled('7c_movie_more', 3);
        }
        await direct(const StatisticsScreen(), '8_stats', wait: 2000);
        await direct(
          const PersonScreen(personId: 525, personName: 'Джош Бролин'),
          '9_person',
          wait: 3000,
        );
      }
    }

    // ignore: avoid_print
    print('\n===== ПЕРЕПОЛНЕНИЯ =====');
    if (overflows.isEmpty) {
      // ignore: avoid_print
      print('нет');
    }
    for (final e in overflows.entries) {
      // ignore: avoid_print
      print('-- ${e.key}');
      for (final o in e.value) {
        // ignore: avoid_print
        print('   $o');
      }
    }
    // ignore: avoid_print
    print('===== ОШИБКИ: $_errors, БЕЗ ОТВЕТА: ${_missed.join(', ')}');

    SocialController.instance.debugSetSession(null);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 1));
  }
}
