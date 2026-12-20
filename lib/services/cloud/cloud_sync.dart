import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:web_socket_channel/io.dart';

import '../movie_repository.dart';
import '../store.dart';
import 'cloud_api.dart';
import 'cloud_base_store.dart';
import 'cloud_merge.dart';

/// Синхронизация библиотеки с облаком аккаунта.
///
/// Круг: забрать изменения облака после своей ревизии → слить каждую запись
/// с трёх сторон (база, своя, облачная) → принять итог в библиотеку →
/// отправить записи, которые отличаются от базы. Облако примет запись, только
/// если она там на той же ревизии, что в базе; иначе вернёт свою, и круг
/// повторится (не больше трёх раз).
///
/// Когда: после правки в библиотеке (через 1,5 с), при открытии приложения и
/// по живому соединению: пока Kadr на экране, облако само говорит, что в нём
/// новое (правка коннектора Claude или другого телефона).
class CloudSync extends ChangeNotifier {
  CloudSync._(this._remote, this._repo);
  static final CloudSync instance = CloudSync._(
    CloudApi.instance,
    MovieRepository.instance,
  );

  /// Включённая синхронизация с подменённым облаком и базой в памяти.
  @visibleForTesting
  factory CloudSync.test(CloudRemote remote, MovieRepository repo) =>
      CloudSync._(remote, repo)
        .._enabled = true
        .._attach();

  /// Только для тестов: взять базу другого экземпляра (тот же телефон).
  @visibleForTesting
  void debugAdoptBase(CloudSync other) => _base = other._base;

  static const String _kEnabled = 'cloudEnabled';
  static const int _maxRounds = 3;
  static const int _pushBatch = 200;
  static const Duration _afterEdit = Duration(milliseconds: 1500);

  final CloudRemote _remote;
  final MovieRepository _repo;
  CloudBase _base = CloudBase();

  bool _enabled = false;
  bool get enabled => _enabled;

  bool _syncing = false;
  bool get syncing => _syncing;

  DateTime? _lastSyncAt;
  DateTime? get lastSyncAt => _lastSyncAt;

  /// Код последнего сбоя (`network`, `unauthorized`…) или null.
  String? _lastError;
  String? get lastError => _lastError;

  Future<void>? _running;
  bool _again = false;
  bool _applying = false;
  Timer? _debounce;
  int _serverRev = 0;

  Future<void> load() async {
    _enabled = await Store.instance.getBool(_kEnabled);
    try {
      final dir = await getApplicationDocumentsDirectory();
      _base = CloudBase(File('${dir.path}/cloud_base.json'));
      await _base.load();
    } catch (e) {
      debugPrint('CloudSync: база недоступна: $e');
    }
    _attach();
  }

  void _attach() => _repo.addListener(_onRepoChanged);

  void _onRepoChanged() {
    // Правку, которую принесло само облако, отправлять назад незачем.
    if (!_enabled || _applying) return;
    _debounce?.cancel();
    _debounce = Timer(_afterEdit, syncNow);
  }

  /// Включить или выключить облако. Выключение стирает облако аккаунта
  /// целиком; если стереть не вышло, облако остаётся включённым.
  Future<void> setEnabled(bool on) async {
    if (on == _enabled) return;
    if (on) {
      _enabled = true;
      await Store.instance.setBool(_kEnabled, true);
      notifyListeners();
      await syncNow();
      connectLive();
      return;
    }
    disconnectLive();
    final remote = _remote;
    if (remote is CloudApi) await remote.wipe();
    _base.clear();
    await _base.save();
    _enabled = false;
    _lastSyncAt = null;
    _lastError = null;
    await Store.instance.setBool(_kEnabled, false);
    notifyListeners();
  }

  /// Синхронизировать сейчас. Если круг уже идёт, после него будет ещё один.
  Future<void> syncNow() async {
    if (!_enabled || !_remote.ready) return;
    final running = _running;
    if (running != null) {
      _again = true;
      return running;
    }
    final run = _drain();
    _running = run;
    try {
      await run;
    } finally {
      _running = null;
    }
  }

  Future<void> _drain() async {
    do {
      _again = false;
      await _syncOnce();
    } while (_again && _enabled);
  }

  Future<void> _syncOnce() async {
    _syncing = true;
    notifyListeners();
    try {
      await _round();
      _lastSyncAt = DateTime.now();
      _lastError = null;
    } on CloudException catch (e) {
      _lastError = e.code;
    } catch (e) {
      _lastError = 'error';
      debugPrint('CloudSync: круг оборвался: $e');
    } finally {
      _syncing = false;
      notifyListeners();
    }
  }

  Future<void> _round() async {
    // Вошли в другой аккаунт: прежняя база про чужое облако. Начинаем
    // заново, первый круг сложит библиотеку с новым облаком объединением.
    final account = _remote.accountId;
    if (_base.account != account) {
      _base.clear();
      _base.account = account;
    }
    var incoming = await _pullAll();
    for (var round = 0; ; round++) {
      final plan = await _planRound(incoming);
      await _applyPlan(plan);
      if (plan.push.isEmpty) break;
      final conflicts = await _pushAll(plan);
      if (conflicts.isEmpty || round + 1 >= _maxRounds) break;
      incoming = conflicts;
    }
    _base.rev = _serverRev;
    await _base.save();
  }

  /// Все изменения облака после ревизии базы.
  Future<List<CloudItem>> _pullAll() async {
    final pulled = <String, CloudItem>{};
    var since = _base.rev;
    while (true) {
      final page = await _remote.changes(since);
      for (final item in page.items) {
        pulled[item.key] = item;
      }
      since = page.rev;
      if (!page.more) break;
    }
    _serverRev = since;
    return pulled.values.toList();
  }

  /// План круга считается вне главного потока: отпечатки двух тысяч записей
  /// и первое слияние со всем облаком не должны ронять кадры.
  Future<CloudPlan> _planRound(List<CloudItem> incoming) {
    final local = _repo.cloudRecords();
    final base = Map.of(_base.items);
    return Isolate.run(
      () => planCloudRound(local: local, base: base, incoming: incoming),
    );
  }

  Future<void> _applyPlan(CloudPlan plan) async {
    final accepted = <String, Map<String, dynamic>?>{};
    for (final entry in plan.apply.entries) {
      // Пока план считался, человек мог поправить ту же запись. Тогда её не
      // трогаем и базу не двигаем: следующий круг сольёт правку честно.
      final current = _repo.cloudRecord(entry.key);
      final fp = current == null ? null : recordFingerprint(current);
      if (fp == plan.expected[entry.key]) {
        accepted[entry.key] = entry.value;
      } else {
        plan.base.remove(entry.key);
        plan.push.removeWhere((item) => item.key == entry.key);
      }
    }
    _base.items.addAll(plan.base);
    if (accepted.isEmpty) return;
    _applying = true;
    try {
      await _repo.applyCloudRecords(accepted);
    } finally {
      _applying = false;
    }
  }

  /// Отправить записи плана. Возвращает конфликты: записи, которые в облаке
  /// новее базы.
  Future<List<CloudItem>> _pushAll(CloudPlan plan) async {
    final conflicts = <CloudItem>[];
    final tz = '${DateTime.now().timeZoneOffset.inMinutes}';
    for (var i = 0; i < plan.push.length; i += _pushBatch) {
      final batch = plan.push.sublist(i, min(i + _pushBatch, plan.push.length));
      final result = await _remote.push(batch, tz: tz);
      final conflicted = {for (final c in result.conflicts) c.key};
      for (final item in batch) {
        final rev = result.accepted[item.key];
        if (rev != null) {
          _base.items[item.key] = CloudBaseEntry(
            rev,
            plan.pushFingerprints[item.key],
            item.data,
          );
        } else if (!conflicted.contains(item.key) && item.data == null) {
          // Удалять было нечего: записи в облаке нет.
          _base.items.remove(item.key);
        }
      }
      conflicts.addAll(result.conflicts);
      // Ревизия двигается, только если между нами никто не писал: иначе
      // чужие правки остались бы незабранными.
      if (result.rev == _serverRev + result.accepted.length) {
        _serverRev = result.rev;
      }
    }
    return conflicts;
  }

  // ----------------------------- живое соединение -----------------------------

  IOWebSocketChannel? _live;
  StreamSubscription<dynamic>? _liveSub;
  Timer? _reconnect;
  bool _wantLive = false;
  int _liveFails = 0;

  /// Держать соединение, пока приложение на экране.
  void connectLive() {
    _wantLive = true;
    final remote = _remote;
    if (!_enabled || !remote.ready || _live != null || remote is! CloudApi) {
      return;
    }
    try {
      final channel = IOWebSocketChannel.connect(
        remote.liveUri,
        headers: remote.headers,
        pingInterval: const Duration(seconds: 30),
      );
      _live = channel;
      _liveSub = channel.stream.listen(
        _onLive,
        onDone: _liveDropped,
        onError: (_) => _liveDropped(),
        cancelOnError: true,
      );
    } catch (_) {
      _liveDropped();
    }
  }

  void _onLive(dynamic message) {
    _liveFails = 0;
    try {
      final rev = (jsonDecode('$message') as Map)['rev'];
      if (rev is num && rev.toInt() > _base.rev) syncNow();
    } catch (_) {
      // Служебное сообщение, не ревизия.
    }
  }

  void _liveDropped() {
    _liveSub?.cancel();
    _liveSub = null;
    _live = null;
    if (!_wantLive) return;
    // Переподключение с растущей паузой: 2, 4, 8… до минуты.
    final delay = min(60, 2 << min(_liveFails++, 5));
    _reconnect?.cancel();
    _reconnect = Timer(Duration(seconds: delay), connectLive);
  }

  void disconnectLive() {
    _wantLive = false;
    _reconnect?.cancel();
    _liveSub?.cancel();
    _liveSub = null;
    _live?.sink.close();
    _live = null;
  }
}

/// План одного круга: что принять в библиотеку, какой станет база, что
/// отправить.
class CloudPlan {
  /// Ключ → итог слияния (null — удалить запись на телефоне).
  final Map<String, Map<String, dynamic>?> apply;

  /// Ключ → отпечаток своей записи, от которой считался итог.
  final Map<String, String?> expected;

  /// Новая база для забранных записей.
  final Map<String, CloudBaseEntry> base;
  final List<CloudPushItem> push;
  final Map<String, String?> pushFingerprints;

  CloudPlan(
    this.apply,
    this.expected,
    this.base,
    this.push,
    this.pushFingerprints,
  );
}

/// Чистый расчёт круга без сети и диска.
CloudPlan planCloudRound({
  required Map<String, Map<String, dynamic>> local,
  required Map<String, CloudBaseEntry> base,
  required List<CloudItem> incoming,
}) {
  final localFps = {
    for (final e in local.entries) e.key: recordFingerprint(e.value),
  };
  final apply = <String, Map<String, dynamic>?>{};
  final expected = <String, String?>{};
  final newBase = <String, CloudBaseEntry>{};
  final push = <String, CloudPushItem>{};
  final pushFps = <String, String?>{};

  for (final item in incoming) {
    final merged = mergeRecord3(
      item.key,
      base[item.key]?.data,
      local[item.key],
      item.data,
    );
    final mergedFp = merged == null ? null : recordFingerprint(merged);
    final remoteFp = item.data == null ? null : recordFingerprint(item.data!);
    if (mergedFp != localFps[item.key]) {
      apply[item.key] = merged;
      expected[item.key] = localFps[item.key];
    }
    newBase[item.key] = CloudBaseEntry(item.rev, remoteFp, item.data);
    if (mergedFp != remoteFp) {
      push[item.key] = CloudPushItem(item.key, item.rev, merged);
      pushFps[item.key] = mergedFp;
    }
  }

  final pulled = {for (final item in incoming) item.key};
  for (final key in {...local.keys, ...base.keys}) {
    if (pulled.contains(key)) continue;
    final known = base[key];
    final fp = localFps[key];
    if (fp == known?.fingerprint) continue;
    push[key] = CloudPushItem(key, known?.rev ?? 0, local[key]);
    pushFps[key] = fp;
  }

  return CloudPlan(apply, expected, newBase, push.values.toList(), pushFps);
}
