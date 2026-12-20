import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/api_config.dart';
import '../l10n/locale_controller.dart';
import 'tmdb_service.dart';

/// Кадры и названия серий для строк ленты «Просмотрено».
///
/// Это чужие данные, как факты: в библиотеку, копию и проекцию друзьям они
/// не идут, а лежат в SharedPreferences по сезону (`eps.<tvId>.<сезон>`).
/// Лента берёт их из кэша сразу, в сеть ходит только за сезоном, которого ещё
/// нет. Сезон перепрашивается, когда сменился язык (названия на языке
/// интерфейса) и когда у части серий нет кадра, а с прошлого раза прошла
/// неделя: свежим сериям TMDB дорисовывает кадры позже.
class EpisodeCache extends ChangeNotifier {
  EpisodeCache._();
  static final EpisodeCache instance = EpisodeCache._();

  static const String _prefix = 'eps.';
  static const Duration _recheck = Duration(days: 7);

  /// Сезон (`tvId.сезон`) → номер серии → путь кадра в TMDB.
  final Map<String, Map<int, String>> _stills = {};

  /// Сезон → номер серии → название. Заглушки TMDB вида «Эпизод 5» сюда не
  /// попадают: номер и так стоит в строке.
  final Map<String, Map<int, String>> _names = {};

  /// Сезон → язык, на котором записаны названия.
  final Map<String, String> _language = {};

  /// Сезоны, где кадров не хватает и неделя прошла.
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
  String? stillOf(int tvId, int season, int number) {
    final path = _stills['$tvId.$season']?[number];
    return path == null ? null : '${ApiConfig.tmdbStillSmallBase}$path';
  }

  /// Название серии или null, если его нет или TMDB знает только номер.
  String? nameOf(int tvId, int season, int number) =>
      _names['$tvId.$season']?[number];

  /// Нужны кадры и названия сезона: сходить за ними, если в кэше их нет или
  /// они устарели. Когда данные придут, слушатели перерисуются.
  void want(int tvId, int season) {
    final key = '$tvId.$season';
    if (_asked.contains(key) || _isFresh(key)) return;
    _asked.add(key);
    _fetch(tvId, season, key);
  }

  bool _isFresh(String key) =>
      _stills.containsKey(key) &&
      !_stale.contains(key) &&
      _language[key] == LocaleController.instance.tmdbLanguage;

  Future<void> _fetch(int tvId, int season, String key) async {
    final language = LocaleController.instance.tmdbLanguage;
    final episodes = await TmdbService.episodesOf(tvId, season);
    // Пустой ответ — сбой или сезона нет: старый кэш не трогаем.
    if (episodes.isEmpty) return;

    final stills = <int, String>{};
    final names = <int, String>{};
    for (final episode in episodes) {
      final url = episode.stillUrl;
      if (url != null && url.startsWith(ApiConfig.tmdbBackdropBase)) {
        stills[episode.number] =
            url.substring(ApiConfig.tmdbBackdropBase.length);
      }
      final name = episode.name.trim();
      if (name.isNotEmpty && !isPlaceholderEpisodeName(name)) {
        names[episode.number] = name;
      }
    }
    final complete = stills.length == episodes.length;

    _stills[key] = stills;
    _names[key] = names;
    _language[key] = language;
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
        'l': language,
        's': {for (final entry in stills.entries) '${entry.key}': entry.value},
        'n': {for (final entry in names.entries) '${entry.key}': entry.value},
      }),
    );
  }

  void _readSeason(String key, String raw) {
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      _stills[key] = _numbered(json['s']);
      _names[key] = _numbered(json['n']);
      final language = json['l'];
      if (language is String) _language[key] = language;
      final savedAt = DateTime.tryParse(json['at'] as String? ?? '');
      final old =
          savedAt == null || DateTime.now().difference(savedAt) > _recheck;
      if (json['full'] != true && old) _stale.add(key);
    } catch (e) {
      debugPrint('episode cache $key: $e');
    }
  }

  static Map<int, String> _numbered(dynamic raw) => {
    if (raw is Map)
      for (final entry in raw.entries)
        if (int.tryParse('${entry.key}') != null && entry.value is String)
          int.parse('${entry.key}'): entry.value as String,
  };

  /// Пора ли спросить TMDB о сезоне снова.
  @visibleForTesting
  bool needsFetch(int tvId, int season) => !_isFresh('$tvId.$season');

  /// Только для тестов: забыть всё, что лежит в памяти.
  @visibleForTesting
  void debugReset() {
    _stills.clear();
    _names.clear();
    _language.clear();
    _stale.clear();
    _asked.clear();
  }
}

/// Название-заглушка TMDB: у серии без перевода он пишет «Эпизод 5»,
/// «Episode 5», «Folge 5» на языке запроса. В строке это повтор номера.
bool isPlaceholderEpisodeName(String name) => RegExp(
  r'^(эпизод|серия|episode|folge|épisode|episodio|episódio|ep\.?)\s*\d+$',
  caseSensitive: false,
  unicode: true,
).hasMatch(name.trim());
