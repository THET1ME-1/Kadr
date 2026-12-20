import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kadr/services/cloud/cloud_api.dart';
import 'package:kadr/services/cloud/cloud_sync.dart';
import 'package:kadr/services/movie_repository.dart';

/// Облако в памяти с той же логикой ревизий, что на сервере
/// (`server/src/cloud_store.js`).
class FakeCloud implements CloudRemote {
  int rev = 0;
  final Map<String, (int, Map<String, dynamic>?)> items = {};
  bool offline = false;
  String account = 'test';

  /// Вызывается перед приёмом записей: так тест вклинивает правку коннектора.
  void Function()? beforePush;

  @override
  bool get ready => true;

  @override
  String? get accountId => account;

  /// Правка «коннектора»: пишет запись мимо телефона.
  void edit(String key, Map<String, dynamic>? data) {
    rev++;
    items[key] = (rev, _copy(data));
  }

  Map<String, dynamic>? data(String key) => _copy(items[key]?.$2);

  @override
  Future<CloudChanges> changes(int since) async {
    if (offline) throw const CloudException('network');
    final out = [
      for (final e in items.entries)
        if (e.value.$1 > since) CloudItem(e.key, e.value.$1, _copy(e.value.$2)),
    ]..sort((a, b) => a.rev.compareTo(b.rev));
    return CloudChanges(rev, false, out);
  }

  @override
  Future<CloudPushResult> push(List<CloudPushItem> batch, {String? tz}) async {
    if (offline) throw const CloudException('network');
    final hook = beforePush;
    beforePush = null;
    hook?.call();
    final accepted = <String, int>{};
    final conflicts = <CloudItem>[];
    for (final item in batch) {
      final current = items[item.key];
      final currentRev = current?.$1 ?? 0;
      if (currentRev != item.base) {
        conflicts.add(CloudItem(item.key, currentRev, _copy(current?.$2)));
        continue;
      }
      if (item.data == null && current?.$2 == null) continue;
      rev++;
      items[item.key] = (rev, _copy(item.data));
      accepted[item.key] = rev;
    }
    return CloudPushResult(rev, accepted, conflicts);
  }

  static Map<String, dynamic>? _copy(Map<String, dynamic>? data) => data == null
      ? null
      : (jsonDecode(jsonEncode(data)) as Map).cast<String, dynamic>();
}

Map<String, dynamic> _movie(String uuid, List<(String, double?)> views) => {
  'uuid': uuid,
  'title': uuid.toUpperCase(),
  'status': 'watched',
  'viewings': [
    for (final (id, score) in views)
      {'id': id, 'date': '2026-12-0${views.indexOf((id, score)) + 1}T20:00:00.000', 'score': score},
  ],
};

MovieRepository _repo(List<Map<String, dynamic>> movies) =>
    MovieRepository.detached({'movies': movies});

List<String> _viewIds(Map<String, dynamic>? movie) => [
  for (final v in movie!['viewings'] as List) (v as Map)['id'] as String,
]..sort();

void main() {
  test('первый круг без базы складывает обе стороны', () async {
    final cloud = FakeCloud()..edit('m:a', _movie('a', [('a1', 8)]));
    final repo = _repo([_movie('b', [('b1', 9)])]);
    await CloudSync.test(cloud, repo).syncNow();

    expect(repo.byUuid('a'), isNotNull);
    expect(repo.byUuid('b'), isNotNull);
    expect(cloud.data('m:a'), isNotNull);
    expect(_viewIds(cloud.data('m:b')), ['b1']);
  });

  test('удаление на телефоне уходит в облако', () async {
    final cloud = FakeCloud();
    final repo = _repo([_movie('a', [('a1', 8)]), _movie('b', [('b1', 9)])]);
    final sync = CloudSync.test(cloud, repo);
    await sync.syncNow();
    expect(cloud.data('m:b'), isNotNull);

    await repo.deleteMovie('b');
    await sync.syncNow();
    expect(cloud.items['m:b']!.$2, isNull);
    expect(cloud.data('m:a'), isNotNull);
  });

  test('правка облака доезжает и не дублирует просмотр', () async {
    final cloud = FakeCloud();
    final repo = _repo([_movie('a', [('a1', 8)])]);
    final sync = CloudSync.test(cloud, repo);
    await sync.syncNow();

    final edited = cloud.data('m:a')!;
    (edited['viewings'] as List).first['score'] = 9.5;
    (edited['viewings'] as List).first['edited'] = '2026-12-21T10:00:00.000';
    cloud.edit('m:a', edited);
    await sync.syncNow();

    final movie = repo.byUuid('a')!;
    expect(movie.viewings.length, 1);
    expect(movie.viewings.single.score, 9.5);
  });

  test('удаление в облаке убирает запись и просмотр на телефоне', () async {
    final cloud = FakeCloud();
    final repo = _repo([
      _movie('a', [('a1', 8), ('a2', 7)]),
      _movie('b', [('b1', 9)]),
    ]);
    final sync = CloudSync.test(cloud, repo);
    await sync.syncNow();

    final edited = cloud.data('m:a')!;
    (edited['viewings'] as List).removeWhere((v) => v['id'] == 'a2');
    cloud.edit('m:a', edited);
    cloud.edit('m:b', null);
    await sync.syncNow();

    expect(repo.byUuid('b'), isNull);
    expect([for (final v in repo.byUuid('a')!.viewings) v.id], ['a1']);
  });

  test('конфликт ревизий сходится, обе правки на месте', () async {
    final cloud = FakeCloud();
    final repo = _repo([_movie('a', [('a1', 8)])]);
    final sync = CloudSync.test(cloud, repo);
    await sync.syncNow();

    // Телефон добавил просмотр, а коннектор в ту же секунду — свой.
    final local = repo.byUuid('a')!.toJson();
    (local['viewings'] as List).add({
      'id': 'phone',
      'date': '2026-12-20T21:00:00.000',
      'score': 9,
    });
    await repo.applyCloudRecords({'m:a': local});
    cloud.beforePush = () {
      final remote = cloud.data('m:a')!;
      (remote['viewings'] as List).add({
        'id': 'claude',
        'date': '2026-12-20T22:00:00.000',
        'score': 9.5,
      });
      cloud.edit('m:a', remote);
    };
    await sync.syncNow();

    expect(_viewIds(cloud.data('m:a')), ['a1', 'claude', 'phone']);
    expect(
      [for (final v in repo.byUuid('a')!.viewings) v.id]..sort(),
      ['a1', 'claude', 'phone'],
    );
  });

  test('другой аккаунт на том же телефоне начинает с чистой базы', () async {
    final first = FakeCloud()..account = 'anna';
    final repo = _repo([_movie('a', [('a1', 8)])]);
    final sync = CloudSync.test(first, repo);
    await sync.syncNow();

    // Тот же телефон, вход в другой аккаунт: в его облаке фильма «a» нет,
    // но это не значит, что его удалили, — в новом облаке его просто не было.
    final second = FakeCloud()..account = 'boris';
    final again = CloudSync.test(second, repo)..debugAdoptBase(sync);
    await again.syncNow();
    expect(repo.byUuid('a'), isNotNull);
    expect(second.data('m:a'), isNotNull);
  });

  test('без сети ошибка запомнена, библиотека цела', () async {
    final cloud = FakeCloud()..offline = true;
    final repo = _repo([_movie('a', [('a1', 8)])]);
    final sync = CloudSync.test(cloud, repo);
    await sync.syncNow();

    expect(sync.lastError, 'network');
    expect(repo.byUuid('a')!.viewings.single.score, 8);

    cloud.offline = false;
    await sync.syncNow();
    expect(sync.lastError, isNull);
    expect(cloud.data('m:a'), isNotNull);
  });
}
