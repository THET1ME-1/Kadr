/// Адреса внешних API и КОМПИЛЯЦИОННЫЙ fallback ключей.
///
/// ВАЖНО: в публичной сборке ключи ПУСТЫЕ — их вводит сам пользователь (см.
/// [ApiKeys]/`TmdbKeyScreen`), потому что API-ключи персональные. Для своей
/// сборки можно вшить: `--dart-define=TMDB_TOKEN=... --dart-define=KINOPOISK_KEY=...`.
class ApiConfig {
  /// Ключ kinopoisk.dev из окружения сборки (пусто → берётся введённый в приложении).
  static const String kinopoiskKeyEnv = String.fromEnvironment(
    'KINOPOISK_KEY',
    defaultValue: '',
  );

  static const String kinopoiskBase = 'https://api.poiskkino.dev';

  /// TMDB v4 read-access token из окружения сборки (пусто → вводит пользователь).
  static const String tmdbTokenEnv = String.fromEnvironment(
    'TMDB_TOKEN',
    defaultValue: '',
  );

  static const String tmdbBase = 'https://api.themoviedb.org/3';
  static const String tmdbImageBase = 'https://image.tmdb.org/t/p/w342';
  static const String tmdbBackdropBase = 'https://image.tmdb.org/t/p/w780';
  static const String tmdbProfileBase = 'https://image.tmdb.org/t/p/w185';

  /// Крупное фото персоны — для шапки экрана актёра (w185 там мылит).
  static const String tmdbProfileLargeBase = 'https://image.tmdb.org/t/p/h632';

  /// Бэкенд соц-слоя (профили/друзья/публичная проекция) — Cloudflare Worker.
  /// Переопределить: `--dart-define=SOCIAL_BASE=...`.
  static const String socialBase = String.fromEnvironment(
    'SOCIAL_BASE',
    defaultValue: 'https://kadr-social.badzoff.workers.dev',
  );

  // -------------------------------- Trakt --------------------------------
  static const String traktBase = 'https://api.trakt.tv';

  /// С ноября 2026 весь вход Trakt (код устройства, токен, обновление,
  /// отзыв) живёт на отдельном адресе, остальное API осталось на api.
  static const String traktAuthBase = 'https://auth.trakt.tv';

  /// Trakt client_id — НЕ секретный (виден в каждом запросе). Действующий
  /// приходит с воркера (`$socialBase/trakt/config`) и кэшируется: Trakt
  /// удаляет регистрации после 30 дней тишины и выдаёт боевой ключ отдельно
  /// от тестового, поэтому смена ключа не должна требовать нового APK.
  /// Здесь только запас на первый запуск без сети.
  static const String traktClientId = String.fromEnvironment(
    'TRAKT_CLIENT_ID',
    defaultValue:
        '1fffef4018ee6291d28d2da754e83e832d662f4f98a7e583881544478334fafb',
  );
}
