import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

import '../../utils/diary_catalog.dart';

/// Эмоция анимированным Noto Emoji (Google, CC BY 4.0). В покое — первый
/// кадр. С [play] оживает при появлении и при выборе, играет [kMoodPlays]
/// раза и замирает. Играет и выбранная заранее: раньше анимация
/// запускалась только переключением, и эмоции, выбранные до открытия окна,
/// стояли неподвижно. Бесконечный круг не берём: отвлекает, тратит батарею
/// и не даёт экрану успокоиться. Эмодзи без анимации (свои эмоции)
/// рисуется текстом.
/// Сколько раз выбранная эмоция проигрывается, прежде чем замереть.
const int kMoodPlays = 3;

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
  late final AnimationController _c = AnimationController(vsync: this)
    ..addStatusListener(_onStatus);
  var _left = 0;

  /// Круг доигран: следующий или остановка в покое.
  void _onStatus(AnimationStatus s) {
    if (s != AnimationStatus.completed) return;
    _left--;
    if (_left > 0) {
      _c.forward(from: 0);
    } else {
      _c.value = 0;
    }
  }

  /// Запускает или гасит анимацию по [MoodAnimation.play]; до загрузки
  /// файла длительности нет, тогда это сделает onLoaded.
  void _sync() {
    if (_c.duration == null) return;
    if (widget.play) {
      _left = kMoodPlays;
      _c.forward(from: 0);
    } else {
      _left = 0;
      _c
        ..stop()
        ..value = 0;
    }
  }

  @override
  void didUpdateWidget(MoodAnimation old) {
    super.didUpdateWidget(old);
    if (widget.play != old.play) _sync();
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
        onLoaded: (comp) {
          _c.duration = comp.duration;
          _sync();
        },
      ),
    );
  }
}
