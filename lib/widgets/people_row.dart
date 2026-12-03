import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../screens/browse_screens.dart';
import '../services/tmdb_service.dart';
import '../theme/app_theme.dart';
import 'person_card.dart';
import 'pressable.dart';

/// Ряд «Люди» над результатами поиска: в «Обзоре» и в лентах библиотеки.
/// Тап открывает страницу человека с фильмами и сериалами.
class PeopleRow extends StatelessWidget {
  final List<TmdbPersonHit> people;
  const PeopleRow({super.key, required this.people});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        sectionTitle(context, tr('search_people')),
        const SizedBox(height: 12),
        SizedBox(
          height: PersonCard.rowHeight(context),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: people.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, i) {
              final p = people[i];
              return Pressable(
                scale: 1,
                haptic: false,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => PersonScreen(
                      personId: p.id,
                      personName: p.name,
                      personPhoto: p.photoUrl,
                    ),
                  ),
                ),
                child: PersonCard(
                  name: p.name,
                  photoUrl: p.photoUrl,
                  subtitle: _subtitle(p),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  /// Заголовок раздела выдачи поиска: «Люди», «Фильмы и сериалы».
  static Widget sectionTitle(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
    child: Text(
      text,
      style: TextStyle(
        fontFamily: AppTheme.displayFont,
        fontWeight: FontWeight.w700,
        fontSize: 15,
        color: Theme.of(context).colorScheme.primary,
      ),
    ),
  );

  /// Под актёром — его самая известная работа: так однофамильцев различить
  /// проще. Под режиссёром и сценаристом — род занятий.
  static String? _subtitle(TmdbPersonHit p) {
    final role = switch (p.department) {
      'Directing' => tr('director'),
      'Writing' => tr('person_writing'),
      'Production' => tr('person_producing'),
      _ => null,
    };
    if (role != null) return role;
    if (p.knownFor.isNotEmpty) return p.knownFor.first;
    return p.department == 'Acting' ? tr('person_acting') : null;
  }
}
