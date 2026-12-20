import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kadr/models/library_entry.dart';
import 'package:kadr/services/cloud/cloud_merge.dart';
import 'package:kadr/services/movie_repository.dart';

/// Записи, которые пишет коннектор Claude (`server/src/library_model.js`).
/// Пересобрать: `node server/tool/make_cloud_fixtures.mjs`. Тест сверяет, что
/// приложение читает их так, как записало бы само.
Map<String, dynamic> _fixture(String name) =>
    jsonDecode(File('test/fixtures/cloud/$name.json').readAsStringSync())
        as Map<String, dynamic>;

void main() {
  test('фильм: два просмотра, оценка до просмотра переехала, черновик рецензии', () async {
    final repo = MovieRepository.detached({});
    await repo.applyCloudRecords({'m:dune': _fixture('movie')});
    final movie = repo.byUuid('dune')!;

    expect(movie.viewings.length, 2);
    final ordered = movie.orderedViewings;
    expect(ordered.first.score, 7);
    expect(ordered.last.score, 9.5);
    expect(ordered.last.diary?.note, 'в кино');
    expect(ordered.last.editedAt, isNotNull);
    expect(movie.currentScore, 9.5);
    expect(movie.score, isNull);
    expect(movie.status, LibraryStatus.watched);
    expect(movie.rewatchCount, 1);
    expect(movie.review, 'Песок, **много песка**.');
    expect(movie.reviewMeta?.draft, isTrue);
    for (final v in movie.viewings) {
      expect(v.id, matches(RegExp(r'^v[0-9a-z]+$')));
    }
  });

  test('сериал: пересмотр не затёр первый, удалённый первый уступил место повтору', () async {
    final repo = MovieRepository.detached({});
    await repo.applyCloudRecords({'s:tmdb-tv-5920': _fixture('series')});
    final series = repo.seriesById('tmdb-tv-5920')!;

    final e16 = series.watchedEpisode(1, 16)!;
    expect(e16.watchedAt, DateTime(2026, 12, 21, 10));
    expect(e16.score, 8);
    expect(e16.vid, startsWith('v'));
    expect(e16.rewatchViews.length, 1);
    expect(e16.rewatchViews.single.score, 7);
    expect(e16.rewatchViews.single.date, DateTime(2026, 12, 21, 11, 30));
    expect(e16.views.length, 2);

    final e17 = series.watchedEpisode(1, 17)!;
    expect(e17.watchedAt, DateTime(2026, 12, 21, 10, 45));
    expect(e17.score, 9);
    expect(e17.vid, 'f');
    expect(series.episodes.length, 2);
  });

  test('запись коннектора переживает круг модели без лишних правок', () async {
    for (final (key, name) in [('m:dune', 'movie'), ('s:tmdb-tv-5920', 'series')]) {
      final repo = MovieRepository.detached({});
      await repo.applyCloudRecords({key: _fixture(name)});
      final once = repo.cloudRecord(key)!;
      await repo.applyCloudRecords({key: once});
      expect(
        recordFingerprint(repo.cloudRecord(key)!),
        recordFingerprint(once),
        reason: name,
      );
    }
  });
}
