// Живая проверка облака и коннектора на выложенном сервере. В обычный прогон
// не входит (имя без `_test`). Нужен тестовый аккаунт (почта @t.k):
//
//   KADR_TOKEN=<токен сессии> KADR_MCP=<ссылка коннектора> \
//     flutter test test/cloud_live_check.dart
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:kadr/config/api_config.dart';
import 'package:kadr/services/cloud/cloud_api.dart';
import 'package:kadr/services/cloud/cloud_sync.dart';
import 'package:kadr/services/movie_repository.dart';

/// Настоящий сервер с токеном из окружения: тот же код запросов, что у
/// [CloudApi], только без сессии приложения.
class LiveRemote implements CloudRemote {
  final String token;
  LiveRemote(this.token);

  Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    'Authorization': 'Bearer $token',
  };

  @override
  bool get ready => true;

  @override
  String? get accountId => 'live-check';

  @override
  Future<CloudChanges> changes(int since) async {
    final r = await http.get(
      Uri.parse('${ApiConfig.socialBase}/cloud/changes?since=$since'),
      headers: _headers,
    );
    final j = jsonDecode(r.body) as Map<String, dynamic>;
    return CloudChanges(
      (j['rev'] as num).toInt(),
      j['more'] == true,
      [
        for (final i in j['items'] as List)
          CloudItem.fromJson((i as Map).cast<String, dynamic>()),
      ],
    );
  }

  @override
  Future<CloudPushResult> push(List<CloudPushItem> items, {String? tz}) async {
    final r = await http.post(
      Uri.parse('${ApiConfig.socialBase}/cloud/push'),
      headers: _headers,
      body: jsonEncode({
        'items': [for (final i in items) i.toJson()],
        'tz': ?tz,
      }),
    );
    final j = jsonDecode(r.body) as Map<String, dynamic>;
    return CloudPushResult(
      (j['rev'] as num).toInt(),
      {
        for (final a in j['accepted'] as List)
          (a as Map)['key'] as String: (a['rev'] as num).toInt(),
      },
      [
        for (final c in j['conflicts'] as List)
          CloudItem.fromJson((c as Map).cast<String, dynamic>()),
      ],
    );
  }
}

Future<String> _mcp(String url, String tool, Map<String, dynamic> args) async {
  final r = await http.post(
    Uri.parse(url),
    headers: {'Content-Type': 'application/json'},
    body: jsonEncode({
      'jsonrpc': '2.0',
      'id': 1,
      'method': 'tools/call',
      'params': {'name': tool, 'arguments': args},
    }),
  );
  final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
  return ((j['result'] as Map)['content'] as List).first['text'] as String;
}

void main() {
  final token = Platform.environment['KADR_TOKEN'];
  final mcp = Platform.environment['KADR_MCP'];

  test('телефон → облако → Claude → телефон', () async {
    if (token == null || mcp == null) {
      markTestSkipped('нет KADR_TOKEN и KADR_MCP');
      return;
    }
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final uuid = 'live-$stamp';
    final repo = MovieRepository.detached({
      'movies': [
        {
          'uuid': uuid,
          'title': 'Live Check $stamp',
          'status': 'watched',
          'viewings': [
            {'id': 'a1', 'date': '2026-12-01T20:00:00.000', 'score': 8},
            {'id': 'a2', 'date': '2026-12-02T20:00:00.000', 'score': 7},
          ],
        },
      ],
    });
    final sync = CloudSync.test(LiveRemote(token), repo);
    await sync.syncNow();
    expect(sync.lastError, isNull);

    // Claude видит фильм и отмечает пересмотр.
    expect(await _mcp(mcp, 'find_titles', {'query': 'Live Check $stamp'}), contains('m:$uuid'));
    final logged = await _mcp(mcp, 'log_movie', {
      'key': 'm:$uuid',
      'date': '2026-12-20 21:30',
      'score': 9.5,
    });
    expect(logged, contains('Отмечен просмотр'));

    // Телефон забирает правку и сам удаляет старый просмотр a2.
    await sync.syncNow();
    final movie = repo.byUuid(uuid)!;
    expect(movie.viewings.length, 3);
    expect(movie.currentScore, 9.5);

    final json = movie.toJson();
    (json['viewings'] as List).removeWhere((v) => v['id'] == 'a2');
    await repo.applyCloudRecords({'m:$uuid': json});
    await sync.syncNow();

    // Claude видит удаление, удалённый не вернулся на телефоне.
    final detail = await _mcp(mcp, 'get_title', {'key': 'm:$uuid'});
    expect(detail, isNot(contains('view_id a2')));
    expect(detail, contains('view_id a1'));
    await sync.syncNow();
    expect([for (final v in repo.byUuid(uuid)!.viewings) v.id], isNot(contains('a2')));
    expect(repo.byUuid(uuid)!.viewings.length, 2);
  });
}
