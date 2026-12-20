import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../models/library_entry.dart';
import '../sync/sync_merge.dart';

/// Слияние одной записи облака с тремя сторонами: [base] — версия записи,
/// какой её последний раз видели в облаке, [local] — своя, [remote] — нынешняя
/// облачная. null у стороны значит «записи нет».
///
/// Обычное слияние синка только складывает, и удалённое возвращается. Здесь
/// база показывает, что было: просмотр или серия, которые были в базе и пропали
/// с одной стороны, удалены, если другая сторона их не правила. Так ловится
/// удаление любым путём в приложении и в коннекторе, а модель не нужно учить
/// надгробиям.
///
/// Возвращает итоговую запись или null, если запись удалена.
Map<String, dynamic>? mergeRecord3(
  String key,
  Map<String, dynamic>? base,
  Map<String, dynamic>? local,
  Map<String, dynamic>? remote,
) {
  final baseFp = base == null ? null : recordFingerprint(base);
  bool same(Map<String, dynamic> side) =>
      baseFp != null && recordFingerprint(side) == baseFp;

  if (local == null && remote == null) return null;
  // Удалена у себя: удаление побеждает, если облако её с тех пор не меняло.
  if (local == null) return same(remote!) ? null : remote;
  // Нет в облаке: без базы это новая своя, с базой — удалена в облаке.
  if (remote == null) {
    if (base == null) return local;
    return same(local) ? null : local;
  }
  if (same(local)) return remote;
  if (same(remote)) return local;
  if (recordFingerprint(local) == recordFingerprint(remote)) return local;

  final merged = _union(
    key,
    withoutRewatchCounters(local)!,
    withoutRewatchCounters(remote)!,
  );
  if (base == null) return merged;
  return _dropRemoved(key, base, local, remote, merged);
}

/// В облаке списки просмотров всегда полные, а счётчик `rewatchCount` —
/// только подпись для старых версий. Если правка (удаление просмотра,
/// коннектор) его не обновила, конструктор модели достроил бы по нему
/// просмотры без даты. Поэтому запись облака разбирается без счётчиков.
Map<String, dynamic>? withoutRewatchCounters(Map<String, dynamic>? record) {
  if (record == null) return null;
  final out = {...record}..remove('rewatchCount');
  final episodes = out['episodes'];
  if (episodes is List) {
    out['episodes'] = [
      for (final e in episodes)
        if (e is Map) ({...e.cast<String, dynamic>()}..remove('rewatchCount')),
    ];
  }
  return out;
}

/// Отпечаток записи: sha1 JSON с ключами по алфавиту, чтобы порядок полей не
/// давал ложной «правки».
String recordFingerprint(Map<String, dynamic> json) =>
    sha1.convert(utf8.encode(jsonEncode(_canonical(json)))).toString();

Object? _canonical(Object? value) {
  if (value is Map) {
    final keys = value.keys.map((k) => '$k').toList()..sort();
    return {for (final k in keys) k: _canonical(value[k])};
  }
  if (value is List) return [for (final v in value) _canonical(v)];
  return value;
}

/// Раздел снимка, в котором живёт запись с таким ключом.
String _section(String key) {
  if (key.startsWith('m:')) return 'movies';
  if (key.startsWith('s:')) return 'series';
  if (key.startsWith('l:')) return 'lists';
  return 'diary';
}

/// Объединение по правилам синка: просмотры по id, серии по номеру, у общего
/// более поздняя правка.
Map<String, dynamic> _union(
  String key,
  Map<String, dynamic> local,
  Map<String, dynamic> remote,
) {
  final section = _section(key);
  Map<String, dynamic> wrap(Map<String, dynamic> record) =>
      section == 'diary' ? {'diary': record} : {section: [record]};
  final merged = mergeSnapshots(wrap(local), wrap(remote), SyncStats());
  if (section == 'diary') {
    return (merged['diary'] as Map?)?.cast<String, dynamic>() ?? {};
  }
  return ((merged[section] as List).single as Map).cast<String, dynamic>();
}

Map<String, dynamic> _dropRemoved(
  String key,
  Map<String, dynamic> base,
  Map<String, dynamic> local,
  Map<String, dynamic> remote,
  Map<String, dynamic> merged,
) {
  switch (_section(key)) {
    case 'movies':
      final viewings = _removeGone(
        _byId(base['viewings']),
        _byId(local['viewings']),
        _byId(remote['viewings']),
        _mapList(merged['viewings']),
        (v) => '${v['id']}',
      );
      final out = {...merged, 'viewings': viewings}..remove('rewatchCount');
      return LibraryMovie.fromJson(out).toJson();
    case 'series':
      final baseEpisodes = _byEpisode(base['episodes']);
      final localEpisodes = _byEpisode(local['episodes']);
      final remoteEpisodes = _byEpisode(remote['episodes']);
      final episodes = _removeGone(
        baseEpisodes,
        localEpisodes,
        remoteEpisodes,
        _mapList(merged['episodes']),
        _episodeKey,
      );
      final cleaned = [
        for (final episode in episodes)
          _dropRemovedRewatches(
            episode,
            baseEpisodes[_episodeKey(episode)],
            localEpisodes[_episodeKey(episode)],
            remoteEpisodes[_episodeKey(episode)],
          ),
      ];
      return LibrarySeries.fromJson({...merged, 'episodes': cleaned}).toJson();
    default:
      // Списки и справочник дневника удаляются пометкой `deleted`, её слияние
      // переносит само.
      return merged;
  }
}

/// Повторы одной серии: тот же разбор, что и у просмотров фильма.
Map<String, dynamic> _dropRemovedRewatches(
  Map<String, dynamic> episode,
  Map<String, dynamic>? base,
  Map<String, dynamic>? local,
  Map<String, dynamic>? remote,
) {
  if (base == null) return episode;
  final rewatches = _removeGone(
    _byId(base['rewatchViews']),
    _byId(local?['rewatchViews']),
    _byId(remote?['rewatchViews']),
    _mapList(episode['rewatchViews']),
    (v) => '${v['id']}',
  );
  // Счётчик старых версий иначе достроил бы удалённые повторы без даты.
  final out = {...episode}..remove('rewatchCount');
  if (rewatches.isEmpty) {
    out.remove('rewatchViews');
  } else {
    out['rewatchViews'] = rewatches;
  }
  return out;
}

/// Оставляет из [merged] то, что не удалено: элемент базы, пропавший с одной
/// стороны, удалён, если на другой он такой же, как в базе. Правленый другой
/// стороной остаётся: правка свежее удаления по смыслу.
List<Map<String, dynamic>> _removeGone(
  Map<String, Map<String, dynamic>> base,
  Map<String, Map<String, dynamic>> local,
  Map<String, Map<String, dynamic>> remote,
  List<Map<String, dynamic>> merged,
  String Function(Map<String, dynamic>) keyOf,
) {
  final removed = <String>{};
  for (final entry in base.entries) {
    final inLocal = local[entry.key], inRemote = remote[entry.key];
    final baseFp = recordFingerprint(entry.value);
    if (inLocal == null &&
        (inRemote == null || recordFingerprint(inRemote) == baseFp)) {
      removed.add(entry.key);
    }
    if (inRemote == null &&
        (inLocal == null || recordFingerprint(inLocal) == baseFp)) {
      removed.add(entry.key);
    }
  }
  return [
    for (final item in merged)
      if (!removed.contains(keyOf(item))) item,
  ];
}

String _episodeKey(Map<String, dynamic> episode) =>
    '${episode['season']}.${episode['number']}';

Map<String, Map<String, dynamic>> _byId(dynamic list) => {
  for (final item in _mapList(list)) '${item['id']}': item,
};

Map<String, Map<String, dynamic>> _byEpisode(dynamic list) => {
  for (final item in _mapList(list)) _episodeKey(item): item,
};

List<Map<String, dynamic>> _mapList(dynamic value) => value is List
    ? [for (final item in value) if (item is Map) item.cast<String, dynamic>()]
    : const [];
