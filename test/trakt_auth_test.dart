import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kadr/config/api_config.dart';
import 'package:kadr/models/library_entry.dart';
import 'package:kadr/services/movie_repository.dart';
import 'package:kadr/services/store.dart';
import 'package:kadr/services/trakt/trakt_controller.dart';
import 'package:kadr/services/trakt/trakt_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Вход в Trakt после переезда Trakt на auth.trakt.tv (ноябрь 2026).
/// Сторожит баг «Ошибка Trakt. Проверь соединение» на рабочей сети: Trakt
/// удалил регистрацию Kadr и отвечал 401 invalid_client, а приложение
/// называло это обрывом связи и молча писало «Готово» на любой отказ синка.
void main() {
  const newId = 'new-client-id';
  final t = TraktController.instance;

  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
    // Библиотека пишет файл через path_provider: в тестах каталога нет.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (_) async => throw PlatformException(code: 'no-dir'));
  });

  setUp(() async {
    t.debugReset();
    TraktService.clientId = ApiConfig.traktClientId;
    TraktService.redirectUri = 'urn:ietf:wg:oauth:2.0:oob';
    for (final k in ['trakt.token', 'trakt.clientId', 'trakt.redirectUri']) {
      await Store.instance.remove(k);
    }
  });

  http.Response jsonRes(Object body, [int status = 200]) =>
      http.Response(jsonEncode(body), status,
          headers: {'content-type': 'application/json'});

  bool isConfig(http.Request r) =>
      r.url.toString() == '${ApiConfig.socialBase}/trakt/config';

  http.Response config() =>
      jsonRes({'client_id': newId, 'redirect_uri': 'urn:ietf:wg:oauth:2.0:oob'});

  group('вход по коду', () {
    test('удалённая регистрация Kadr — не «проверь соединение»', () async {
      final seen = <String>[];
      await http.runWithClient(() async {
        await t.connect();
      }, () => MockClient((r) async {
            seen.add(r.url.toString());
            if (isConfig(r)) return config();
            return jsonRes({
              'error': 'invalid_client',
              'error_description': 'client not found'
            }, 401);
          }));
      expect(t.statusKey, 'trakt_error_app');
      expect(t.connected, isFalse);
      expect(seen, contains('https://auth.trakt.tv/oauth/device/code'));
      expect(seen.where((u) => u.startsWith('https://api.trakt.tv/oauth')),
          isEmpty);
    });

    test('ключ берётся с сервера, токен помнит, каким ключом выдан', () async {
      final bodies = <String, Map<String, dynamic>>{};
      await http.runWithClient(() async {
        await t.connect();
      }, () => MockClient((r) async {
            if (isConfig(r)) return config();
            bodies[r.url.path] = jsonDecode(r.body) as Map<String, dynamic>;
            expect(r.headers['trakt-api-key'], newId);
            if (r.url.path == '/oauth/device/code') {
              return jsonRes({
                'device_code': 'dc',
                'user_code': 'ABCD1234',
                'verification_url': 'https://auth.trakt.tv/activate',
                'expires_in': 30,
                'interval': 0,
              });
            }
            return jsonRes({
              'access_token': 'at',
              'refresh_token': 'rt',
              'created_at': 1796000000,
              'expires_in': 604800,
            });
          }));
      expect(t.connected, isTrue);
      expect(t.statusKey, isNull);
      expect(bodies['/oauth/device/code'], {'client_id': newId});
      // Секрета больше нет ни в приложении, ни на сервере.
      expect(bodies['/oauth/device/token'], {'code': 'dc', 'client_id': newId});
      final saved = jsonDecode((await Store.instance.getString('trakt.token'))!);
      expect(saved['k'], newId);
      expect(await Store.instance.getString('trakt.clientId'), newId);
    });

    test('нет сети — так и сказано', () async {
      await http.runWithClient(() async {
        await t.connect();
      }, () => MockClient((r) async {
            throw const SocketException('offline');
          }));
      expect(t.statusKey, 'trakt_error_network');
    });

    test('сбой сети посреди ожидания не обрывает вход', () async {
      var polls = 0;
      await http.runWithClient(() async {
        await t.connect();
      }, () => MockClient((r) async {
            if (isConfig(r)) return config();
            if (r.url.path == '/oauth/device/code') {
              return jsonRes({
                'device_code': 'dc',
                'user_code': 'ABCD1234',
                'verification_url': 'https://auth.trakt.tv/activate',
                'expires_in': 30,
                'interval': 0,
              });
            }
            if (++polls == 1) throw http.ClientException('reset');
            if (polls == 2) return jsonRes({}, 400);
            return jsonRes({'access_token': 'at', 'refresh_token': 'rt'});
          }));
      expect(polls, 3);
      expect(t.connected, isTrue);
    });
  });

  group('старые токены', () {
    test('токен версий до 0.33 просит войти заново', () async {
      await Store.instance.setString('trakt.token',
          jsonEncode({'a': 'old', 'r': 'old', 'c': 1790000000, 'e': 7776000}));
      await http.runWithClient(() async {
        await t.load();
      }, () => MockClient((r) async => config()));
      expect(t.connected, isFalse);
      expect(t.statusKey, 'trakt_reconnect');
      expect(await Store.instance.getString('trakt.token'), '');
    });

    test('смена ключа на сервере снимает токен прежнего ключа', () async {
      TraktService.clientId = 'dev-id';
      await Store.instance.setString('trakt.clientId', 'dev-id');
      await Store.instance.setString(
          'trakt.token',
          jsonEncode({
            'a': 'at',
            'r': 'rt',
            'c': DateTime.now().millisecondsSinceEpoch ~/ 1000,
            'e': 604800,
            'k': 'dev-id',
          }));
      await http.runWithClient(() async {
        await t.load();
        expect(t.connected, isTrue);
        await t.refreshConfig();
      }, () => MockClient((r) async => config()));
      expect(TraktService.clientId, newId);
      expect(t.connected, isFalse);
      expect(t.statusKey, 'trakt_reconnect');
    });
  });

  group('синк', () {
    Future<void> connectWith(Map<String, dynamic> token) async {
      TraktService.clientId = newId;
      await Store.instance.setString('trakt.clientId', newId);
      await Store.instance.setString('trakt.token', jsonEncode(token));
      await http.runWithClient(() => t.load(),
          () => MockClient((r) async => config()));
      expect(t.connected, isTrue);
    }

    Map<String, dynamic> fresh() => {
          'a': 'at',
          'r': 'rt',
          'c': DateTime.now().millisecondsSinceEpoch ~/ 1000,
          'e': 604800,
          'k': newId,
        };

    test('отказ Trakt — не «Готово», а повторный вход', () async {
      await connectWith(fresh());
      await http.runWithClient(() => t.pullFromTrakt(),
          () => MockClient((r) async => jsonRes({}, 401)));
      expect(t.statusKey, 'trakt_reconnect');
      expect(t.connected, isFalse);
      expect(t.busy, isFalse);
    });

    test('Trakt не пускает Kadr — токен остаётся', () async {
      await connectWith(fresh());
      await http.runWithClient(() => t.pullFromTrakt(),
          () => MockClient((r) async => http.Response('Forbidden', 403)));
      expect(t.statusKey, 'trakt_error_app');
      expect(t.connected, isTrue);
      expect(t.busy, isFalse);
    });

    test('истёкший токен обновляется на auth.trakt.tv и сохраняется', () async {
      await connectWith({...fresh(), 'c': 1700000000});
      Map<String, dynamic>? refreshBody;
      await http.runWithClient(() => t.pullFromTrakt(),
          () => MockClient((r) async {
                if (r.url.toString() == 'https://auth.trakt.tv/oauth/token') {
                  refreshBody = jsonDecode(r.body) as Map<String, dynamic>;
                  return jsonRes({'access_token': 'at2', 'refresh_token': 'rt2'});
                }
                expect(r.headers['authorization'], 'Bearer at2');
                return jsonRes([]);
              }));
      expect(refreshBody, {
        'refresh_token': 'rt',
        'client_id': newId,
        'redirect_uri': 'urn:ietf:wg:oauth:2.0:oob',
        'grant_type': 'refresh_token',
      });
      expect(t.statusKey, 'trakt_done');
      final saved = jsonDecode((await Store.instance.getString('trakt.token'))!);
      expect(saved['r'], 'rt2');
    });

    test('лимит «буду смотреть» не мешает истории и оценкам', () async {
      final repo = MovieRepository.instance;
      await repo.restoreFromSnapshot([
        LibraryMovie(
          uuid: 'seen',
          title: 'Seen',
          tmdbId: 11,
          status: LibraryStatus.watched,
          viewings: [Viewing(id: 'v', date: DateTime(2026, 12, 1), score: 8)],
        ).toJson(),
        LibraryMovie(
                uuid: 'later',
                title: 'Later',
                tmdbId: 22,
                status: LibraryStatus.watchlist)
            .toJson(),
      ], const []);
      await connectWith(fresh());
      final sent = <String>[];
      await http.runWithClient(() => t.pushToTrakt(),
          () => MockClient((r) async {
                sent.add(r.url.path);
                if (r.url.path == '/sync/watchlist') {
                  return http.Response('', 420);
                }
                return jsonRes({}, 201);
              }));
      expect(sent, ['/sync/history', '/sync/watchlist', '/sync/ratings']);
      expect(t.statusKey, 'trakt_limit');
      expect(t.connected, isTrue);
      expect(t.busy, isFalse);
    });

    test('400 при обновлении не по сессии — человека не выкидываем', () async {
      await connectWith({...fresh(), 'c': 1700000000});
      await http.runWithClient(() => t.pullFromTrakt(),
          () => MockClient((r) async =>
              jsonRes({'error': 'invalid_request'}, 400)));
      expect(t.statusKey, 'trakt_error_server');
      expect(t.connected, isTrue);
    });

    test('сессия старого входа (invalid_grant) — повторный вход', () async {
      await connectWith({...fresh(), 'c': 1700000000});
      await http.runWithClient(() => t.pullFromTrakt(),
          () => MockClient((r) async => jsonRes(
              {'error': 'invalid_grant', 'error_description': 'session not found'},
              400)));
      expect(t.statusKey, 'trakt_reconnect');
      expect(t.connected, isFalse);
    });
  });
}
