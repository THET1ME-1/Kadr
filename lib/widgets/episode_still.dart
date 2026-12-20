import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

/// Кадр серии 16:9 в строке ленты «Просмотрено».
///
/// Пока адреса [url] нет или картинка грузится, стоит заглушка того же
/// размера со значком play в тонах прежнего круга, поэтому строка не меняет
/// высоту, когда кадр приходит.
class EpisodeStill extends StatelessWidget {
  final String? url;

  /// Карточка выделена: заглушка берёт `primary`, иначе сливается с блоком.
  final bool selected;

  static const double width = 72;
  static const double height = 40;
  static const double radius = 10;

  const EpisodeStill({super.key, this.url, this.selected = false});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final placeholder = Container(
      color: selected ? scheme.primary : scheme.primaryContainer,
      alignment: Alignment.center,
      child: Icon(
        Icons.play_arrow_rounded,
        size: 20,
        color: selected ? scheme.onPrimary : scheme.onPrimaryContainer,
      ),
    );
    final pixelWidth = (width * MediaQuery.devicePixelRatioOf(context)).round();

    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: width,
        height: height,
        child: url == null
            ? placeholder
            : CachedNetworkImage(
                imageUrl: url!,
                fit: BoxFit.cover,
                memCacheWidth: pixelWidth,
                fadeInDuration: const Duration(milliseconds: 220),
                fadeOutDuration: const Duration(milliseconds: 120),
                placeholder: (_, _) => placeholder,
                errorWidget: (_, _, _) => placeholder,
              ),
      ),
    );
  }
}
