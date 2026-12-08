import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../config/api_config.dart';

/// OAuth-токен Trakt (хранится локально, обновляется напрямую на auth.trakt.tv).
class TraktToken {
  final String accessToken;
  final String refreshToken;
  final int createdAt; // unix-секунды
  final int expiresIn; // секунды

  /// Ключ приложения, которым выдан токен. Токен чужого ключа Trakt не
  /// примет, поэтому при смене ключа его надо выпустить заново.
  final String clientId;

  const TraktToken({
    required this.accessToken,
    required this.refreshToken,
    required this.createdAt,
    required this.expiresIn,
    required this.clientId,
  });

  /// Пора обновлять (за час до истечения; живёт токен 7 дней).
  bool get needsRefresh =>
      DateTime.now().millisecondsSinceEpoch ~/ 1000 >
      createdAt + expiresIn - 3600;

  Map<String, dynamic> toJson() => {
        'a': accessToken,
        'r': refreshToken,
        'c': createdAt,
        'e': expiresIn,
        'k': clientId,
      };

  /// Понимает и локальный формат ('a'/'r'/…), и ответ Trakt (access_token/…).
  /// У токенов версий до 0.33 ключа 'k' нет: они выданы удалённой
  /// регистрацией, и пустой [clientId] отправляет их на повторный вход.
  factory TraktToken.fromJson(Map<String, dynamic> j, {String? clientId}) =>
      TraktToken(
        accessToken: (j['a'] ?? j['access_token'] ?? '') as String,
        refreshToken: (j['r'] ?? j['refresh_token'] ?? '') as String,
        createdAt: (j['c'] as num?)?.toInt() ??
            (j['created_at'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch ~/ 1000,
        expiresIn: (j['e'] as num?)?.toInt() ??
            (j['expires_in'] as num?)?.toInt() ??
            604800,
        clientId: clientId ?? (j['k'] as String?) ?? '',
      );
}

class TraktDeviceCode {
  final String deviceCode;
  final String userCode;
  final String verificationUrl;
  final int interval;
  final int expiresIn;
  const TraktDeviceCode({
    required this.deviceCode,
    required this.userCode,
    required this.verificationUrl,
    required this.interval,
    required this.expiresIn,
  });
}

/// Почему Trakt не ответил делом. От этого зависит, что сказать человеку.
enum TraktFailure {
  /// Нет сети или Trakt не ответил вовремя.
  network,

  /// Trakt не принял токен человека: нужен повторный вход.
  unauthorized,

  /// Trakt не принял ключ самого Kadr (регистрация удалена или не одобрена).
  appRejected,

  /// 420: исчерпан лимит бесплатного аккаунта (например, 250 в «буду смотреть»).
  accountLimit,

  /// Остальное: 5xx, лимиты, неожиданный ответ.
  server,
}

class TraktException implements Exception {
  final TraktFailure failure;
  final int? status;
  const TraktException(this.failure, [this.status]);

  @override
  String toString() => 'TraktException($failure, $status)';
}

enum TraktPollStatus {
  pending,
  ok,
  slowDown,
  expired,
  denied,

  /// Сбой сети во время ожидания: опрос продолжается до конца срока кода.
  offline,

  /// Trakt не принял ключ Kadr.
  rejected,
  error,
}

class TraktPollResult {
  final TraktPollStatus status;
  final TraktToken? token;
  const TraktPollResult(this.status, [this.token]);
}

/// Фильм из Trakt (для загрузки в Kadr).
typedef TraktMovie = ({int tmdb, String title, int? year, DateTime? at});

/// Низкоуровневый клиент Trakt. Секрета нет: вход по коду устройства Trakt
/// с ноября 2026 принимает без client_secret. Ключ и адрес возврата задаёт
/// [TraktController] из ответа воркера.
class TraktService {
  /// Действующий client_id.
  static String clientId = ApiConfig.traktClientId;

  /// redirect_uri из настроек приложения на Trakt; нужен при обновлении токена.
  static String redirectUri = 'urn:ietf:wg:oauth:2.0:oob';

  static Map<String, String> get _pubHeaders => {
        'Content-Type': 'application/json',
        'trakt-api-version': '2',
        'trakt-api-key': clientId,
      };

  static Map<String, String> _apiHeaders(String token) =>
      {..._pubHeaders, 'Authorization': 'Bearer $token'};

  // ---- общий разбор ответов ----

  /// Запрос с переводом сетевых сбоев в [TraktFailure.network].
  static Future<http.Response> _send(
      Future<http.Response> Function() call, Duration timeout) async {
    try {
      return await call().timeout(timeout);
    } on TimeoutException {
      throw const TraktException(TraktFailure.network);
    } on SocketException {
      throw const TraktException(TraktFailure.network);
    } on http.ClientException {
      throw const TraktException(TraktFailure.network);
    }
  }

  /// Неуспешный ответ → причина. 401 с invalid_client и 403 значат, что Trakt
  /// не знает или не пускает сам Kadr; прочий 401 — что умер токен человека.
  static TraktException failureOf(http.Response r) {
    if (r.statusCode == 401) {
      return TraktException(
          r.body.contains('invalid_client')
              ? TraktFailure.appRejected
              : TraktFailure.unauthorized,
          401);
    }
    if (r.statusCode == 403) {
      return const TraktException(TraktFailure.appRejected, 403);
    }
    if (r.statusCode == 420) {
      return const TraktException(TraktFailure.accountLimit, 420);
    }
    return TraktException(TraktFailure.server, r.statusCode);
  }

  static Object? _decode(http.Response r) {
    try {
      return jsonDecode(r.body);
    } on FormatException {
      throw TraktException(TraktFailure.server, r.statusCode);
    }
  }

  // ---- ключ приложения ----

  /// Действующий client_id и redirect_uri с воркера. null — сервер недоступен
  /// или ответил не то; тогда остаётся ключ из кэша.
  static Future<({String clientId, String redirectUri})?> fetchConfig() async {
    try {
      final r = await http
          .get(Uri.parse('${ApiConfig.socialBase}/trakt/config'))
          .timeout(const Duration(seconds: 8));
      if (r.statusCode != 200) return null;
      final j = jsonDecode(r.body) as Map<String, dynamic>;
      final id = j['client_id'] as String?;
      if (id == null || id.isEmpty) return null;
      return (
        clientId: id,
        redirectUri: (j['redirect_uri'] as String?) ?? redirectUri,
      );
    } catch (_) {
      return null;
    }
  }

  // ---- OAuth (вход по коду устройства) ----

  /// Шаг 1: получить код для показа человеку.
  static Future<TraktDeviceCode> deviceCode() async {
    final r = await _send(
        () => http.post(
            Uri.parse('${ApiConfig.traktAuthBase}/oauth/device/code'),
            headers: _pubHeaders,
            body: jsonEncode({'client_id': clientId})),
        const Duration(seconds: 12));
    if (r.statusCode != 200) throw failureOf(r);
    final j = _decode(r);
    if (j is! Map) throw TraktException(TraktFailure.server, r.statusCode);
    return TraktDeviceCode(
      deviceCode: j['device_code'] as String,
      userCode: j['user_code'] as String,
      verificationUrl:
          j['verification_url'] as String? ?? 'https://auth.trakt.tv/activate',
      interval: (j['interval'] as num?)?.toInt() ?? 5,
      expiresIn: (j['expires_in'] as num?)?.toInt() ?? 600,
    );
  }

  /// Шаг 2: опрос токена.
  static Future<TraktPollResult> pollToken(String deviceCode) async {
    final http.Response r;
    try {
      r = await _send(
          () => http.post(
              Uri.parse('${ApiConfig.traktAuthBase}/oauth/device/token'),
              headers: _pubHeaders,
              body: jsonEncode({'code': deviceCode, 'client_id': clientId})),
          const Duration(seconds: 12));
    } on TraktException {
      return const TraktPollResult(TraktPollStatus.offline);
    }
    switch (r.statusCode) {
      case 200:
        final j = _decode(r);
        if (j is! Map<String, dynamic>) {
          return const TraktPollResult(TraktPollStatus.error);
        }
        return TraktPollResult(
            TraktPollStatus.ok, TraktToken.fromJson(j, clientId: clientId));
      case 400:
        return const TraktPollResult(TraktPollStatus.pending);
      case 429:
        return const TraktPollResult(TraktPollStatus.slowDown);
      case 418:
        return const TraktPollResult(TraktPollStatus.denied);
      case 404:
      case 409:
      case 410:
        return const TraktPollResult(TraktPollStatus.expired);
      case 401:
      case 403:
        return failureOf(r).failure == TraktFailure.appRejected
            ? const TraktPollResult(TraktPollStatus.rejected)
            : const TraktPollResult(TraktPollStatus.error);
      default:
        return const TraktPollResult(TraktPollStatus.error);
    }
  }

  /// Обновление токена. Refresh-токен одноразовый: новый надо сохранить
  /// сразу. Только invalid_grant значит, что сессии больше нет; прочий 400
  /// (например, разошёлся redirect_uri) — наша ошибка, и человека из Trakt
  /// из-за неё не выкидываем.
  static Future<TraktToken> refresh(String refreshToken) async {
    final r = await _send(
        () => http.post(Uri.parse('${ApiConfig.traktAuthBase}/oauth/token'),
            headers: _pubHeaders,
            body: jsonEncode({
              'refresh_token': refreshToken,
              'client_id': clientId,
              'redirect_uri': redirectUri,
              'grant_type': 'refresh_token',
            })),
        const Duration(seconds: 12));
    if (r.statusCode == 200) {
      final j = _decode(r);
      if (j is Map<String, dynamic>) {
        return TraktToken.fromJson(j, clientId: clientId);
      }
      throw TraktException(TraktFailure.server, r.statusCode);
    }
    if (r.statusCode == 400) {
      throw TraktException(
          r.body.contains('invalid_grant')
              ? TraktFailure.unauthorized
              : TraktFailure.server,
          400);
    }
    throw failureOf(r);
  }

  /// Отзыв токена при отключении. Ошибки не важны: локально токен уйдёт всё равно.
  static Future<void> revoke(String accessToken) async {
    try {
      await http
          .post(Uri.parse('${ApiConfig.traktAuthBase}/oauth/revoke'),
              headers: _pubHeaders,
              body: jsonEncode({'token': accessToken, 'client_id': clientId}))
          .timeout(const Duration(seconds: 6));
    } catch (_) {}
  }

  // ---- Чтение (для загрузки в Kadr) ----

  static TraktMovie? _parseMovie(Object? e, {String? atKey}) {
    if (e is! Map) return null;
    final m = e['movie'] as Map?;
    if (m == null) return null;
    final tmdb = ((m['ids'] as Map?)?['tmdb'] as num?)?.toInt();
    if (tmdb == null) return null;
    return (
      tmdb: tmdb,
      title: (m['title'] as String?) ?? '',
      year: (m['year'] as num?)?.toInt(),
      at: atKey == null ? null : DateTime.tryParse((e[atKey] as String?) ?? ''),
    );
  }

  static Future<List<Object?>> _getList(String token, String path) async {
    final r = await _send(
        () => http.get(Uri.parse('${ApiConfig.traktBase}$path'),
            headers: _apiHeaders(token)),
        const Duration(seconds: 25));
    if (r.statusCode != 200) throw failureOf(r);
    final j = _decode(r);
    if (j is! List) throw TraktException(TraktFailure.server, r.statusCode);
    return j;
  }

  static Future<List<TraktMovie>> _getMovies(
          String token, String path, String? atKey) async =>
      [for (final e in await _getList(token, path)) ?_parseMovie(e, atKey: atKey)];

  static Future<List<TraktMovie>> watchedMovies(String token) =>
      _getMovies(token, '/sync/watched/movies', 'last_watched_at');

  static Future<List<TraktMovie>> watchlistMovies(String token) =>
      _getMovies(token, '/sync/watchlist/movies', 'listed_at');

  /// Оценки фильмов из Trakt: tmdbId → балл 1..10.
  static Future<Map<int, int>> ratedMovies(String token) async {
    final out = <int, int>{};
    for (final e in await _getList(token, '/sync/ratings/movies')) {
      if (e is! Map) continue;
      final tmdb = ((e['movie'] as Map?)?['ids'] as Map?)?['tmdb'] as num?;
      final rating = e['rating'] as num?;
      if (tmdb != null && rating != null) out[tmdb.toInt()] = rating.toInt();
    }
    return out;
  }

  // ---- Запись (Kadr → Trakt), добавление; батчами ----

  static Future<void> _post(String token, String path, Object body) async {
    final r = await _send(
        () => http.post(Uri.parse('${ApiConfig.traktBase}$path'),
            headers: _apiHeaders(token), body: jsonEncode(body)),
        const Duration(seconds: 30));
    if (r.statusCode < 200 || r.statusCode >= 300) throw failureOf(r);
  }

  static Iterable<List<T>> _chunks<T>(List<T> list, int size) sync* {
    for (var i = 0; i < list.length; i += size) {
      yield list.sublist(i, i + size > list.length ? list.length : i + size);
    }
  }

  /// Добавить в историю просмотров Trakt (не удаляет ничего).
  static Future<void> addHistory(
      String token, List<({int tmdb, DateTime? at})> movies) async {
    for (final part in _chunks(movies, 1000)) {
      await _post(token, '/sync/history', {
        'movies': [
          for (final m in part)
            {
              if (m.at != null) 'watched_at': m.at!.toUtc().toIso8601String(),
              'ids': {'tmdb': m.tmdb}
            }
        ]
      });
    }
  }

  static Future<void> addWatchlist(String token, List<int> tmdbIds) async {
    for (final part in _chunks(tmdbIds, 1000)) {
      await _post(token, '/sync/watchlist', {
        'movies': [
          for (final id in part)
            {
              'ids': {'tmdb': id}
            }
        ]
      });
    }
  }

  static Future<void> addRatings(
      String token, List<({int tmdb, int rating})> movies) async {
    for (final part in _chunks(movies, 1000)) {
      await _post(token, '/sync/ratings', {
        'movies': [
          for (final m in part)
            {
              'rating': m.rating,
              'ids': {'tmdb': m.tmdb}
            }
        ]
      });
    }
  }
}
