import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Человек в горизонтальном ряду: круглое фото, имя в две строки и подпись
/// (роль в фильме, род занятий). Один вид для «В ролях» у фильма и сериала и
/// для людей в выдаче поиска.
class PersonCard extends StatelessWidget {
  final String name;
  final String? photoUrl;
  final String? subtitle;

  const PersonCard({
    super.key,
    required this.name,
    this.photoUrl,
    this.subtitle,
  });

  static const width = 84.0;
  static const _photo = 72.0;

  /// Высота ряда таких карточек. На крупном системном шрифте имя и подпись
  /// растут, и ряд растёт вместе с ними, а не обрезает низ.
  static double rowHeight(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final text = scaler.scale(11.5) * 1.1 * 2 + scaler.scale(10.5) * 1.35;
    return math.max(148, _photo + 6 + text + 6);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final placeholder = Icon(
      Icons.person_rounded,
      color: scheme.onSurfaceVariant,
      size: 34,
    );
    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: _photo,
            height: _photo,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: scheme.surfaceContainerHighest,
            ),
            clipBehavior: Clip.antiAlias,
            child: photoUrl != null
                ? CachedNetworkImage(
                    imageUrl: photoUrl!,
                    fit: BoxFit.cover,
                    memCacheWidth:
                        (_photo * MediaQuery.devicePixelRatioOf(context))
                            .round(),
                    errorWidget: (ctx, u, e) => placeholder,
                  )
                : placeholder,
          ),
          const SizedBox(height: 6),
          Text(
            name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppTheme.bodyFont,
              fontWeight: FontWeight.w600,
              fontSize: 11.5,
              height: 1.1,
              color: scheme.onSurface,
            ),
          ),
          if (subtitle != null && subtitle!.isNotEmpty)
            Text(
              subtitle!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppTheme.bodyFont,
                fontSize: 10.5,
                color: scheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}
