import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/api_config.dart';
import 'tmdb_service.dart';

/// Кадры серий для строк ленты «Просмотрено».
///
/// Кадр — чужие данные, как факты: в библиотеку, копию и проекцию друзьям он
/// не идёт, а лежит в SharedPreferences по сезону (`eps.<tvId>.<сезон>`).
/// Лента рисует кадры из кэша сразу, в сеть ходит только за сезоном, которого
/// ещё нет. Сезон, где у части серий кадра нет (TMDB дорисовывает их свежим
/// сериям позже), перепроверяется раз в неделю.
class EpisodeStills extends ChangeNotifier {
  EpisodeStills._();
  static final EpisodeStills instance = EpisodeStills._();

  static const String _prefix = 'eps.';
  static const Duration _recheck = Duration(days: 7);

  /// Сезон (`tvId.сезон`) → номер серии → путь кадра в TMDB.
  final Map<String, Map<int, String>> _paths = {};

  /// Сезоны, где кадров не хватает и неделя прошла: пора спросить снова.
  final Set<String> _stale = {};

  /// Сезоны, за которыми уже ходили в этот запуск: сбой сети или сериал без
  /// TMDB не должны слать запрос на каждую перерисовку ленты.
  final Set<String> _asked = {};

  /// Поднять кэш в память до первого кадра, чтобы лента не мигала заглушками.
  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    for (final key in prefs.getKeys()) {
      if (!key.startsWith(_prefix)) continue;
      final raw = prefs.getString(key);
      if (raw == null) continue;
      _readSeason(key.substring(_prefix.length), raw);
    }
  }

  /// Адрес мелкого кадра серии или null, если кадра пока нет.
  String? urlOf(int tvId, int season, int number) {
    final path = _paths['$tvId.$season']?[number];
    return path == null ? null : '${ApiConfig.tmdbStillSmallBase}$path';
  }

  /// Нужны кадры сезона: сходить за ними, если в кэше их нет или они устарели.
  /// Когда кадры придут, слушатели перерисуются.
  void want(int tvId, int season) {
    final key = '$tvId.$season';
    final known = _paths.containsKey(key) && !_stale.contains(key);
    if (known || _asked.contains(key)) return;
    _asked.add(key);
    _fetch(tvId, season, key);
  }

  Future<void> _fetch(int tvId, int season, String key) async {
    final episodes = await TmdbService.episodesOf(tvId, season);
    // Пустой ответ — сбой или сезона нет: старый кэш не трогаем.
    if (episodes.isEmpty) return;

    final paths = <int, String>{};
    for (final episode in episodes) {
      final url = episode.stillUrl;
      if (url == null || !url.startsWith(ApiConfig.tmdbBackdropBase)) continue;
      paths[episode.number] = url.substring(ApiConfig.tmdbBackdropBase.length);
    }
    final complete = paths.length == episodes.length;

    _paths[key] = paths;
    if (complete) {
      _stale.remove(key);
    } else {
      _stale.add(key);
    }
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      '$_prefix$key',
      jsonEncode({
        'at': DateTime.now().toIso8601String(),
        if (complete) 'full': true,
        's': {for (final entry in paths.entries) '${entry.key}': entry.value},
      }),
    );
  }

  void _readSeason(String key, String raw) {
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      final stills = json['s'] as Map<String, dynamic>? ?? const {};
      _paths[key] = {
        for (final entry in stills.entries)
          if (int.tryParse(entry.key) != null && entry.value is String)
            int.parse(entry.key): entry.value as String,
      };
      final savedAt = DateTime.tryParse(json['at'] as String? ?? '');
      final old =
          savedAt == null || DateTime.now().difference(savedAt) > _recheck;
      if (json['full'] != true && old) _stale.add(key);
    } catch (e) {
      debugPrint('episode stills $key: $e');
    }
  }

  /// Пора ли спросить TMDB о сезоне снова.
  @visibleForTesting
  bool isStale(int tvId, int season) => _stale.contains('$tvId.$season');

  /// Только для тестов: забыть всё, что лежит в памяти.
  @visibleForTesting
  void debugReset() {
    _paths.clear();
    _stale.clear();
    _asked.clear();
  }
}
