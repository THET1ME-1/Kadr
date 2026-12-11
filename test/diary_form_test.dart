import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadr/l10n/locale_controller.dart';
import 'package:kadr/models/diary_book.dart';
import 'package:kadr/models/library_entry.dart';
import 'package:kadr/models/social.dart';
import 'package:kadr/screens/diary/emotion_screen.dart';
import 'package:kadr/screens/diary/icon_picker_screen.dart';
import 'package:kadr/utils/diary_catalog.dart';
import 'package:kadr/screens/diary/people_screen.dart';
import 'package:kadr/screens/diary/places_screen.dart';
import 'package:kadr/services/movie_repository.dart';
import 'package:kadr/services/social/social_controller.dart';
import 'package:kadr/theme/app_theme.dart';
import 'package:kadr/widgets/viewing/diary_form.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Блок дневника в окне просмотра: строки людей, мест и эмоций пишут
/// запись так, чтобы её поняли и справочник, и старые версии.
void main() {
  SocialUser user(String id, String name) => SocialUser(
    id: id,
    displayName: name,
    avatarVer: 0,
    bannerVer: 0,
    friendCode: id,
  );

  Future<List<DiaryEntry>> open(
    WidgetTester tester,
    DiaryEntry? initial, {
    Widget? screen,
    double width = 420,
    String lang = 'ru',
  }) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = Size(width, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      paths,
      (_) async => throw PlatformException(code: 'no-dir'),
    );
    await tester.runAsync(() async {
      await LocaleController.instance.setCode(lang);
      await MovieRepository.instance.restoreBackup(
        jsonEncode({
          'movies': [
            LibraryMovie(
              uuid: 'm0',
              title: 'x',
              status: LibraryStatus.watched,
            ).toJson(),
          ],
          'diary': DiaryBook(
            people: [DiaryPerson(id: 'n:мама', name: 'Мама', color: 1)],
            places: [DiaryPlace(id: 'p1', name: 'Дача', icon: 'cottage')],
          ).toJson(),
        }),
        merge: false,
      );
    });
    SocialController.instance.debugSetSession(
      user('me', 'Я'),
      friends: FriendsData(friends: [FriendEntry(user: user('u2', 'Лиза К.'))]),
    );
    addTearDown(() => SocialController.instance.debugSetSession(null));
    final out = <DiaryEntry>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(AppTheme.defaultSeed),
        home:
            screen ??
            Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: DiaryForm(
                  initial: initial,
                  photoKey: 't',
                  onChanged: out.add,
                ),
              ),
            ),
      ),
    );
    await tester.pumpAndSettle();
    return out;
  }

  testWidgets('друг из строки становится человеком справочника', (
    tester,
  ) async {
    final out = await open(tester, null);
    await tester.tap(find.text('Лиза К.'));
    await tester.pumpAndSettle();
    final d = out.last;
    expect(d.personIds, [personIdFromFriend('u2')]);
    expect(d.friendIds, ['u2']);
    expect(d.withWhom, 'Лиза К.');
    final p = MovieRepository.instance.diaryBook.person(
      personIdFromFriend('u2'),
    );
    expect(p?.friendId, 'u2');
  });

  testWidgets('свои места и эмоции пишутся в запись, выбранное стоит первым', (
    tester,
  ) async {
    final out = await open(
      tester,
      DiaryEntry(moods: ['🫣'], personIds: ['n:мама'], place: 'p1'),
    );
    // Выбранная эмоция и место первыми в своих строках.
    expect(find.text('Нервы'), findsOneWidget);
    expect(find.text('Дача'), findsOneWidget);
    await tester.tap(find.text('Дом'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Смешно'));
    await tester.pumpAndSettle();
    final d = out.last;
    expect(d.place, 'home');
    expect(d.moods, ['🫣', '😂']);
    expect(d.personIds, ['n:мама']);
    expect(d.withWhom, 'Мама');
    expect(diarySummary(d), '🫣 😂 · Дом · Мама');
  });

  // Экраны дневника на узком телефоне во всех языках: длинные немецкие и
  // французские подписи не должны выталкивать ряды за край.
  final screens = <String, Widget>{
    'эмоции': const EmotionScreen(selected: ['🔥', '🥹']),
    'своя эмоция': const MoodEditScreen(label: 'Растаял'),
    'люди': const PeopleScreen(selected: {'n:мама'}),
    'человек': const PersonEditScreen(name: 'Лиза'),
    'места': const PlacesScreen(),
    'место': const PlaceEditScreen(),
    'значки': const IconPickerScreen(selected: 'home'),
  };
  for (final lang in LocaleController.languages.map((l) => l.code)) {
    testWidgets('320 dp без переполнений: блок и экраны, $lang', (
      tester,
    ) async {
      await open(
        tester,
        DiaryEntry(moods: ['🔥'], place: 'p1'),
        width: 320,
        lang: lang,
      );
      expect(tester.takeException(), isNull, reason: 'блок дневника');
      for (final e in screens.entries) {
        await open(tester, null, screen: e.value, width: 320, lang: lang);
        expect(tester.takeException(), isNull, reason: e.key);
      }
    });
  }

  testWidgets('новое место: поиск открывает все значки, «дача» находит домик', (
    tester,
  ) async {
    await open(tester, null, screen: const PlaceEditScreen());
    await tester.tap(find.bySemanticsLabel('Найти значок'));
    await tester.pumpAndSettle();
    expect(find.text('Для мест'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'дача');
    await tester.pumpAndSettle();
    expect(find.textContaining('Нашлось'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('cottage'));
    await tester.pumpAndSettle();
    // Вернулись в форму, выбранный значок крупно сверху.
    expect(find.text('Новое место'), findsWidgets);
    final hero = tester.widget<Icon>(
      find.byIcon(kMaterialIcons['cottage']!).first,
    );
    expect(hero.icon, kMaterialIcons['cottage']);
  });
}
