import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

import '../../utils/diary_catalog.dart';

/// Эмоция анимированным Noto Emoji (Google, CC BY 4.0). В покое — первый
/// кадр, при [play] из false в true анимация проигрывается один раз.
/// Эмодзи без анимации (свои эмоции) рисуется текстом.
class MoodAnimation extends StatefulWidget {
  final String emoji;
  final double size;
  final bool play;
  const MoodAnimation({
    super.key,
    required this.emoji,
    this.size = 40,
    this.play = false,
  });

  @override
  State<MoodAnimation> createState() => _MoodAnimationState();
}

class _MoodAnimationState extends State<MoodAnimation>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this);

  @override
  void didUpdateWidget(MoodAnimation old) {
    super.didUpdateWidget(old);
    if (widget.play && !old.play && _c.duration != null) {
      _c.forward(from: 0);
    } else if (!widget.play && old.play) {
      _c.value = 0;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final asset = moodAnimationAsset(widget.emoji);
    final fallback = Text(
      widget.emoji,
      style: TextStyle(fontSize: widget.size * 0.85, height: 1),
    );
    if (asset == null) {
      return SizedBox.square(
        dimension: widget.size,
        child: Center(child: fallback),
      );
    }
    return SizedBox.square(
      dimension: widget.size,
      child: Lottie.asset(
        asset,
        controller: _c,
        frameRate: FrameRate.max,
        // Файл не прочитался — текстом, а не пустым местом.
        errorBuilder: (_, _, _) => Center(child: fallback),
        onLoaded: (comp) => _c.duration = comp.duration,
      ),
    );
  }
}
