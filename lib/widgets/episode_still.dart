import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../services/episode_stills.dart';

/// Кадр серии 16:9 в строке ленты «Просмотрено».
///
/// Кадр берётся из TMDB по сериалу, сезону и номеру (кэш [EpisodeStills]),
/// у выпуска цикла с YouTube — кадр ролика [youtubeStill]. Пока кадра нет,
/// стоит заглушка того же размера со значком play в тонах прежнего круга,
/// поэтому строка не меняет высоту, когда кадр приходит.
class EpisodeStill extends StatefulWidget {
  final int? tvId;
  final int? season;
  final int? number;
  final String? youtubeStill;

  /// Карточка выделена: заглушка берёт `primary`, иначе сливается с блоком.
  final bool selected;

  static const double width = 72;
  static const double height = 40;
  static const double radius = 10;

  const EpisodeStill({
    super.key,
    this.tvId,
    this.season,
    this.number,
    this.youtubeStill,
    this.selected = false,
  });

  @override
  State<EpisodeStill> createState() => _EpisodeStillState();
}

class _EpisodeStillState extends State<EpisodeStill> {
  @override
  void initState() {
    super.initState();
    _ask();
  }

  @override
  void didUpdateWidget(EpisodeStill old) {
    super.didUpdateWidget(old);
    if (old.tvId != widget.tvId || old.season != widget.season) _ask();
  }

  void _ask() {
    final tvId = widget.tvId;
    final season = widget.season;
    if (widget.youtubeStill != null || tvId == null || season == null) return;
    EpisodeStills.instance.want(tvId, season);
  }

  String? _url() {
    if (widget.youtubeStill != null) return widget.youtubeStill;
    final tvId = widget.tvId;
    final season = widget.season;
    final number = widget.number;
    if (tvId == null || season == null || number == null) return null;
    return EpisodeStills.instance.urlOf(tvId, season, number);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final placeholder = Container(
      color: widget.selected ? scheme.primary : scheme.primaryContainer,
      alignment: Alignment.center,
      child: Icon(
        Icons.play_arrow_rounded,
        size: 20,
        color: widget.selected ? scheme.onPrimary : scheme.onPrimaryContainer,
      ),
    );
    final pixelWidth =
        (EpisodeStill.width * MediaQuery.devicePixelRatioOf(context)).round();

    return ClipRRect(
      borderRadius: BorderRadius.circular(EpisodeStill.radius),
      child: SizedBox(
        width: EpisodeStill.width,
        height: EpisodeStill.height,
        child: ListenableBuilder(
          listenable: EpisodeStills.instance,
          builder: (context, _) {
            final url = _url();
            if (url == null) return placeholder;
            return CachedNetworkImage(
              imageUrl: url,
              fit: BoxFit.cover,
              memCacheWidth: pixelWidth,
              fadeInDuration: const Duration(milliseconds: 220),
              fadeOutDuration: const Duration(milliseconds: 120),
              placeholder: (_, _) => placeholder,
              errorWidget: (_, _, _) => placeholder,
            );
          },
        ),
      ),
    );
  }
}
