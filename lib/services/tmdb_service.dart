import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../l10n/locale_controller.dart';
import '../models/library_entry.dart' show SeriesAir;
import 'api_keys.dart';
import 'movie_source.dart';

/// Краткая карточка фильма из TMDB (для лент «Обзор»/«В кино»).
class TmdbMovie {
  final int id;
  final String title; // русское (ru-RU)
  final String? originalTitle;
  final String? posterUrl;
  final String? backdropUrl;
  final int? year;
  final double? rating;
  final String? overview;

  const TmdbMovie({
    required this.id,
    required this.title,
    this.originalTitle,
    this.posterUrl,
    this.backdropUrl,
    this.year,
    this.rating,
    this.overview,
  });

  factory TmdbMovie.fromJson(Map<String, dynamic> j) {
    final rel = j['release_date'] as String? ?? '';
    final poster = j['poster_path'] as String?;
    final backdrop = j['backdrop_path'] as String?;
    return TmdbMovie(
      id: (j['id'] as num).toInt(),
      title: (j['title'] as String?)?.isNotEmpty == true
          ? j['title'] as String
          : (j['original_title'] as String? ?? ''),
      originalTitle: j['original_title'] as String?,
      posterUrl: poster != null ? '${ApiConfig.tmdbImageBase}$poster' : null,
      backdropUrl: backdrop != null
          ? '${ApiConfig.tmdbBackdropBase}$backdrop'
          : null,
      year: rel.length >= 4 ? int.tryParse(rel.substring(0, 4)) : null,
      rating: (j['vote_average'] as num?)?.toDouble(),
      overview: j['overview'] as String?,
    );
  }
}

/// Актёр в деталях фильма.
class TmdbCast {
  final int id;
  final String name;
  final String? character;
  final String? photoUrl;
  const TmdbCast({
    required this.id,
    required this.name,
    this.character,
    this.photoUrl,
  });
}

/// Жанр (id + название) — название кликабельно и ведёт в подборку по жанру.
class TmdbGenre {
  final int id;
  final String name;
  const TmdbGenre({required this.id, required this.name});
}

/// Краткая карточка сериала из TMDB (для ленты «Сериалы»).
class TmdbSeries {
  final int id;
  final String title; // русское (ru-RU)
  final String? originalTitle;
  final String? posterUrl;
  final String? backdropUrl;
  final int? year;
  final double? rating;
  final String? overview;

  const TmdbSeries({
    required this.id,
    required this.title,
    this.originalTitle,
    this.posterUrl,
    this.backdropUrl,
    this.year,
    this.rating,
    this.overview,
  });

  factory TmdbSeries.fromJson(Map<String, dynamic> j) {
    final rel = j['first_air_date'] as String? ?? '';
    final poster = j['poster_path'] as String?;
    final backdrop = j['backdrop_path'] as String?;
    return TmdbSeries(
      id: (j['id'] as num).toInt(),
      title: (j['name'] as String?)?.isNotEmpty == true
          ? j['name'] as String
          : (j['original_name'] as String? ?? ''),
      originalTitle: j['original_name'] as String?,
      posterUrl: poster != null ? '${ApiConfig.tmdbImageBase}$poster' : null,
      backdropUrl: backdrop != null
          ? '${ApiConfig.tmdbBackdropBase}$backdrop'
          : null,
      year: rel.length >= 4 ? int.tryParse(rel.substring(0, 4)) : null,
      rating: (j['vote_average'] as num?)?.toDouble(),
      overview: j['overview'] as String?,
    );
  }
}

/// Подробности фильма из TMDB (для карточки: бэкдроп, описание, жанры, актёры,
/// бюджет/сборы, режиссёр).
class TmdbDetails {
  final String? overview;
  final String? tagline;
  final String? backdropUrl;

  /// Постер ИЗ ЭТИХ ЖЕ деталей (по правильному tmdbId) — чтобы постер и бэкдроп
  /// были из одной сущности TMDB и не разъезжались (фикс «чужого постера»).
  final String? posterUrl;
  final String? director;
  final int? directorId;
  final String? imdbId;
  final List<TmdbGenre> genres;
  final int? budget;
  final int? revenue;
  final int? runtime;
  final List<TmdbCast> cast;

  /// Коллекция/франшиза, к которой принадлежит фильм (напр. «Гарри Поттер»).
  final int? collectionId;
  final String? collectionName;

  /// Страны производства (названия, ru).
  final List<String> countries;

  const TmdbDetails({
    this.overview,
    this.tagline,
    this.backdropUrl,
    this.posterUrl,
    this.director,
    this.directorId,
    this.imdbId,
    this.genres = const [],
    this.budget,
    this.revenue,
    this.runtime,
    this.cast = const [],
    this.collectionId,
    this.collectionName,
    this.countries = const [],
  });
}

/// Русские названия стран по ISO-3166-1 (частые). Фолбэк — англ. название TMDB.
const Map<String, String> kCountryRu = {
  'US': 'США',
  'GB': 'Великобритания',
  'RU': 'Россия',
  'FR': 'Франция',
  'DE': 'Германия',
  'IT': 'Италия',
  'ES': 'Испания',
  'JP': 'Япония',
  'KR': 'Южная Корея',
  'CN': 'Китай',
  'IN': 'Индия',
  'CA': 'Канада',
  'AU': 'Австралия',
  'BR': 'Бразилия',
  'MX': 'Мексика',
  'SE': 'Швеция',
  'NO': 'Норвегия',
  'DK': 'Дания',
  'FI': 'Финляндия',
  'NL': 'Нидерланды',
  'BE': 'Бельгия',
  'PL': 'Польша',
  'CZ': 'Чехия',
  'AT': 'Австрия',
  'CH': 'Швейцария',
  'IE': 'Ирландия',
  'PT': 'Португалия',
  'GR': 'Греция',
  'TR': 'Турция',
  'UA': 'Украина',
  'HK': 'Гонконг',
  'TW': 'Тайвань',
  'TH': 'Таиланд',
  'AR': 'Аргентина',
  'NZ': 'Новая Зеландия',
  'ZA': 'ЮАР',
  'IL': 'Израиль',
  'IS': 'Исландия',
  'HU': 'Венгрия',
  'RO': 'Румыния',
};

/// Карточка персоны для шапки экрана актёра: фото, биография, даты жизни.
class TmdbPerson {
  final int id;
  final String name;
  final String? biography;
  final String? photoUrl;
  final DateTime? birthday;
  final DateTime? deathday;
  final String? placeOfBirth;

  /// Крупное фото для шапки (h632). null, если фото у TMDB нет.
  final String? largePhotoUrl;

  /// Все фото человека у TMDB (h632), основное первым — листалка в шапке.
  final List<String> photos;

  /// Написания имени на других языках (`also_known_as`) — по ним ищем человека
  /// в базах, где имя записано иначе.
  final List<String> aliases;

  /// Основной род занятий из TMDB: `Acting`, `Directing`, `Writing`, …
  final String? department;

  const TmdbPerson({
    required this.id,
    required this.name,
    this.biography,
    this.photoUrl,
    this.birthday,
    this.deathday,
    this.placeOfBirth,
    this.largePhotoUrl,
    this.photos = const [],
    this.aliases = const [],
    this.department,
  });

  /// Полных лет на сегодня, а для умерших — на день смерти. null, если даты нет.
  int? get age {
    final b = birthday;
    if (b == null) return null;
    final end = deathday ?? DateTime.now();
    var years = end.year - b.year;
    final hadBirthday =
        end.month > b.month || (end.month == b.month && end.day >= b.day);
    if (!hadBirthday) years--;
    return years >= 0 ? years : null;
  }

  factory TmdbPerson.fromJson(Map<String, dynamic> j) {
    final profile = j['profile_path'] as String?;
    final bio = (j['biography'] as String?)?.trim();
    // Фото из `append_to_response=images`; основное — первым, без повтора.
    final paths = <String>{
      ?profile,
      for (final p in ((j['images'] as Map?)?['profiles'] as List? ?? []))
        if (p is Map && p['file_path'] is String) p['file_path'] as String,
    };
    return TmdbPerson(
      id: (j['id'] as num).toInt(),
      name: j['name'] as String? ?? '',
      biography: bio?.isNotEmpty == true ? bio : null,
      photoUrl: profile != null ? '${ApiConfig.tmdbProfileBase}$profile' : null,
      largePhotoUrl: profile != null
          ? '${ApiConfig.tmdbProfileLargeBase}$profile'
          : null,
      photos: [for (final p in paths) '${ApiConfig.tmdbProfileLargeBase}$p'],
      birthday: DateTime.tryParse(j['birthday'] as String? ?? ''),
      deathday: DateTime.tryParse(j['deathday'] as String? ?? ''),
      placeOfBirth: (j['place_of_birth'] as String?)?.trim(),
      aliases: [
        for (final a in (j['also_known_as'] as List? ?? []))
          if (a is String && a.trim().isNotEmpty) a.trim(),
      ],
      department: j['known_for_department'] as String?,
    );
  }
}

/// Строка результата поиска людей — минимум, чтобы выбрать нужного.
class TmdbPersonHit {
  final int id;
  final String name;
  final String? photoUrl;

  /// «Известен по» из `known_for`: без этого однофамильцев не различить.
  final List<String> knownFor;

  /// `known_for_department` TMDB: Acting, Directing, Writing…
  final String? department;

  const TmdbPersonHit({
    required this.id,
    required this.name,
    this.photoUrl,
    this.knownFor = const [],
    this.department,
  });
}

/// Страница общего поиска (`/search/multi`): фильмы и сериалы в порядке TMDB
/// и люди отдельно.
class TmdbMultiPage {
  /// [TmdbMovie] и [TmdbSeries] вперемешку, как их отсортировал TMDB.
  final List<Object> titles;
  final List<TmdbPersonHit> people;
  final int totalPages;

  /// Сколько людей стоит в выдаче выше первого фильма или сериала. TMDB
  /// сортирует по совпадению и популярности: если сверху люди, ищут
  /// человека, а не название.
  final int leadingPeople;

  const TmdbMultiPage({
    this.titles = const [],
    this.people = const [],
    this.totalPages = 0,
    this.leadingPeople = 0,
  });
}

/// Доп. данные сериала для шапки экрана: бэкдроп, описание, жанры.
class TmdbTvExtra {
  final String? backdropUrl;
  final String? posterUrl; // из тех же tv-деталей — фикс «чужого постера»
  final String? overview;
  final List<TmdbGenre> genres;
  final int? year;
  final List<TmdbCast> cast;

  /// Ближайшая ещё НЕ вышедшая серия (для раздела «Расписание»). null — сериал
  /// завершён или данных нет.
  final String? nextEpDate;
  final int? nextEpSeason;
  final int? nextEpNumber;
  final String? nextEpName;
  const TmdbTvExtra({
    this.backdropUrl,
    this.posterUrl,
    this.overview,
    this.genres = const [],
    this.year,
    this.cast = const [],
    this.nextEpDate,
    this.nextEpSeason,
    this.nextEpNumber,
    this.nextEpName,
  });
}

/// Сезон сериала (для навигации по сериям).
class TmdbSeason {
  final int number;
  final String name;
  final int episodeCount;

  /// Дата выхода сезона (первой серии), ISO `YYYY-MM-DD`. Нужна, чтобы не
  /// показывать сезоны, которые ещё не начали выходить.
  final String? airDate;
  const TmdbSeason({
    required this.number,
    required this.name,
    required this.episodeCount,
    this.airDate,
  });
}

/// Эпизод сериала из TMDB.
class TmdbEpisode {
  final int season;
  final int number;
  final String name;
  final String? airDate;
  final String? stillUrl;
  final int? runtime;
  final String? overview;
  const TmdbEpisode({
    required this.season,
    required this.number,
    required this.name,
    this.airDate,
    this.stillUrl,
    this.runtime,
    this.overview,
  });
}

/// Клиент TMDB (v4 Bearer). Бесплатно, без суточного лимита. Отдаёт русские
/// названия и постеры (`language=ru-RU`). Поиск фильма по названию+году.
class TmdbService {
  TmdbService._();

  // Геттер, а не final: токен вводит пользователь и может поменяться в настройках
  // — заголовки должны отражать текущее значение.
  static Map<String, String> get _headers => {
    'Authorization': 'Bearer ${ApiKeys.tmdbToken}',
    'accept': 'application/json',
  };

  /// Проверяет TMDB-токен лёгким запросом. true — валиден; false — неверный
  /// (401); null — не удалось проверить (нет сети) → не блокируем ввод офлайн.
  static Future<bool?> tokenWorks(String token) async {
    try {
      final resp = await http
          .get(
            Uri.parse('${ApiConfig.tmdbBase}/authentication'),
            headers: {
              'Authorization': 'Bearer ${token.trim()}',
              'accept': 'application/json',
            },
          )
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode == 200) return true;
      if (resp.statusCode == 401) return false;
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Все изображения фильма/сериала (кадры-бэкдропы и постеры) из TMDB — для
  /// выбора баннера/аватара из нескольких вариантов. Берём свой язык + англ. +
  /// без языка (нейтральные кадры без текста часто лучше для баннера).
  static Future<({List<String> backdrops, List<String> posters})> imagesOf(
    int id, {
    bool tv = false,
  }) async {
    try {
      final uri =
          Uri.parse(
            '${ApiConfig.tmdbBase}/${tv ? 'tv' : 'movie'}/$id/images',
          ).replace(
            queryParameters: {
              'include_image_language':
                  '${LocaleController.instance.code},en,null',
            },
          );
      final resp = await http
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode != 200) {
        return (backdrops: <String>[], posters: <String>[]);
      }
      final j = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
      List<String> urls(String key, String base) => [
        for (final e in (j[key] as List? ?? []))
          if ((e as Map)['file_path'] != null) '$base${e['file_path']}',
      ];
      return (
        backdrops: urls('backdrops', ApiConfig.tmdbBackdropBase),
        posters: urls('posters', ApiConfig.tmdbImageBase),
      );
    } catch (e) {
      debugPrint('tmdb imagesOf $id: $e');
      return (backdrops: <String>[], posters: <String>[]);
    }
  }

  /// Кэш подробностей в памяти (на сессию).
  static final Map<int, TmdbDetails> _detailsCache = {};

  /// Подробности фильма по tmdbId (описание, жанры, актёры, бюджет, бэкдроп).
  static Future<TmdbDetails?> details(int tmdbId) async {
    if (_detailsCache.containsKey(tmdbId)) return _detailsCache[tmdbId];
    try {
      final uri = Uri.parse('${ApiConfig.tmdbBase}/movie/$tmdbId').replace(
        queryParameters: {
          'language': LocaleController.instance.tmdbLanguage,
          'append_to_response': 'credits',
        },
      );
      final resp = await http
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode != 200) return null;
      final j = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
      final credits = j['credits'] as Map<String, dynamic>?;
      final castList = (credits?['cast'] as List? ?? []).take(16).map((c) {
        final m = c as Map<String, dynamic>;
        final photo = m['profile_path'] as String?;
        return TmdbCast(
          id: (m['id'] as num?)?.toInt() ?? 0,
          name: m['name'] as String? ?? '',
          character: m['character'] as String?,
          photoUrl: photo != null ? '${ApiConfig.tmdbProfileBase}$photo' : null,
        );
      }).toList();
      String? director;
      int? directorId;
      for (final c in (credits?['crew'] as List? ?? [])) {
        final m = c as Map<String, dynamic>;
        if (m['job'] == 'Director') {
          director = m['name'] as String?;
          directorId = (m['id'] as num?)?.toInt();
          break;
        }
      }
      final backdrop = j['backdrop_path'] as String?;
      final poster = j['poster_path'] as String?;
      final coll = j['belongs_to_collection'] as Map<String, dynamic>?;
      final countries = [
        for (final c in (j['production_countries'] as List? ?? []))
          kCountryRu[(c as Map<String, dynamic>)['iso_3166_1']] ??
              (c['name'] as String? ?? ''),
      ].where((s) => s.isNotEmpty).toList();
      final details = TmdbDetails(
        collectionId: (coll?['id'] as num?)?.toInt(),
        collectionName: coll?['name'] as String?,
        countries: countries,
        overview: j['overview'] as String?,
        imdbId: j['imdb_id'] as String?,
        tagline: (j['tagline'] as String?)?.isNotEmpty == true
            ? j['tagline'] as String
            : null,
        backdropUrl: backdrop != null
            ? '${ApiConfig.tmdbBackdropBase}$backdrop'
            : null,
        posterUrl: poster != null ? '${ApiConfig.tmdbImageBase}$poster' : null,
        director: director,
        directorId: directorId,
        genres: [
          for (final g in (j['genres'] as List? ?? []))
            TmdbGenre(
              id: ((g as Map<String, dynamic>)['id'] as num?)?.toInt() ?? 0,
              name: g['name'] as String? ?? '',
            ),
        ].where((g) => g.name.isNotEmpty).toList(),
        budget: (j['budget'] as num?)?.toInt(),
        revenue: (j['revenue'] as num?)?.toInt(),
        runtime: (j['runtime'] as num?)?.toInt(),
        cast: castList,
      );
      _detailsCache[tmdbId] = details;
      return details;
    } catch (e) {
      debugPrint('tmdb details $tmdbId error: $e');
      return null;
    }
  }

  /// Локализованное название по tmdbId в текущем языке интерфейса. Лёгкий
  /// запрос (без append) — для пере-локализации библиотеки при смене языка.
  /// Возвращает название или null (нет ключа/лимит/сеть/не найдено).
  static Future<String?> localizedTitle(
    int tmdbId, {
    required bool isTv,
  }) async {
    try {
      final path = isTv ? 'tv' : 'movie';
      final uri = Uri.parse('${ApiConfig.tmdbBase}/$path/$tmdbId').replace(
        queryParameters: {'language': LocaleController.instance.tmdbLanguage},
      );
      final resp = await http
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode != 200) return null;
      final j = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
      final t = (isTv ? j['name'] : j['title']) as String?;
      return (t != null && t.trim().isNotEmpty) ? t.trim() : null;
    } catch (e) {
      debugPrint('tmdb localizedTitle $tmdbId error: $e');
      return null;
    }
  }

  /// Кэш частей коллекций (на сессию).
  static final Map<int, List<TmdbMovie>> _collectionCache = {};

  /// Части коллекции/франшизы по id, по порядку выхода (ранние сверху).
  static Future<List<TmdbMovie>> collection(int collectionId) async {
    if (_collectionCache.containsKey(collectionId)) {
      return _collectionCache[collectionId]!;
    }
    try {
      final uri = Uri.parse('${ApiConfig.tmdbBase}/collection/$collectionId')
          .replace(
            queryParameters: {
              'language': LocaleController.instance.tmdbLanguage,
            },
          );
      final resp = await http
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode != 200) return [];
      final j = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
      final parts =
          (j['parts'] as List? ?? [])
              .map((e) => TmdbMovie.fromJson(e as Map<String, dynamic>))
              .toList()
            ..sort((a, b) => (a.year ?? 9999).compareTo(b.year ?? 9999));
      _collectionCache[collectionId] = parts;
      return parts;
    } catch (e) {
      debugPrint('tmdb collection $collectionId error: $e');
      return [];
    }
  }

  /// Популярное сейчас (лента «Обзор»). Пагинируется для бесконечной ленты.
  static Future<List<TmdbMovie>> trending({int page = 1}) => _list(
    '/trending/movie/week',
    {'language': LocaleController.instance.tmdbLanguage, 'page': '$page'},
  );

  /// Сейчас в кино (лента «В кино»).
  static Future<List<TmdbMovie>> nowPlaying({int page = 1}) =>
      _list('/movie/now_playing', {
        'language': LocaleController.instance.tmdbLanguage,
        'region': LocaleController.instance.tmdbRegion,
        'page': '$page',
      });

  /// Рекомендации TMDB к конкретному фильму (основа ленты «Похоже на твой вкус»).
  static Future<List<TmdbMovie>> recommendations(int tmdbId, {int page = 1}) =>
      _list('/movie/$tmdbId/recommendations', {
        'language': LocaleController.instance.tmdbLanguage,
        'page': '$page',
      });

  /// Поиск фильмов по всей базе TMDB (для общего поиска в «Обзор»/«В кино»).
  /// Не отбрасываем результаты без постера — у поиска важна полнота
  /// (Poster рисует заглушку).
  static Future<List<TmdbMovie>> searchMovies(String query, {int page = 1}) {
    final q = query.trim();
    if (q.isEmpty) return Future.value([]);
    return _list('/search/movie', {
      'language': LocaleController.instance.tmdbLanguage,
      'include_adult': 'true',
      'query': q,
      'page': '$page',
    }, requirePoster: false);
  }

  /// Ищет название сразу среди фильмов и сериалов (`/search/multi`).
  ///
  /// Нужно для ссылок внутри биографии: из текста известно только название, а
  /// «Острые козырьки» должны открыться экраном сериала, а не карточкой фильма.
  /// [year] лишь подсказка — у наград год вручения не совпадает с годом фильма,
  /// поэтому точное совпадение названия важнее.
  static Future<({TmdbMovie? movie, TmdbSeries? series})> searchAny(
    String query, {
    int? year,
  }) async {
    final q = query.trim();
    if (q.isEmpty) return (movie: null, series: null);
    try {
      final uri = Uri.parse('${ApiConfig.tmdbBase}/search/multi').replace(
        queryParameters: {
          'language': LocaleController.instance.tmdbLanguage,
          'include_adult': 'true',
          'query': q,
          'page': '1',
        },
      );
      final resp = await http
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode != 200) return (movie: null, series: null);
      final j = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
      final results = (j['results'] as List? ?? [])
          .cast<Map<String, dynamic>>();

      String norm(String s) => s
          .toLowerCase()
          .replaceAll('ё', 'е')
          .replaceAll(RegExp(r'[^0-9a-zа-я]+'), '');
      final wanted = norm(q);

      Map<String, dynamic>? best;
      var bestScore = -1;
      for (final r in results) {
        final type = r['media_type'] as String?;
        if (type != 'movie' && type != 'tv') continue;
        final names = {
          norm(r['title'] as String? ?? ''),
          norm(r['name'] as String? ?? ''),
          norm(r['original_title'] as String? ?? ''),
          norm(r['original_name'] as String? ?? ''),
        }..remove('');
        final date =
            (r['release_date'] ?? r['first_air_date']) as String? ?? '';
        final y = date.length >= 4 ? int.tryParse(date.substring(0, 4)) : null;
        var score = 0;
        if (names.contains(wanted)) score += 6;
        if (names.any((n) => n.contains(wanted) || wanted.contains(n))) {
          score += 2;
        }
        if (year != null && y != null && (y - year).abs() <= 1) score += 3;
        if (r['poster_path'] != null) score += 1;
        if (score > bestScore) {
          bestScore = score;
          best = r;
        }
      }
      if (best == null || bestScore <= 0) return (movie: null, series: null);
      return best['media_type'] == 'tv'
          ? (movie: null, series: TmdbSeries.fromJson(best))
          : (movie: TmdbMovie.fromJson(best), series: null);
    } catch (e) {
      debugPrint('tmdb searchAny "$q": $e');
      return (movie: null, series: null);
    }
  }

  static String get _today => DateTime.now().toIso8601String().split('T').first;

  /// Подборка фильмов с фильтрами: жанр, год, сортировка. Используется и для
  /// страницы жанра, и для фильтров в «Обзоре»/«В кино».
  /// [nowPlayingWindow] — ограничить прокатным окном (последние ~1.5 месяца).
  static Future<List<TmdbMovie>> discoverMovies({
    int page = 1,
    int? genreId,
    int? year,
    String sortBy = 'popularity.desc',
    bool nowPlayingWindow = false,
  }) {
    final byRating = sortBy.startsWith('vote_average');
    final byDate = sortBy.startsWith('primary_release_date');
    final window = nowPlayingWindow && year == null;
    final from = DateTime.now().subtract(const Duration(days: 45));
    return _list('/discover/movie', {
      'language': LocaleController.instance.tmdbLanguage,
      'sort_by': sortBy,
      'page': '$page',
      if (genreId != null) 'with_genres': '$genreId',
      if (year != null) 'primary_release_year': '$year',
      // Отсечь мусор без голосов при сортировке по рейтингу.
      if (byRating) 'vote_count.gte': '200',
      if (!byRating && genreId != null && !window) 'vote_count.gte': '40',
      // «Новинки» — только уже вышедшее.
      if (byDate) 'primary_release_date.lte': _today,
      if (window) ...{
        'primary_release_date.gte': from.toIso8601String().split('T').first,
        'primary_release_date.lte': _today,
        'with_release_type': '2|3',
      },
    });
  }

  /// Подборка сериалов с фильтрами (жанр, год, сортировка).
  static Future<List<TmdbSeries>> discoverTv({
    int page = 1,
    int? genreId,
    int? year,
    String sortBy = 'popularity.desc',
  }) {
    final byRating = sortBy.startsWith('vote_average');
    final byDate = sortBy.startsWith('first_air_date');
    return _listTv('/discover/tv', {
      'language': LocaleController.instance.tmdbLanguage,
      'sort_by': sortBy,
      'page': '$page',
      if (genreId != null) 'with_genres': '$genreId',
      if (year != null) 'first_air_date_year': '$year',
      if (byRating) 'vote_count.gte': '150',
      if (byDate) 'first_air_date.lte': _today,
    });
  }

  /// Кэш карточек персон в памяти (на сессию).
  static final Map<int, TmdbPerson?> _personCache = {};

  /// Карточка персоны: фото, биография, даты жизни.
  ///
  /// На своём языке биографии у TMDB часто нет — тогда добираем английскую,
  /// пустая шапка хуже английского текста.
  static Future<TmdbPerson?> personDetails(int personId) async {
    if (_personCache.containsKey(personId)) return _personCache[personId];
    try {
      Future<Map<String, dynamic>?> fetch(String lang) async {
        final uri = Uri.parse('${ApiConfig.tmdbBase}/person/$personId')
            .replace(
              queryParameters: {
                'language': lang,
                // Фото для листалки в шапке — тем же запросом.
                'append_to_response': 'images',
              },
            );
        final resp = await http
            .get(uri, headers: _headers)
            .timeout(const Duration(seconds: 12));
        if (resp.statusCode != 200) return null;
        return jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
      }

      final lang = LocaleController.instance.tmdbLanguage;
      final j = await fetch(lang);
      if (j == null) return null;
      var person = TmdbPerson.fromJson(j);
      if (person.biography == null && !lang.startsWith('en')) {
        final en = await fetch('en-US');
        if (en != null) {
          final fallback = TmdbPerson.fromJson(en);
          if (fallback.biography != null) {
            person = TmdbPerson(
              id: person.id,
              name: person.name,
              biography: fallback.biography,
              photoUrl: person.photoUrl,
              birthday: person.birthday,
              deathday: person.deathday,
              placeOfBirth: person.placeOfBirth ?? fallback.placeOfBirth,
              largePhotoUrl: person.largePhotoUrl,
              photos: person.photos,
              aliases: {...person.aliases, ...fallback.aliases}.toList(),
              department: person.department,
            );
          }
        }
      }
      _personCache[personId] = person;
      return person;
    } catch (e) {
      debugPrint('tmdb person $personId error: $e');
      return null;
    }
  }

  /// Поиск людей по имени — для фильтра библиотеки по актёру.
  static Future<List<TmdbPersonHit>> searchPeople(String query) async {
    final q = query.trim();
    if (q.isEmpty) return [];
    try {
      final uri = Uri.parse('${ApiConfig.tmdbBase}/search/person').replace(
        queryParameters: {
          'query': q,
          'language': LocaleController.instance.tmdbLanguage,
          'include_adult': 'false',
        },
      );
      final resp = await http
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode != 200) return [];
      return parsePeople(
        jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>,
      );
    } catch (e) {
      debugPrint('tmdb search person error: $e');
      return [];
    }
  }

  /// Разбор `/search/person`. Порядок TMDB (по популярности) сохраняем, а
  /// записи без имени или id выбрасываем — выбирать из пустой строки нельзя.
  static List<TmdbPersonHit> parsePeople(Map<String, dynamic> data) {
    final out = <TmdbPersonHit>[];
    for (final r in (data['results'] as List? ?? [])) {
      if (r is! Map) continue;
      final hit = _personHit(r.cast<String, dynamic>());
      if (hit != null) out.add(hit);
    }
    return out;
  }

  static TmdbPersonHit? _personHit(Map<String, dynamic> j) {
    final id = (j['id'] as num?)?.toInt();
    final name = (j['name'] as String?)?.trim();
    if (id == null || name == null || name.isEmpty) return null;
    final photo = j['profile_path'] as String?;
    final known = <String>[];
    for (final k in (j['known_for'] as List? ?? [])) {
      if (k is! Map) continue;
      // У фильма название в `title`, у сериала — в `name`.
      final t = ((k['title'] ?? k['name']) as String?)?.trim();
      if (t != null && t.isNotEmpty) known.add(t);
    }
    return TmdbPersonHit(
      id: id,
      name: name,
      photoUrl: photo != null ? '${ApiConfig.tmdbProfileBase}$photo' : null,
      knownFor: known,
      department: j['known_for_department'] as String?,
    );
  }

  /// Общий поиск по фильмам, сериалам и людям одним запросом
  /// (`/search/multi`). Сетевой сбой пробрасывается, как у лент: выдача
  /// покажет «нет соединения» с повтором, а не «ничего не найдено».
  static Future<TmdbMultiPage> searchMulti(String query, {int page = 1}) async {
    final q = query.trim();
    if (q.isEmpty) return const TmdbMultiPage();
    final uri = Uri.parse('${ApiConfig.tmdbBase}/search/multi').replace(
      queryParameters: {
        'language': LocaleController.instance.tmdbLanguage,
        // Как у поиска фильмов: полнота важнее, людей «18+» отсеем ниже.
        'include_adult': 'true',
        'query': q,
        'page': '$page',
      },
    );
    final http.Response resp;
    try {
      resp = await http
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 12));
    } catch (e) {
      debugPrint('tmdb search multi "$q": $e');
      rethrow;
    }
    if (resp.statusCode != 200) return const TmdbMultiPage();
    return parseMulti(
      jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>,
    );
  }

  /// Разбор `/search/multi`: фильмы и сериалы в одном списке в порядке TMDB,
  /// люди отдельно. Людей из взрослой категории не показываем.
  static TmdbMultiPage parseMulti(Map<String, dynamic> data) {
    final titles = <Object>[];
    final people = <TmdbPersonHit>[];
    var leading = 0;
    for (final r in (data['results'] as List? ?? [])) {
      if (r is! Map) continue;
      final j = r.cast<String, dynamic>();
      if (j['id'] is! num) continue;
      switch (j['media_type']) {
        case 'movie':
          titles.add(TmdbMovie.fromJson(j));
        case 'tv':
          titles.add(TmdbSeries.fromJson(j));
        case 'person':
          if (j['adult'] == true) continue;
          final hit = _personHit(j);
          if (hit == null) continue;
          people.add(hit);
          if (titles.isEmpty) leading++;
      }
    }
    return TmdbMultiPage(
      titles: titles,
      people: people,
      totalPages: (data['total_pages'] as num?)?.toInt() ?? 0,
      leadingPeople: leading,
    );
  }

  /// Фильмография персоны (актёр/режиссёр) — все фильмы, где участвовал.
  static Future<List<TmdbMovie>> personMovieCredits(int personId) async {
    final data = await _personCredits(personId, 'movie_credits');
    return data == null ? [] : parsePersonMovies(data);
  }

  /// Сериалография персоны — все сериалы, где участвовал.
  static Future<List<TmdbSeries>> personTvCredits(int personId) async {
    final data = await _personCredits(personId, 'tv_credits');
    return data == null ? [] : parsePersonSeries(data);
  }

  static Future<Map<String, dynamic>?> _personCredits(
    int personId,
    String kind,
  ) async {
    try {
      final uri = Uri.parse('${ApiConfig.tmdbBase}/person/$personId/$kind')
          .replace(
            queryParameters: {
              'language': LocaleController.instance.tmdbLanguage,
            },
          );
      final resp = await http
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode != 200) return null;
      return jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
    } catch (e) {
      debugPrint('tmdb person $kind $personId error: $e');
      return null;
    }
  }

  static List<TmdbMovie> parsePersonMovies(Map<String, dynamic> data) =>
      _byYearDesc(
        _uniqueCredits(data).map(TmdbMovie.fromJson).toList(),
        (m) => m.year,
      );

  static List<TmdbSeries> parsePersonSeries(Map<String, dynamic> data) =>
      _byYearDesc(
        _uniqueCredits(data).map(TmdbSeries.fromJson).toList(),
        (s) => s.year,
      );

  /// Каст и команда в одном списке: персона могла и сняться, и спродюсировать —
  /// строка при этом должна остаться одна.
  static List<Map<String, dynamic>> _uniqueCredits(Map<String, dynamic> data) {
    final cast = (data['cast'] as List? ?? []).cast<Map<String, dynamic>>();
    final crew = (data['crew'] as List? ?? []).cast<Map<String, dynamic>>();
    final byId = <int, Map<String, dynamic>>{};
    for (final r in [...cast, ...crew]) {
      final id = (r['id'] as num?)?.toInt();
      if (id == null) continue;
      byId.putIfAbsent(id, () => r);
    }
    return byId.values.toList();
  }

  /// Свежие сверху, без года — в самый низ.
  static List<T> _byYearDesc<T>(List<T> list, int? Function(T) year) =>
      list..sort((a, b) => (year(b) ?? 0).compareTo(year(a) ?? 0));

  static Future<List<TmdbMovie>> _list(
    String path,
    Map<String, String> query, {
    bool requirePoster = true,
  }) async {
    try {
      final uri = Uri.parse(
        '${ApiConfig.tmdbBase}$path',
      ).replace(queryParameters: query);
      final resp = await http
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode != 200) return [];
      final data =
          jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
      final results = (data['results'] as List? ?? [])
          .cast<Map<String, dynamic>>();
      return results
          .where((r) => !requirePoster || r['poster_path'] != null)
          .map((r) => TmdbMovie.fromJson(r))
          .toList();
    } catch (e) {
      // Пробрасываем сетевой сбой — лента (InfiniteGrid) покажет «нет
      // соединения» с повтором, а не обманчивое «ничего не найдено».
      debugPrint('tmdb list $path error: $e');
      rethrow;
    }
  }

  /// Популярные сериалы (лента «Сериалы» в «Обзоре»).
  static Future<List<TmdbSeries>> trendingTv({int page = 1}) => _listTv(
    '/trending/tv/week',
    {'language': LocaleController.instance.tmdbLanguage, 'page': '$page'},
  );

  /// Сериалы в эфире (лента «Сериалы» в «В кино»).
  static Future<List<TmdbSeries>> onAirTv({int page = 1}) => _listTv(
    '/tv/on_the_air',
    {'language': LocaleController.instance.tmdbLanguage, 'page': '$page'},
  );

  /// Поиск сериалов по всей базе TMDB (без фильтра постеров — важна полнота).
  static Future<List<TmdbSeries>> searchTvShows(String query, {int page = 1}) {
    final q = query.trim();
    if (q.isEmpty) return Future.value([]);
    return _listTv('/search/tv', {
      'language': LocaleController.instance.tmdbLanguage,
      'include_adult': 'true',
      'query': q,
      'page': '$page',
    }, requirePoster: false);
  }

  static Future<List<TmdbSeries>> _listTv(
    String path,
    Map<String, String> query, {
    bool requirePoster = true,
  }) async {
    try {
      final uri = Uri.parse(
        '${ApiConfig.tmdbBase}$path',
      ).replace(queryParameters: query);
      final resp = await http
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode != 200) return [];
      final data =
          jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
      final results = (data['results'] as List? ?? [])
          .cast<Map<String, dynamic>>();
      return results
          .where((r) => !requirePoster || r['poster_path'] != null)
          .map((r) => TmdbSeries.fromJson(r))
          .toList();
    } catch (e) {
      // Пробрасываем сетевой сбой — лента покажет «нет соединения» с повтором.
      debugPrint('tmdb tv list $path error: $e');
      rethrow;
    }
  }

  static Future<SourceMatch?> search(String title, {int? year}) async {
    final uri = Uri.parse('${ApiConfig.tmdbBase}/search/movie').replace(
      queryParameters: {
        'query': title,
        'language': LocaleController.instance.tmdbLanguage,
        'include_adult': 'true',
        if (year != null) 'year': '$year',
      },
    );
    final resp = await http
        .get(uri, headers: _headers)
        .timeout(const Duration(seconds: 12));
    if (resp.statusCode == 401 || resp.statusCode == 429) {
      throw SourceLimitException(resp.statusCode);
    }
    if (resp.statusCode != 200) {
      debugPrint('tmdb search ${resp.statusCode}: ${resp.body}');
      return null;
    }
    final data =
        jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
    final results = (data['results'] as List? ?? [])
        .cast<Map<String, dynamic>>();
    if (results.isEmpty) return null;
    final best = _pick(results, title, year);
    if (best == null) return null;
    final poster = best['poster_path'] as String?;
    final ru = best['title'] as String?; // локализованное (ru-RU) название
    return SourceMatch(
      tmdbId: (best['id'] as num).toInt(),
      ruName: ru,
      posterUrl: poster != null ? '${ApiConfig.tmdbImageBase}$poster' : null,
      rating: (best['vote_average'] as num?)?.toDouble(),
    );
  }

  static final Map<int, List<TmdbSeason>> _seasonsCache = {};
  static final Map<String, List<TmdbEpisode>> _episodesCache = {};
  static final Map<int, TmdbTvExtra> _tvExtraCache = {};

  /// Бэкдроп/описание/жанры сериала (для крупной шапки экрана сериала).
  /// Заполняется попутно при загрузке [seasons]; здесь — гарантированная выборка.
  static Future<TmdbTvExtra?> tvExtra(int tvId) async {
    if (_tvExtraCache.containsKey(tvId)) return _tvExtraCache[tvId];
    await seasons(tvId); // сама выборка `/tv/{id}` кэширует extra
    return _tvExtraCache[tvId];
  }

  /// Сезоны сериала по tmdbId.
  static Future<List<TmdbSeason>> seasons(int tvId) async {
    if (_seasonsCache.containsKey(tvId)) return _seasonsCache[tvId]!;
    try {
      final uri = Uri.parse('${ApiConfig.tmdbBase}/tv/$tvId').replace(
        queryParameters: {
          'language': LocaleController.instance.tmdbLanguage,
          'append_to_response': 'credits',
        },
      );
      final resp = await http
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode != 200) return [];
      final j = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
      final backdrop = j['backdrop_path'] as String?;
      final poster = j['poster_path'] as String?;
      final credits = j['credits'] as Map<String, dynamic>?;
      final castList = (credits?['cast'] as List? ?? []).take(16).map((c) {
        final cm = c as Map<String, dynamic>;
        final photo = cm['profile_path'] as String?;
        return TmdbCast(
          id: (cm['id'] as num?)?.toInt() ?? 0,
          name: cm['name'] as String? ?? '',
          character: cm['character'] as String?,
          photoUrl: photo != null ? '${ApiConfig.tmdbProfileBase}$photo' : null,
        );
      }).toList();
      final nextEp = j['next_episode_to_air'] as Map<String, dynamic>?;
      _tvExtraCache[tvId] = TmdbTvExtra(
        cast: castList,
        nextEpDate: nextEp?['air_date'] as String?,
        nextEpSeason: (nextEp?['season_number'] as num?)?.toInt(),
        nextEpNumber: (nextEp?['episode_number'] as num?)?.toInt(),
        nextEpName: nextEp?['name'] as String?,
        backdropUrl: backdrop != null
            ? '${ApiConfig.tmdbBackdropBase}$backdrop'
            : null,
        posterUrl: poster != null ? '${ApiConfig.tmdbImageBase}$poster' : null,
        overview: (j['overview'] as String?)?.isNotEmpty == true
            ? j['overview'] as String
            : null,
        year: () {
          final r = j['first_air_date'] as String? ?? '';
          return r.length >= 4 ? int.tryParse(r.substring(0, 4)) : null;
        }(),
        genres: [
          for (final g in (j['genres'] as List? ?? []))
            TmdbGenre(
              id: ((g as Map<String, dynamic>)['id'] as num?)?.toInt() ?? 0,
              name: g['name'] as String? ?? '',
            ),
        ].where((g) => g.name.isNotEmpty).toList(),
      );
      final now = DateTime.now();
      final list =
          (j['seasons'] as List? ?? [])
              .map((s) => s as Map<String, dynamic>)
              .where((s) => s['season_number'] != null)
              .map(
                (s) => TmdbSeason(
                  number: (s['season_number'] as num).toInt(),
                  name: s['name'] as String? ?? '',
                  episodeCount: (s['episode_count'] as num?)?.toInt() ?? 0,
                  airDate: s['air_date'] as String?,
                ),
              )
              // Спецматериалы (сезон 0) и пустые сезоны — пропускаем. Сезоны, которые
              // ещё не начали выходить (дата эфира в будущем), тоже не показываем.
              .where(
                (s) =>
                    s.episodeCount > 0 &&
                    s.number >= 1 &&
                    !_seasonInFuture(s, now),
              )
              .toList()
            ..sort((a, b) => a.number.compareTo(b.number));
      _seasonsCache[tvId] = list;
      _airCache[tvId] = airFromTv(j, list, now);
      return list;
    } catch (e) {
      debugPrint('tmdb seasons $tvId error: $e');
      return [];
    }
  }

  static final Map<int, SeriesAir> _airCache = {};

  /// Выходит ли сериал и сколько серий уже вышло. Берётся из того же
  /// запроса `/tv/{id}`, что и сезоны.
  static Future<SeriesAir?> airOf(int tvId) async {
    if (!_airCache.containsKey(tvId)) await seasons(tvId);
    return _airCache[tvId];
  }

  /// Сведения о выходе из ответа `/tv/{id}`. Вышедших серий — все серии
  /// сезонов до сезона последней вышедшей плюс её номер. Если последней
  /// вышла спецсерия (сезон 0), число неизвестно.
  static SeriesAir airFromTv(
    Map<String, dynamic> j,
    List<TmdbSeason> seasons,
    DateTime now,
  ) {
    final last = j['last_episode_to_air'] as Map<String, dynamic>?;
    final next = j['next_episode_to_air'] as Map<String, dynamic>?;
    final lastSeason = (last?['season_number'] as num?)?.toInt();
    final lastNumber = (last?['episode_number'] as num?)?.toInt();
    int? aired;
    if (lastSeason != null && lastSeason >= 1 && lastNumber != null) {
      aired = lastNumber +
          seasons
              .where((s) => s.number < lastSeason)
              .fold<int>(0, (a, s) => a + s.episodeCount);
    }
    return SeriesAir(
      status: j['status'] as String?,
      aired: aired,
      lastSeason: lastSeason,
      nextSeason: (next?['season_number'] as num?)?.toInt(),
      nextNumber: (next?['episode_number'] as num?)?.toInt(),
      nextDate: next?['air_date'] as String?,
      checkedAt: now,
    );
  }

  /// Сезон ещё не начал выходить (дата эфира строго в будущем). Неизвестную
  /// дату считаем «вышел» (сериалы в эфире часто без даты у текущего сезона).
  static bool _seasonInFuture(TmdbSeason s, DateTime now) {
    final d = s.airDate;
    if (d == null || d.isEmpty) return false;
    final parsed = DateTime.tryParse(d);
    if (parsed == null) return false;
    return parsed.isAfter(now);
  }

  /// Эпизоды конкретного сезона сериала.
  static Future<List<TmdbEpisode>> episodesOf(int tvId, int season) async {
    final key = '$tvId/$season';
    if (_episodesCache.containsKey(key)) return _episodesCache[key]!;
    try {
      final uri = Uri.parse('${ApiConfig.tmdbBase}/tv/$tvId/season/$season')
          .replace(
            queryParameters: {
              'language': LocaleController.instance.tmdbLanguage,
            },
          );
      final resp = await http
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode != 200) return [];
      final j = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
      final list = (j['episodes'] as List? ?? []).map((e) {
        final m = e as Map<String, dynamic>;
        final still = m['still_path'] as String?;
        return TmdbEpisode(
          season: (m['season_number'] as num?)?.toInt() ?? season,
          number: (m['episode_number'] as num?)?.toInt() ?? 0,
          name: m['name'] as String? ?? '',
          airDate: m['air_date'] as String?,
          stillUrl: still != null
              ? '${ApiConfig.tmdbBackdropBase}$still'
              : null,
          runtime: (m['runtime'] as num?)?.toInt(),
          overview: m['overview'] as String?,
        );
      }).toList();
      _episodesCache[key] = list;
      return list;
    } catch (e) {
      debugPrint('tmdb episodes $key error: $e');
      return [];
    }
  }

  /// Поиск сериала (для обогащения сериалов русским названием + постером).
  static Future<SourceMatch?> searchTv(String title, {int? year}) async {
    final uri = Uri.parse('${ApiConfig.tmdbBase}/search/tv').replace(
      queryParameters: {
        'query': title,
        'language': LocaleController.instance.tmdbLanguage,
        'include_adult': 'true',
        if (year != null) 'first_air_date_year': '$year',
      },
    );
    final resp = await http
        .get(uri, headers: _headers)
        .timeout(const Duration(seconds: 12));
    if (resp.statusCode == 401 || resp.statusCode == 429) {
      throw SourceLimitException(resp.statusCode);
    }
    if (resp.statusCode != 200) return null;
    final data =
        jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
    final results = (data['results'] as List? ?? [])
        .cast<Map<String, dynamic>>();
    if (results.isEmpty) return null;
    final q = title.toLowerCase().trim();
    Map<String, dynamic>? best;
    int bestScore = -1000;
    for (final r in results) {
      final names = {
        (r['name'] as String? ?? '').toLowerCase(),
        (r['original_name'] as String? ?? '').toLowerCase(),
      };
      var s = 0;
      if (names.contains(q)) s += 3;
      if (r['poster_path'] != null) s += 1;
      s += ((r['vote_count'] as num?)?.toInt() ?? 0) > 20 ? 1 : 0;
      if (s > bestScore) {
        bestScore = s;
        best = r;
      }
    }
    if (best == null) return null;
    final poster = best['poster_path'] as String?;
    return SourceMatch(
      tmdbId: (best['id'] as num).toInt(),
      ruName: best['name'] as String?,
      posterUrl: poster != null ? '${ApiConfig.tmdbImageBase}$poster' : null,
      rating: (best['vote_average'] as num?)?.toDouble(),
    );
  }

  /// Выбор лучшего результата: приоритет — совпадение года и наличие постера.
  static Map<String, dynamic>? _pick(
    List<Map<String, dynamic>> results,
    String query,
    int? year,
  ) {
    Map<String, dynamic>? best;
    int bestScore = -1000;
    final q = query.toLowerCase().trim();
    for (final r in results) {
      final rel = (r['release_date'] as String? ?? '');
      final ry = rel.length >= 4 ? int.tryParse(rel.substring(0, 4)) : null;
      final titles = {
        (r['title'] as String? ?? '').toLowerCase(),
        (r['original_title'] as String? ?? '').toLowerCase(),
      };
      var s = 0;
      if (titles.contains(q)) s += 3;
      if (year != null && ry != null) {
        if (ry == year) {
          s += 4;
        } else if ((ry - year).abs() <= 1) {
          s += 1;
        } else {
          s -= 3;
        }
      }
      if (r['poster_path'] != null) s += 1;
      // Популярность как мягкий тай-брейк.
      s += ((r['vote_count'] as num?)?.toInt() ?? 0) > 50 ? 1 : 0;
      if (s > bestScore) {
        bestScore = s;
        best = r;
      }
    }
    return best;
  }
}
