import 'package:flutter_test/flutter_test.dart';
import 'package:kadr/services/cloud/cloud_merge.dart';

/// Фильм с просмотрами: id → (дата, оценка, момент правки).
Map<String, dynamic> _movie(
  Map<String, (String, double?, String?)> views, {
  String title = 'Дюна',
}) => {
  'uuid': 'dune',
  'title': title,
  'status': 'watched',
  'viewings': [
    for (final e in views.entries)
      {
        'id': e.key,
        'date': e.value.$1,
        'score': e.value.$2,
        if (e.value.$3 != null) 'edited': e.value.$3,
      },
  ],
};

/// Сериал с сериями: (сезон, номер) → оценка; повторы — id → дата.
Map<String, dynamic> _series(
  Map<(int, int), double?> episodes, {
  Map<String, String> rewatchesOfS1E1 = const {},
}) => {
  'tvShowId': 'mentalist',
  'title': 'Менталист',
  'episodes': [
    for (final e in episodes.entries)
      {
        'season': e.key.$1,
        'number': e.key.$2,
        'watchedAt': '2026-12-20T20:0${e.key.$2}:00.000',
        'score': e.value,
        'vid': 'f${e.key.$1}x${e.key.$2}',
        if (e.key == (1, 1) && rewatchesOfS1E1.isNotEmpty)
          'rewatchViews': [
            for (final r in rewatchesOfS1E1.entries)
              {'id': r.key, 'date': r.value, 'score': null},
          ],
      },
  ],
};

List<String> _viewIds(Map<String, dynamic>? movie) => [
  for (final v in movie!['viewings'] as List) (v as Map)['id'] as String,
]..sort();

List<String> _episodeKeys(Map<String, dynamic>? series) => [
  for (final e in series!['episodes'] as List)
    '${(e as Map)['season']}.${e['number']}',
]..sort();

double? _scoreOf(Map<String, dynamic>? movie, String id) {
  for (final v in movie!['viewings'] as List) {
    if ((v as Map)['id'] == id) return (v['score'] as num?)?.toDouble();
  }
  throw StateError('нет просмотра $id');
}

void main() {
  const d1 = '2026-03-03T21:00:00.000';
  const d2 = '2026-06-01T20:00:00.000';
  const d3 = '2026-12-20T22:00:00.000';

  test('своя как база — берётся облачная', () {
    final base = _movie({'a': (d1, 8, null)});
    final remote = _movie({'a': (d1, 9, d3)});
    final merged = mergeRecord3('m:dune', base, base, remote);
    expect(_scoreOf(merged, 'a'), 9);
  });

  test('облачная как база — берётся своя', () {
    final base = _movie({'a': (d1, 8, null)});
    final local = _movie({'a': (d1, 7, d3)});
    final merged = mergeRecord3('m:dune', base, local, base);
    expect(_scoreOf(merged, 'a'), 7);
  });

  test('обе стороны добавили разные просмотры — оба на месте', () {
    final base = _movie({'a': (d1, 8, null)});
    final local = _movie({'a': (d1, 8, null), 'b': (d2, 9, null)});
    final remote = _movie({'a': (d1, 8, null), 'c': (d3, 7, null)});
    final merged = mergeRecord3('m:dune', base, local, remote);
    expect(_viewIds(merged), ['a', 'b', 'c']);
  });

  test('удаление и чужая правка в одной записи', () {
    final base = _movie({'x': (d1, 8, null), 'y': (d2, 6, null)});
    // Телефон удалил X, коннектор поправил оценку Y.
    final local = _movie({'y': (d2, 6, null)});
    final remote = _movie({'x': (d1, 8, null), 'y': (d2, 9.5, d3)});
    final merged = mergeRecord3('m:dune', base, local, remote);
    expect(_viewIds(merged), ['y']);
    expect(_scoreOf(merged, 'y'), 9.5);
  });

  test('удаление в облаке доходит до телефона', () {
    final base = _movie({'x': (d1, 8, null), 'y': (d2, 6, null)});
    final local = _movie({'x': (d1, 8, null), 'y': (d2, 6, null)});
    final remote = _movie({'y': (d2, 6, null)});
    expect(_viewIds(mergeRecord3('m:dune', base, local, remote)), ['y']);
  });

  test('запись удалена в облаке, своя не менялась — удаляется', () {
    final base = _movie({'a': (d1, 8, null)});
    expect(mergeRecord3('m:dune', base, base, null), isNull);
  });

  test('запись удалена в облаке, но у себя правлена — остаётся своя', () {
    final base = _movie({'a': (d1, 8, null)});
    final local = _movie({'a': (d1, 8, null), 'b': (d3, 9, null)});
    expect(_viewIds(mergeRecord3('m:dune', base, local, null)), ['a', 'b']);
  });

  test('удалена у себя, облачная не менялась — удаляется', () {
    final base = _movie({'a': (d1, 8, null)});
    expect(mergeRecord3('m:dune', base, null, base), isNull);
  });

  test('серия, убранная у себя, не возвращается из облака', () {
    final base = _series({(1, 4): 8, (1, 5): 9});
    final local = _series({(1, 4): 8});
    final remote = _series({(1, 4): 8, (1, 5): 9, (1, 6): 9.5});
    final merged = mergeRecord3('s:mentalist', base, local, remote);
    expect(_episodeKeys(merged), ['1.4', '1.6']);
  });

  test('повтор серии, удалённый с одной стороны, не возвращается', () {
    final base = _series({(1, 1): 8}, rewatchesOfS1E1: {'r1': d2, 'r2': d3});
    final local = _series({(1, 1): 8}, rewatchesOfS1E1: {'r1': d2});
    final remote = _series(
      {(1, 1): 8, (1, 2): 9},
      rewatchesOfS1E1: {'r1': d2, 'r2': d3},
    );
    final merged = mergeRecord3('s:mentalist', base, local, remote)!;
    final first = (merged['episodes'] as List).cast<Map>().firstWhere(
      (e) => e['number'] == 1,
    );
    expect([for (final r in first['rewatchViews'] as List) r['id']], ['r1']);
    expect(_episodeKeys(merged), ['1.1', '1.2']);
  });

  test('устаревший счётчик пересмотров не достраивает просмотры', () {
    final base = _movie({'a': (d1, 8, null), 'b': (d2, 7, null)});
    // Коннектор удалил просмотр, но счётчик для старых версий не тронул.
    final remote = _movie({'a': (d1, 8, null)})..['rewatchCount'] = 1;
    final local = _movie({
      'a': (d1, 8, null),
      'b': (d2, 7, null),
      'c': (d3, 9, null),
    })..['rewatchCount'] = 2;
    expect(_viewIds(mergeRecord3('m:dune', base, local, remote)), ['a', 'c']);
  });

  test('первый круг без базы — объединение', () {
    final local = _movie({'a': (d1, 8, null)});
    final remote = _movie({'b': (d2, 9, null)});
    expect(_viewIds(mergeRecord3('m:dune', null, local, remote)), ['a', 'b']);
  });

  test('отпечаток не зависит от порядка ключей', () {
    expect(
      recordFingerprint({'a': 1, 'b': {'c': 2, 'd': 3}}),
      recordFingerprint({'b': {'d': 3, 'c': 2}, 'a': 1}),
    );
    expect(
      recordFingerprint({'a': 1}),
      isNot(recordFingerprint({'a': 2})),
    );
  });
}
