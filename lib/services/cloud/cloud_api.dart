import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../config/api_config.dart';
import '../social/social_controller.dart';

/// Запись облака, как её отдаёт сервер: [data] null — запись удалена.
class CloudItem {
  final String key;
  final int rev;
  final Map<String, dynamic>? data;
  const CloudItem(this.key, this.rev, this.data);

  factory CloudItem.fromJson(Map<String, dynamic> j) => CloudItem(
    j['key'] as String,
    (j['rev'] as num).toInt(),
    (j['data'] as Map?)?.cast<String, dynamic>(),
  );
}

class CloudChanges {
  final int rev;
  final bool more;
  final List<CloudItem> items;
  const CloudChanges(this.rev, this.more, this.items);
}

/// Что отправить: запись [data] (null — удалить), видели её на ревизии [base].
class CloudPushItem {
  final String key;
  final int base;
  final Map<String, dynamic>? data;
  const CloudPushItem(this.key, this.base, this.data);

  Map<String, dynamic> toJson() => {'key': key, 'base': base, 'data': data};
}

class CloudPushResult {
  final int rev;

  /// Ключ → ревизия, которую получила принятая запись.
  final Map<String, int> accepted;

  /// Записи, которые в облаке новее того, что видел телефон.
  final List<CloudItem> conflicts;
  const CloudPushResult(this.rev, this.accepted, this.conflicts);
}

/// Сбой связи с облаком; [status] 0 — до сервера не достучались.
class CloudException implements Exception {
  final String code;
  final int status;
  const CloudException(this.code, {this.status = 0});

  @override
  String toString() => 'CloudException($code, $status)';
}

/// Сторона облака для синхронизации. Свой интерфейс, чтобы тесты подменяли
/// сервер памятью.
abstract class CloudRemote {
  /// Есть вход в аккаунт: без него облака нет.
  bool get ready;

  /// Чей аккаунт: база облака на телефоне принадлежит одному аккаунту.
  String? get accountId;
  Future<CloudChanges> changes(int since);
  Future<CloudPushResult> push(List<CloudPushItem> items, {String? tz});
}

/// HTTP-клиент облака на воркере соц-слоя, вход — токен сессии аккаунта.
class CloudApi implements CloudRemote {
  CloudApi._();
  static final CloudApi instance = CloudApi._();

  static const _timeout = Duration(seconds: 30);

  String? get _token => SocialController.instance.token;

  @override
  bool get ready => SocialController.instance.isLoggedIn && _token != null;

  @override
  String? get accountId => SocialController.instance.user?.id;

  Uri _u(String path) => Uri.parse('${ApiConfig.socialBase}$path');

  /// Адрес живого соединения: тот же сервер по wss.
  Uri get liveUri => _u('/cloud/live').replace(
    scheme: ApiConfig.socialBase.startsWith('https') ? 'wss' : 'ws',
  );

  Map<String, String> get headers => {
    'Content-Type': 'application/json',
    'Authorization': 'Bearer ${_token ?? ''}',
  };

  Future<Map<String, dynamic>> _send(
    Future<http.Response> Function() request,
  ) async {
    final http.Response r;
    try {
      r = await request().timeout(_timeout);
    } catch (_) {
      throw const CloudException('network');
    }
    Map<String, dynamic> body;
    try {
      body = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      body = {};
    }
    if (r.statusCode >= 200 && r.statusCode < 300) return body;
    throw CloudException(
      body['error'] as String? ?? 'http_${r.statusCode}',
      status: r.statusCode,
    );
  }

  @override
  Future<CloudChanges> changes(int since) async {
    final j = await _send(
      () => http.get(_u('/cloud/changes?since=$since'), headers: headers),
    );
    return CloudChanges(
      (j['rev'] as num).toInt(),
      j['more'] == true,
      [
        for (final item in (j['items'] as List? ?? const []))
          CloudItem.fromJson((item as Map).cast<String, dynamic>()),
      ],
    );
  }

  @override
  Future<CloudPushResult> push(List<CloudPushItem> items, {String? tz}) async {
    final j = await _send(
      () => http.post(
        _u('/cloud/push'),
        headers: headers,
        body: jsonEncode({
          'items': [for (final item in items) item.toJson()],
          'tz': ?tz,
        }),
      ),
    );
    return CloudPushResult(
      (j['rev'] as num).toInt(),
      {
        for (final a in (j['accepted'] as List? ?? const []))
          (a as Map)['key'] as String: (a['rev'] as num).toInt(),
      },
      [
        for (final c in (j['conflicts'] as List? ?? const []))
          CloudItem.fromJson((c as Map).cast<String, dynamic>()),
      ],
    );
  }

  /// Стереть облако аккаунта целиком (и ссылку коннектора).
  Future<void> wipe() =>
      _send(() => http.delete(_u('/cloud'), headers: headers));

  /// Выдана ли ссылка коннектора Claude.
  Future<bool> connectorActive() async {
    final j = await _send(
      () => http.get(_u('/cloud/connector'), headers: headers),
    );
    return j['active'] == true;
  }

  /// Новая ссылка коннектора; прежняя перестаёт работать.
  Future<String> createConnector() async {
    final j = await _send(
      () => http.post(_u('/cloud/connector'), headers: headers),
    );
    return j['url'] as String;
  }

  Future<void> revokeConnector() =>
      _send(() => http.delete(_u('/cloud/connector'), headers: headers));
}
