import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'l10n/locale_controller.dart';
import 'services/api_keys.dart';
import 'services/app_icon_service.dart';
import 'services/app_prefs.dart';
import 'services/auto_backup_service.dart';
import 'services/cloud/cloud_sync.dart';
import 'services/episode_cache.dart';
import 'services/movie_repository.dart';
import 'services/movie_source.dart';
import 'services/poster_store.dart';
import 'services/scrobble_service.dart';
import 'services/social/social_controller.dart';
import 'services/sync/webdav_service.dart';
import 'services/store.dart';
import 'theme/app_theme.dart';
import 'theme/theme_controller.dart';
import 'screens/home_shell.dart';
import 'screens/onboarding_screen.dart';
import 'screens/tmdb_key_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ThemeController.instance.load();
  await LocaleController.instance.load();
  await SourceController.instance.load();
  await ApiKeys.load(); // персональные API-ключи (TMDB/kinopoisk)
  await AppPrefs.instance.load();
  await AppIconService.instance.load(); // какая колеровка иконки включена
  await PosterStore.instance.init(); // папка локальных постеров (для displayPoster)
  await EpisodeCache.instance.load(); // кадры и названия серий для ленты
  await MovieRepository.instance.load();
  await AutoBackupService.instance.load();
  await ScrobbleService.instance.load();
  // Соц-слой: восстановить сессию и синхронизировать профиль/друзей в фоне
  // (не блокируем старт — экраны слушают контроллер и обновятся сами).
  await CloudSync.instance.load();
  // Облако ходит со входом соц-слоя: круг и живое соединение — после сессии.
  SocialController.instance.load().then((_) {
    CloudSync.instance.syncNow();
    CloudSync.instance.connectLive();
  });
  await _forgetTrakt();
  // Автобекап по расписанию — при запуске (и при возврате в приложение ниже).
  AutoBackupService.instance.maybePeriodic();
  // Сбрасываем отложенную запись библиотеки на диск при уходе в фон, чтобы не
  // потерять последние изменения, если систему решит выгрузить процесс.
  WidgetsBinding.instance.addObserver(_LifecycleFlusher());
  final onboarded = await Store.instance.getBool('onboardingDone');
  runApp(KadrApp(onboarded: onboarded));
}

/// Синхронизация с Trakt убрана в 0.33.0. Токен прежних версий больше не
/// нужен, а хранить чужой ключ доступа без дела незачем: стираем его.
Future<void> _forgetTrakt() async {
  for (final key in const [
    'trakt.token',
    'trakt.syncRatings',
    'trakt.clientId',
    'trakt.redirectUri',
  ]) {
    await Store.instance.remove(key);
  }
}

/// Наблюдатель жизненного цикла: при сворачивании приложения принудительно
/// сохраняет библиотеку (см. [MovieRepository.flush]).
class _LifecycleFlusher extends WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      MovieRepository.instance.flush();
      // При сворачивании — заливаем изменения сессии на WebDAV (если настроен)
      // и публикуем публичную проекцию для друзей (если вошёл).
      WebdavService.instance.syncSilently();
      SocialController.instance.publishSilently();
      // Облако: отправить последнее и закрыть живое соединение до возврата.
      CloudSync.instance.syncNow();
      CloudSync.instance.disconnectLive();
    } else if (state == AppLifecycleState.resumed) {
      CloudSync.instance.syncNow();
      CloudSync.instance.connectLive();
      AutoBackupService.instance.maybePeriodic();
      // При возврате — подтягиваем изменения с других устройств и друзей.
      WebdavService.instance.syncSilently();
      SocialController.instance.refreshFriends();
      // Забрать скроббы из очереди Plex/Jellyfin и отметить локально.
      ScrobbleService.instance.drainSilently();
    }
  }
}

/// Корень приложения. Слушает контроллеры темы и языка — при смене цвета,
/// режима или языка всё дерево перестраивается на лету.
class KadrApp extends StatelessWidget {
  final bool onboarded;
  const KadrApp({super.key, this.onboarded = true});

  @override
  Widget build(BuildContext context) {
    final theme = ThemeController.instance;
    final locale = LocaleController.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([theme, locale, AppPrefs.instance]),
      builder: (context, _) {
        return DynamicColorBuilder(
          builder: (lightDynamic, darkDynamic) {
            final ThemeData lightTheme;
            final ThemeData darkTheme;
            if (theme.useDynamicColor &&
                lightDynamic != null &&
                darkDynamic != null) {
              // Схема из плагина dynamic_color приходит без новых M3-тонов
              // surfaceContainer* — карточки сливаются с фоном («пропадают
              // блоки»). Поэтому строим ПОЛНУЮ схему из wallpaper-цвета.
              lightTheme = AppTheme.light(lightDynamic.primary,
                  vibrant: theme.vibrantScheme);
              darkTheme = AppTheme.dark(darkDynamic.primary,
                  amoled: theme.amoled, vibrant: theme.vibrantScheme);
            } else {
              lightTheme =
                  AppTheme.light(theme.seedColor, vibrant: theme.vibrantScheme);
              darkTheme = AppTheme.dark(theme.seedColor,
                  amoled: theme.amoled, vibrant: theme.vibrantScheme);
            }
            return MaterialApp(
              title: 'Kadr',
              debugShowCheckedModeBanner: false,
              theme: lightTheme,
              darkTheme: darkTheme,
              themeMode: theme.themeMode,
              locale: locale.locale,
              supportedLocales: LocaleController.supported,
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              navigatorObservers: [appRouteObserver],
              // Без TMDB-токена приложение почти не работает → сначала экран
              // ввода своего ключа (после онбординга).
              home: !onboarded
                  ? const OnboardingScreen()
                  : (ApiKeys.canEnter
                      ? const HomeShell()
                      : const TmdbKeyScreen(gate: true)),
            );
          },
        );
      },
    );
  }
}
