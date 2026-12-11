import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadr/l10n/locale_controller.dart';
import 'package:kadr/models/library_entry.dart';
import 'package:kadr/screens/lists/list_detail_screen.dart';
import 'package:kadr/screens/lists/list_edit_screen.dart';
import 'package:kadr/screens/lists/list_items.dart';
import 'package:kadr/widgets/poster.dart';
import 'package:kadr/screens/lists_screen.dart';
import 'package:kadr/services/movie_repository.dart';
import 'package:kadr/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Экраны списков: удержание позиции убирает её только из списка, с
/// возвратом; на узком телефоне ничего не вылезает за край.
void main() {
  Future<MovieRepository> open(
    WidgetTester tester,
    Widget screen, {
    double width = 420,
    String lang = 'ru',
  }) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = Size(width, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      paths,
      (_) async => throw PlatformException(code: 'no-dir'),
    );
    final repo = MovieRepository.instance;
    await tester.runAsync(() async {
      await LocaleController.instance.setCode(lang);
      await repo.restoreBackup(
        jsonEncode({
          'movies': [
            for (final (u, t, seen) in [
              ('a', 'Первый мститель', true),
              ('b', 'Капитан Марвел', true),
              ('c', 'Железный человек', false),
            ])
              LibraryMovie(
                uuid: u,
                title: t,
                year: 2011,
                runtimeMin: 120,
                status: seen ? LibraryStatus.watched : LibraryStatus.watchlist,
                viewings: [
                  if (seen) Viewing(id: 'v$u', date: DateTime(2026), score: 8),
                ],
              ).toJson(),
          ],
          'series': [
            LibrarySeries(
              tvShowId: 's1',
              title: 'Агент Картер',
              watchlist: true,
            ).toJson(),
          ],
          'lists': [
            MovieList(
              id: 'l1',
              name: 'Марвел по порядку',
              description: 'Вся сага по хронологии',
              items: [
                movieRef('a'),
                movieRef('b'),
                seriesRef('s1'),
                movieRef('c'),
              ],
              editedAt: DateTime(2026, 5, 1),
            ).toJson(),
          ],
        }),
        merge: false,
      );
    });
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.dark(AppTheme.defaultSeed), home: screen),
    );
    await tester.pumpAndSettle();
    return repo;
  }

  testWidgets('удержание: «Убрать из списка» и «Вернуть» на то же место', (
    tester,
  ) async {
    final repo = await open(tester, const ListDetailScreen(listId: 'l1'));
    expect(find.text('Марвел по порядку'), findsOneWidget);
    expect(find.text('сериал'), findsOneWidget);
    await tester.longPress(find.text('Агент Картер'));
    await tester.pumpAndSettle();
    expect(find.text('Убрать из списка'), findsOneWidget);
    expect(find.textContaining('из базы'), findsOneWidget);
    await tester.tap(find.text('Убрать из списка'));
    await tester.pumpAndSettle();
    expect(repo.listById('l1')!.items, ['m:a', 'm:b', 'm:c']);
    expect(repo.seriesById('s1'), isNotNull, reason: 'база не тронута');
    await tester.tap(find.text('Вернуть'));
    await tester.pumpAndSettle();
    expect(repo.listById('l1')!.items, ['m:a', 'm:b', 's:s1', 'm:c']);
  });

  testWidgets('фильтр «Не смотрел» оставляет непросмотренное', (tester) async {
    await open(tester, const ListDetailScreen(listId: 'l1'));
    await tester.tap(find.text('Не смотрел'));
    await tester.pumpAndSettle();
    expect(find.text('Первый мститель'), findsNothing);
    expect(find.text('Железный человек'), findsOneWidget);
    expect(find.text('Агент Картер'), findsOneWidget);
  });

  testWidgets('экран списков: карточка своего списка со счётом', (
    tester,
  ) async {
    await open(tester, const ListsScreen());
    expect(find.text('Марвел по порядку'), findsOneWidget);
    expect(find.textContaining('Посмотрено 2 из 4'), findsOneWidget);
  });

  // Сторож мигания обложек: карусель меняет ширину карточек на каждом кадре,
  // и если постер обложки берёт эту ширину, у картинки каждый кадр новый
  // размер декодирования — она пропадает до заглушки и грузится заново.
  testWidgets('прокрутка карусели не меняет размер постеров обложек', (
    tester,
  ) async {
    await open(tester, const ListsScreen());
    Set<double> widths() => {
      for (final p in tester.widgetList<Poster>(
        find.descendant(
          of: find.byType(ListCover),
          matching: find.byType(Poster),
        ),
      ))
        p.width,
    };
    final before = widths();
    await tester.drag(find.byType(CarouselView), const Offset(-120, 0));
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 16));
    final during = widths();
    await tester.pumpAndSettle();
    expect(before, hasLength(1), reason: 'у всех обложек один размер постера');
    expect(during, before, reason: 'размер не следует за шириной карточки');
  });

  final screens = <String, Widget>{
    'списки': const ListsScreen(),
    'список': const ListDetailScreen(listId: 'l1'),
    'правка': const ListEditScreen(),
    'добавить': const ListAddScreen(listId: 'l1'),
  };
  for (final lang in LocaleController.languages.map((l) => l.code)) {
    testWidgets('320 dp без переполнений: списки, $lang', (tester) async {
      for (final e in screens.entries) {
        await open(tester, e.value, width: 320, lang: lang);
        expect(tester.takeException(), isNull, reason: e.key);
      }
    });
  }
}
