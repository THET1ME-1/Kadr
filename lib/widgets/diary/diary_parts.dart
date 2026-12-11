import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/strings.dart';
import '../../models/diary_book.dart';
import '../../models/library_entry.dart';
import '../../models/social.dart';
import '../../services/movie_repository.dart';
import '../../services/social/social_controller.dart';
import '../../theme/app_theme.dart';
import '../../utils/diary_catalog.dart';
import '../user_avatar.dart';
import 'mood_animation.dart';

/// Подпись эмоции: из каталога, из своих или пусто.
String moodLabel(String emoji) =>
    moodDef(emoji)?.label ??
    MovieRepository.instance.diaryBook.mood(emoji)?.label ??
    '';

/// Подпись места по коду из дневника: стандартное или своё.
String diaryPlaceLabel(String? code) {
  if (code == null) return '';
  for (final p in kBuiltinPlaces) {
    if (p.code == code) return tr(p.labelKey);
  }
  return MovieRepository.instance.diaryBook.place(code)?.name ?? '';
}

/// Значок места по коду из дневника.
IconData diaryPlaceIcon(String? code) {
  for (final p in kBuiltinPlaces) {
    if (p.code == code) return p.icon;
  }
  final own = code == null
      ? null
      : MovieRepository.instance.diaryBook.place(code);
  return placeIconOf(own?.icon);
}

/// Человек в строке «С кем»: из справочника или друг в Kadr, которого ещё
/// не завели человеком (тогда [person] пуст, а id — [personIdFromFriend]).
class DiaryPeopleItem {
  final String id;
  final String name;
  final int color;
  final DiaryPerson? person;
  final SocialUser? friend;
  const DiaryPeopleItem({
    required this.id,
    required this.name,
    required this.color,
    this.person,
    this.friend,
  });
}

/// Все люди для выбора: живые из справочника и друзья без человека.
List<DiaryPeopleItem> diaryPeople() {
  final book = MovieRepository.instance.diaryBook;
  final friends = {
    for (final f in SocialController.instance.friends.friends)
      f.user.id: f.user,
  };
  final linked = <String>{};
  final out = <DiaryPeopleItem>[];
  for (final p in book.livePeople) {
    if (p.friendId != null) linked.add(p.friendId!);
    out.add(
      DiaryPeopleItem(
        id: p.id,
        name: p.name,
        color: p.color,
        person: p,
        friend: p.friendId == null ? null : friends[p.friendId],
      ),
    );
  }
  for (final f in friends.values) {
    if (linked.contains(f.id)) continue;
    out.add(
      DiaryPeopleItem(
        id: personIdFromFriend(f.id),
        name: f.displayName,
        color: f.id.hashCode,
        friend: f,
      ),
    );
  }
  return out;
}

/// Выбранные в записи люди как id строки «С кем»: люди записи плюс её
/// друзья (через связанного человека, иначе как друг без человека).
Set<String> selectedPeopleOf(DiaryEntry? d) {
  if (d == null) return {};
  final byFriend = {
    for (final p in MovieRepository.instance.diaryBook.livePeople)
      if (p.friendId != null) p.friendId!: p.id,
  };
  return {
    ...d.personIds,
    for (final f in d.friendIds) byFriend[f] ?? personIdFromFriend(f),
  };
}

/// Имена людей записи для сводки: справочник, затем друзья, затем старое
/// поле «с кем».
List<String> diaryPeopleNames(DiaryEntry d) {
  final items = {for (final i in diaryPeople()) i.id: i.name};
  final book = MovieRepository.instance.diaryBook;
  final names = <String>[
    for (final id in selectedPeopleOf(d))
      if ((items[id] ?? book.person(id)?.name ?? '').isNotEmpty)
        items[id] ?? book.person(id)!.name,
  ];
  if (names.isEmpty && (d.withWhom?.trim().isNotEmpty ?? false)) {
    names.add(d.withWhom!.trim());
  }
  return names;
}

/// Аватар человека: фото друга, если есть, иначе буква на его цвете.
/// [linked] — маленький значок связи с другом в углу.
class PersonAvatar extends StatelessWidget {
  final DiaryPeopleItem item;
  final double size;
  final bool linked;
  const PersonAvatar({
    super.key,
    required this.item,
    this.size = 46,
    this.linked = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (bg, fg) = personColors(item.color);
    final letter = item.name.trim().isEmpty
        ? '?'
        : item.name.trim().characters.first.toUpperCase();
    final face = item.friend?.avatarUrl != null
        ? UserAvatar(user: item.friend!, size: size)
        : Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
            child: Text(
              letter,
              style: TextStyle(
                fontFamily: AppTheme.displayFont,
                fontWeight: FontWeight.w700,
                fontSize: size * 0.38,
                color: fg,
              ),
            ),
          );
    if (!linked) return face;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          face,
          Positioned(
            right: -2,
            bottom: -2,
            child: Container(
              width: size * 0.42,
              height: size * 0.42,
              decoration: BoxDecoration(
                color: scheme.primary,
                shape: BoxShape.circle,
                border: Border.all(
                  color: scheme.surfaceContainerHigh,
                  width: 2,
                ),
              ),
              child: Icon(
                Icons.link_rounded,
                size: size * 0.26,
                color: scheme.onPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Фильтр-чип дневника: эмодзи или значок, подпись, у выбранного галочка.
class DiaryChip extends StatelessWidget {
  final String? emoji;
  final IconData? icon;
  final String label;
  final bool selected;

  /// Чип «добавить»: цвет акцента и пунктир не нужен, хватает обводки.
  final bool add;
  final VoidCallback onTap;
  const DiaryChip({
    super.key,
    this.emoji,
    this.icon,
    required this.label,
    this.selected = false,
    this.add = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = selected
        ? scheme.onSecondaryContainer
        : add
        ? scheme.primary
        : scheme.onSurface;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? scheme.secondaryContainer : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: selected
              ? BorderSide.none
              : BorderSide(color: add ? scheme.outline : scheme.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: Container(
            height: 40,
            padding: EdgeInsets.only(left: 10, right: selected ? 10 : 14),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                if (emoji != null)
                  // Тот же рисунок Noto, что в сетке «Эмоций», и тоже
                  // оживает при выборе.
                  MoodAnimation(emoji: emoji!, size: 22, play: selected),
                if (icon != null) Icon(icon, size: 18, color: fg),
                Text(
                  label,
                  style: TextStyle(
                    fontFamily: AppTheme.bodyFont,
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                    color: fg,
                  ),
                ),
                if (selected) Icon(Icons.check_rounded, size: 16, color: fg),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Заголовок ряда дневника: подпись слева, переход «Все ›» справа.
class DiarySectionHead extends StatelessWidget {
  final String label;
  final String? action;
  final VoidCallback? onAction;
  const DiarySectionHead({
    super.key,
    required this.label,
    this.action,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontFamily: AppTheme.bodyFont,
              fontWeight: FontWeight.w600,
              fontSize: 12.5,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
        // Длинная подпись перехода (fr, es на 320 dp) сжимается с
        // многоточием, а не выталкивает ряд за край.
        if (action != null)
          Flexible(
            child: TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.only(left: 10, right: 4),
                textStyle: const TextStyle(
                  fontFamily: AppTheme.bodyFont,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      action!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, size: 18),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Ряд, который листается вбок и не переносится на вторую строку: края
/// растворяются, чтобы было видно, что дальше есть ещё.
class DiaryRow extends StatelessWidget {
  final List<Widget> children;
  final double spacing;
  final double height;
  const DiaryRow({
    super.key,
    required this.children,
    this.spacing = 8,
    required this.height,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: ShaderMask(
        shaderCallback: (r) => const LinearGradient(
          colors: [Colors.white, Colors.white, Colors.transparent],
          stops: [0, 0.9, 1],
        ).createShader(r),
        blendMode: BlendMode.dstIn,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(right: 24),
          itemCount: children.length,
          separatorBuilder: (_, _) => SizedBox(width: spacing),
          itemBuilder: (_, i) => Center(child: children[i]),
        ),
      ),
    );
  }
}
