import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../movie_repository.dart';
import '../store.dart';
import '../tmdb_service.dart';
import 'trakt_service.dart';

enum TraktState { idle, waitingForUser, connected, syncing }

/// Управление интеграцией с Trakt: вход (device flow), синхронизация фильмов
/// (Kadr — источник правды: только добавляем/заполняем, ничего не удаляем и не
/// перезаписываем оценки) и отключение.
class TraktController extends ChangeNotifier {
  TraktController._();
  static final TraktController instance = TraktController._();

  TraktToken? _token;
  TraktDeviceCode? deviceCode; // активный код входа (показывается в UI)
  TraktState state = TraktState.idle;

  /// Ключ строки статуса (для локализованного сообщения в UI) или null.
  String? statusKey;
  int lastPushed = 0;
  int lastPulled = 0;

  /// Синхронизировать оценки (Kadr → Trakt, и заполнять пустые из Trakt).
  bool syncRatings = true;

  bool get connected => _token != null;
  bool get busy => state == TraktState.syncing;

  /// Сброс синглтона между тестами.
  @visibleForTesting
  void debugReset() {
    _token = null;
    _refreshing = null;
    _configLoading = null;
    deviceCode = null;
    state = TraktState.idle;
    statusKey = null;
    lastPushed = 0;
    lastPulled = 0;
  }

  Future<void> load() async {
    final cachedId = await Store.instance.getString('trakt.clientId');
    if (cachedId != null && cachedId.isNotEmpty) {
      TraktService.clientId = cachedId;
    }
    final cachedUri = await Store.instance.getString('trakt.redirectUri');
    if (cachedUri != null && cachedUri.isNotEmpty) {
      TraktService.redirectUri = cachedUri;
    }
    final raw = await Store.instance.getString('trakt.token');
    if (raw != null && raw.isNotEmpty) {
      try {
        _token = TraktToken.fromJson(jsonDecode(raw) as Map<String, dynamic>);
        state = TraktState.connected;
      } catch (_) {}
    }
    await _dropForeignToken();
    syncRatings = await Store.instance.getBool('trakt.syncRatings', def: true);
    // Свежий ключ с сервера — без ожидания, запуск приложения не держит.
    unawaited(refreshConfig());
  }

  /// Токен, выданный другим ключом, Trakt не примет: просим войти заново.
  /// Сюда попадают и все токены версий до 0.33 (их регистрацию Trakt удалил).
  Future<void> _dropForeignToken() async {
    final t = _token;
    if (t == null || t.clientId == TraktService.clientId) return;
    await _saveToken(null);
    state = TraktState.idle;
    statusKey = 'trakt_reconnect';
  }

  /// Запрос ключа в полёте: запуск и «Подключить» не тянут его дважды.
  Future<void>? _configLoading;

  /// Берёт действующий client_id с воркера и кэширует его.
  Future<void> refreshConfig() =>
      _configLoading ??= _loadConfig().whenComplete(() => _configLoading = null);

  Future<void> _loadConfig() async {
    final cfg = await TraktService.fetchConfig();
    if (cfg == null) return;
    TraktService.clientId = cfg.clientId;
    TraktService.redirectUri = cfg.redirectUri;
    await Store.instance.setString('trakt.clientId', cfg.clientId);
    await Store.instance.setString('trakt.redirectUri', cfg.redirectUri);
    if (state == TraktState.syncing) return; // токен уйдёт на первом же отказе
    final had = connected;
    await _dropForeignToken();
    if (had != connected) notifyListeners();
  }

  Future<void> _saveToken(TraktToken? t) async {
    _token = t;
    await Store.instance
        .setString('trakt.token', t == null ? '' : jsonEncode(t.toJson()));
  }

  /// Обновление в полёте. Refresh-токен одноразовый: два обновления разом
  /// погубили бы сессию, поэтому второй вызов ждёт первого.
  Future<TraktToken>? _refreshing;

  /// Валидный access-токен (обновляет при необходимости).
  Future<String> _access() async {
    var t = _token;
    if (t == null) throw const TraktException(TraktFailure.unauthorized);
    if (t.needsRefresh) {
      final pending = _refreshing ??= TraktService.refresh(t.refreshToken);
      try {
        t = await pending;
        if (!identical(_token, t)) await _saveToken(t);
      } finally {
        _refreshing = null;
      }
    }
    return t.accessToken;
  }

  /// Ключ строки для человека по причине сбоя.
  static String failureKey(TraktFailure f) => switch (f) {
        TraktFailure.network => 'trakt_error_network',
        TraktFailure.unauthorized => 'trakt_reconnect',
        TraktFailure.appRejected => 'trakt_error_app',
        TraktFailure.accountLimit => 'trakt_limit',
        TraktFailure.server => 'trakt_error_server',
      };

  /// Сбой синка: умерший токен снимается, остальное просто называется.
  Future<void> _fail(TraktException e) async {
    if (e.failure == TraktFailure.unauthorized) {
      await _saveToken(null);
      state = TraktState.idle;
    } else {
      state = connected ? TraktState.connected : TraktState.idle;
    }
    statusKey = failureKey(e.failure);
    notifyListeners();
  }

  // -------------------------------- вход --------------------------------

  bool _cancelLogin = false;

  /// Запускает device-вход: получает код (для показа), крутит опрос токена.
  Future<void> connect() async {
    _cancelLogin = false;
    statusKey = null;
    notifyListeners();
    await refreshConfig();
    final TraktDeviceCode code;
    try {
      code = await TraktService.deviceCode();
    } on TraktException catch (e) {
      statusKey = failureKey(e.failure);
      notifyListeners();
      return;
    }
    if (_cancelLogin) return;
    deviceCode = code;
    state = TraktState.waitingForUser;
    notifyListeners();

    var interval = code.interval;
    final deadline = DateTime.now().add(Duration(seconds: code.expiresIn));
    while (!_cancelLogin && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(Duration(seconds: interval));
      if (_cancelLogin) break;
      final res = await TraktService.pollToken(code.deviceCode);
      switch (res.status) {
        case TraktPollStatus.ok:
          await _saveToken(res.token);
          deviceCode = null;
          state = TraktState.connected;
          statusKey = null;
          notifyListeners();
          return;
        case TraktPollStatus.pending:
        case TraktPollStatus.offline:
          break;
        case TraktPollStatus.slowDown:
          interval += 1;
          break;
        case TraktPollStatus.rejected:
          deviceCode = null;
          state = TraktState.idle;
          statusKey = 'trakt_error_app';
          notifyListeners();
          return;
        case TraktPollStatus.expired:
        case TraktPollStatus.denied:
        case TraktPollStatus.error:
          deviceCode = null;
          state = TraktState.idle;
          statusKey = 'trakt_login_failed';
          notifyListeners();
          return;
      }
    }
    // Срок кода вышел, а человек так и не подтвердил вход.
    if (!_cancelLogin) statusKey = 'trakt_login_failed';
    deviceCode = null;
    state = connected ? TraktState.connected : TraktState.idle;
    notifyListeners();
  }

  void cancelLogin() {
    _cancelLogin = true;
    deviceCode = null;
    state = connected ? TraktState.connected : TraktState.idle;
    notifyListeners();
  }

  Future<void> disconnect() async {
    final t = _token;
    await _saveToken(null);
    // Trakt просит отзывать токен, когда человек отключает приложение.
    if (t != null) unawaited(TraktService.revoke(t.accessToken));
    state = TraktState.idle;
    statusKey = null;
    notifyListeners();
  }

  Future<void> setSyncRatings(bool v) async {
    syncRatings = v;
    await Store.instance.setBool('trakt.syncRatings', v);
    notifyListeners();
  }

  // ------------------------- отправка (Kadr → Trakt) -------------------------

  Future<void> pushToTrakt() async {
    if (_token == null || busy) return;
    state = TraktState.syncing;
    statusKey = 'trakt_pushing';
    notifyListeners();
    final repo = MovieRepository.instance;

    final watched = [
      for (final m in repo.watched)
        // Начатый пересмотр и брошенная попытка в историю Trakt не идут.
        if (m.tmdbId != null) (tmdb: m.tmdbId!, at: m.lastFullViewing)
    ];
    final wl = [
      for (final m in repo.watchlist)
        if (m.tmdbId != null) m.tmdbId!
    ];
    final ratings = [
      if (syncRatings)
        for (final m in repo.watched)
          if (m.tmdbId != null && m.currentScore != null)
            (tmdb: m.tmdbId!, rating: m.currentScore!.round().clamp(1, 10))
    ];

    // Лимит бесплатного аккаунта у одного списка (чаще всего 250 в «буду
    // смотреть») не должен оставлять без отправки историю и оценки.
    var limited = false;
    Future<void> step(Future<void> Function() send) async {
      try {
        await send();
      } on TraktException catch (e) {
        if (e.failure != TraktFailure.accountLimit) rethrow;
        limited = true;
      }
    }

    try {
      final token = await _access();
      if (watched.isNotEmpty) {
        await step(() => TraktService.addHistory(token, watched));
      }
      if (wl.isNotEmpty) await step(() => TraktService.addWatchlist(token, wl));
      if (ratings.isNotEmpty) {
        await step(() => TraktService.addRatings(token, ratings));
      }
    } on TraktException catch (e) {
      await _fail(e);
      return;
    }

    lastPushed = watched.length + wl.length;
    state = TraktState.connected;
    statusKey = limited ? 'trakt_limit' : 'trakt_done';
    notifyListeners();
  }

  // ------------------------- загрузка (Trakt → Kadr) -------------------------

  Future<void> pullFromTrakt() async {
    if (_token == null || busy) return;
    state = TraktState.syncing;
    statusKey = 'trakt_pulling';
    notifyListeners();

    // Сначала всё скачать, потом применять: обрыв посреди загрузки не
    // оставит библиотеку наполовину заполненной.
    final List<TraktMovie> watched;
    final List<TraktMovie> watchlist;
    final Map<int, int> rated;
    try {
      final token = await _access();
      watched = await TraktService.watchedMovies(token);
      watchlist = await TraktService.watchlistMovies(token);
      rated = syncRatings ? await TraktService.ratedMovies(token) : const {};
    } on TraktException catch (e) {
      await _fail(e);
      return;
    }

    final repo = MovieRepository.instance;
    var added = 0;

    // Просмотренные: добавляем те, что в Kadr ещё не помечены просмотренными.
    for (final tm in watched) {
      final existing = repo.movieByTmdb(tm.tmdb);
      // Брошенный в Kadr, но досмотренный по Trakt получает полный просмотр.
      if (existing != null && existing.isWatched) continue;
      final m = repo.ensureFromTmdb(
          TmdbMovie(id: tm.tmdb, title: tm.title, year: tm.year));
      await repo.addViewing(m.uuid, tm.at);
      added++;
    }

    // «Буду смотреть»: только для фильмов, которых в библиотеке ещё нет.
    for (final tm in watchlist) {
      if (repo.movieByTmdb(tm.tmdb) != null) continue;
      final m = repo.ensureFromTmdb(
          TmdbMovie(id: tm.tmdb, title: tm.title, year: tm.year));
      await repo.toggleWatchlist(m.uuid);
      added++;
    }

    // Оценки: только ЗАПОЛНЯЕМ пустые, никогда не перезаписываем твою.
    for (final e in rated.entries) {
      final m = repo.movieByTmdb(e.key);
      // Оценка фильма живёт в его последнем просмотре: туда и пишем.
      if (m != null && m.currentScore == null) {
        await repo.setCurrentScore(m.uuid, e.value.toDouble());
      }
    }

    lastPulled = added;
    state = TraktState.connected;
    statusKey = 'trakt_done';
    notifyListeners();
    if (added > 0) repo.startEnrichSweep(); // постеры и детали новым фильмам
  }
}
