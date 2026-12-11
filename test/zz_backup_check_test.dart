import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadr/services/movie_repository.dart';
import 'package:kadr/services/sync/sync_merge.dart';

void main() {
  test('бэкап 11.10', () {
    final raw = jsonDecode(File('/home/alelx/Загрузки/AyuGram Desktop/kadr_auto_20261011_142316.json').readAsStringSync()) as Map<String, dynamic>;
    final repo = MovieRepository.detached(raw);
    print('фильмов ${repo.movies.length}, просмотренных ${repo.movies.where((m) => m.isWatched).length}, watched ${repo.watched.length}');
    final l = (raw['lists'] as List).first as Map;
    final u = (l['movieUuids'] as List).first;
    print('uuid из списка $u, есть в базе: ${repo.byUuid('$u') != null}; пример uuid фильма ${repo.movies.first.uuid}');
    final once = repo.toJson();
    final merged = mergeSnapshots(repo.buildSyncSnapshot(), repo.buildSyncSnapshot(), SyncStats());
    final m2 = MovieRepository.detached(merged).toJson();
    for (final k in once.keys) {
      if (jsonEncode(once[k]) != jsonEncode(m2[k])) {
        print('ключ $k различается');
        if (once[k] is List) {
          final a = once[k] as List, b = m2[k] as List;
          print('  длина ${a.length} / ${b.length}');
          for (var i = 0; i < a.length && i < b.length; i++) {
            if (jsonEncode(a[i]) != jsonEncode(b[i])) {
              final x = a[i] as Map, y = b[i] as Map;
              for (final kk in {...x.keys, ...y.keys}) {
                if (jsonEncode(x[kk]) != jsonEncode(y[kk])) print('  [$i] поле $kk: ${jsonEncode(x[kk]).substring(0, jsonEncode(x[kk]).length.clamp(0, 120))} → ${jsonEncode(y[kk]).substring(0, jsonEncode(y[kk]).length.clamp(0, 120))}');
              }
              break;
            }
          }
        }
      }
    }
  });
}
