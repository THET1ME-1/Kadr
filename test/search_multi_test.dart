import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadr/services/tmdb_service.dart';
import 'package:kadr/widgets/fit_text.dart';

void main() {
  group('TmdbService.parseMulti', () {
    test('фильмы и сериалы в порядке TMDB, люди отдельно', () {
      final page = TmdbService.parseMulti({
        'total_pages': 3,
        'results': [
          {
            'media_type': 'person',
            'id': 525,
            'name': 'Кристофер Нолан',
            'known_for_department': 'Directing',
            'known_for': [
              {'title': 'Начало'},
            ],
          },
          {'media_type': 'tv', 'id': 2, 'name': 'Острые козырьки'},
          {'media_type': 'movie', 'id': 1, 'title': 'Начало'},
        ],
      });
      expect(page.totalPages, 3);
      expect(page.titles, hasLength(2));
      expect(page.titles[0], isA<TmdbSeries>());
      expect(page.titles[1], isA<TmdbMovie>());
      expect(page.people.single.name, 'Кристофер Нолан');
      expect(page.people.single.department, 'Directing');
      expect(page.people.single.knownFor, ['Начало']);
    });

    test('люди из взрослой категории и записи без id отсеиваются', () {
      final page = TmdbService.parseMulti({
        'results': [
          {'media_type': 'person', 'id': 9, 'name': 'X', 'adult': true},
          {'media_type': 'movie', 'title': 'Без id'},
          {'media_type': 'collection', 'id': 5, 'name': 'Коллекция'},
        ],
      });
      expect(page.titles, isEmpty);
      expect(page.people, isEmpty);
      expect(page.totalPages, 0);
    });
  });

  group('fitFactor', () {
    const style = TextStyle(fontSize: 20, letterSpacing: 0.3);

    test('влезает — кегль не трогаем', () {
      expect(fitFactor('Дом', style, 500), 1);
    });

    test('длинное слово ужимается до ширины вместе с разрядкой', () {
      const word = 'Improvizatory';
      final factor = fitFactor(
        word,
        style,
        120,
        singleLine: false,
        minScale: 0.3,
      );
      expect(factor, lessThan(1));
      final width = textWidth(word, style.copyWith(fontSize: 20 * factor));
      expect(width, lessThanOrEqualTo(120));
    });

    test('не мельче minScale', () {
      expect(fitFactor('Очень длинная строка', style, 10, minScale: 0.6), 0.6);
    });
  });
}
