// Превью экранов дневника просмотра в PNG, без телефона:
//   FLUTTER_ROOT=<корень flutter> flutter test test/preview_diary.dart
// Кладёт build/preview/diary_*.png в светлой и тёмной теме. Файл назван без
// суффикса `_test`, поэтому в обычный прогон не попадает.

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadr/l10n/locale_controller.dart';
import 'package:kadr/models/diary_book.dart';
import 'package:kadr/models/library_entry.dart';
import 'package:kadr/models/social.dart';
import 'package:kadr/screens/diary/emotion_screen.dart';
import 'package:kadr/screens/diary/people_screen.dart';
import 'package:kadr/screens/diary/icon_picker_screen.dart';
import 'package:kadr/screens/diary/places_screen.dart';
import 'package:kadr/screens/viewing/viewing_host.dart';
import 'package:kadr/screens/viewing/viewing_sheet.dart';
import 'package:kadr/services/app_prefs.dart';
import 'package:kadr/services/movie_repository.dart';
import 'package:kadr/services/social/social_controller.dart';
import 'package:kadr/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _out = 'build/preview';
const _emojiFont = '/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf';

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
  await load('Emoji', _emojiFont);
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root != null) {
    await load(
      'MaterialIcons',
      '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    );
  }
}

SocialUser _user(String id, String name) => SocialUser(
  id: id,
  displayName: name,
  avatarVer: 0,
  bannerVer: 0,
  friendCode: id,
);

String _library() => jsonEncode({
  'movies': [
    LibraryMovie(
      uuid: 'm1',
      title: 'Arcane',
      ruTitle: 'Аркейн',
      status: LibraryStatus.watched,
      viewings: [
        Viewing(id: 'v1', date: DateTime(2024, 11, 23), score: 8.8),
        Viewing(
          id: 'v2',
          date: DateTime(2026, 11, 14, 21, 40),
          score: 9.4,
          diary: DiaryEntry(
            moods: ['🔥', '🥹', '😭'],
            personIds: ['n:федя', 'n:мама'],
            place: 'p1',
            note: 'Смотрели всей семьёй, финал добил',
          ),
        ),
        Viewing(
          id: 'v3',
          date: DateTime(2026, 10, 1),
          diary: DiaryEntry(
            moods: ['😂', '🤔'],
            personIds: ['n:саня'],
            place: 'home',
          ),
        ),
      ],
    ).toJson(),
  ],
  'diary': DiaryBook(
    people: [
      DiaryPerson(id: 'n:федя', name: 'Федя', color: 0, friendId: 'u1'),
      DiaryPerson(id: 'n:мама', name: 'Мама', color: 1),
      DiaryPerson(id: 'n:саня', name: 'Саня', color: 3),
      DiaryPerson(id: 'n:лиза', name: 'Лиза', color: 2),
      DiaryPerson(id: 'n:папа', name: 'Папа', color: 4),
    ],
    places: [DiaryPlace(id: 'p1', name: 'Дача', icon: 'cottage')],
    moods: [DiaryMood(emoji: '🫠', label: 'Растаял')],
  ).toJson(),
});

late bool _light;

ThemeData _theme() {
  final t = _light
      ? AppTheme.light(AppTheme.defaultSeed)
      : AppTheme.dark(AppTheme.defaultSeed);
  return t.copyWith(
    textTheme: t.textTheme.apply(fontFamilyFallback: const ['Emoji']),
  );
}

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
        theme: _theme(),
        home: screen,
      ),
    ),
  );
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
      '$_out/diary_${name}_${_light ? 'light' : 'dark'}.png',
    ).writeAsBytes(data!.buffer.asUint8List());
  });
  await tester.pumpWidget(const SizedBox());
  await tester.pumpAndSettle();
}

Widget _opener(Future<void> Function(BuildContext) open) => Builder(
  builder: (context) => Scaffold(
    body: Align(
      alignment: Alignment.topCenter,
      child: FilledButton(
        onPressed: () => open(context),
        child: const Text('open'),
      ),
    ),
  ),
);

Future<void> _all(WidgetTester tester) async {
  final repo = MovieRepository.instance;
  final host = MovieViewingHost('m1', repo: repo);
  Future<void> tapOpen() => tester.tap(find.text('open'));

  await _shoot(
    tester,
    '01_sheet',
    _opener((c) => showViewingSheet(c, host, viewId: 'v2', openDiary: true)),
    height: 1200,
    act: tapOpen,
  );
  await _shoot(
    tester,
    '02_emotions',
    const EmotionScreen(selected: ['🔥', '🥹', '😭']),
  );
  await _shoot(
    tester,
    '03_emotions_search',
    const EmotionScreen(selected: ['🔥']),
    act: () => tester.enterText(find.byType(TextField), 'стр'),
  );
  await _shoot(
    tester,
    '04_people',
    const PeopleScreen(selected: {'n:федя', 'n:мама'}),
  );
  await _shoot(tester, '05_person_new', const PersonEditScreen(name: 'Лиза'));
  await _shoot(tester, '06_places', const PlacesScreen());
  await _shoot(tester, '07_place_new', const PlaceEditScreen());
  await _shoot(tester, '08_icons', const IconPickerScreen(selected: 'home'));
  await _shoot(
    tester,
    '09_icons_search',
    const IconPickerScreen(),
    act: () => tester.enterText(find.byType(TextField), 'кафе'),
  );
}

void main() {
  testWidgets('рендер дневника', (tester) async {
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
      AppPrefs.instance.diaryEnabled = true;
      await MovieRepository.instance.restoreBackup(_library(), merge: false);
    });
    SocialController.instance.debugSetSession(
      _user('me', 'Я'),
      friends: FriendsData(
        friends: [
          FriendEntry(user: _user('u1', 'Федя')),
          FriendEntry(user: _user('u2', 'Лиза К.')),
          FriendEntry(user: _user('u3', 'Андрей')),
        ],
      ),
    );
    for (final light in [false, true]) {
      _light = light;
      await _all(tester);
    }
  });
}
