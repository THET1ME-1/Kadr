import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'fit_text.dart';

/// Две кнопки внизу листа или плашки: тихая залитая и главная залитая.
///
/// Обе одной высоты и формы и делят ширину поровну. Если хоть одна подпись
/// не влезает в половину (узкий телефон, крупный системный шрифт, длинный
/// язык), кнопки встают одна под другой на всю ширину, главная сверху. Так
/// подпись никогда не переносится внутри таблетки («Примени / ть»).
class ButtonPair extends StatelessWidget {
  final String secondaryLabel;
  final VoidCallback? onSecondary;
  final String primaryLabel;
  final VoidCallback? onPrimary;
  final IconData? primaryIcon;
  final IconData? secondaryIcon;

  const ButtonPair({
    super.key,
    required this.secondaryLabel,
    required this.onSecondary,
    required this.primaryLabel,
    required this.onPrimary,
    this.primaryIcon,
    this.secondaryIcon,
  });

  static const _gap = 12.0;
  static const _pad = 20.0;
  static const _iconSpace = 26.0;
  static const _label = TextStyle(
    fontFamily: AppTheme.bodyFont,
    fontSize: 16,
    fontWeight: FontWeight.w700,
  );

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        double needed(String text, IconData? icon) =>
            textWidth(text, _label, scaler: scaler, direction: direction) +
            _pad * 2 +
            (icon != null ? _iconSpace : 0);

        final half = (constraints.maxWidth - _gap) / 2;
        final fits =
            needed(primaryLabel, primaryIcon) <= half &&
            needed(secondaryLabel, secondaryIcon) <= half;
        final secondary = _button(
          context,
          secondaryLabel,
          secondaryIcon,
          onSecondary,
          tonal: true,
        );
        final primary = _button(context, primaryLabel, primaryIcon, onPrimary);
        if (fits) {
          return Row(
            children: [
              Expanded(child: secondary),
              const SizedBox(width: _gap),
              Expanded(child: primary),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [primary, const SizedBox(height: 8), secondary],
        );
      },
    );
  }

  Widget _button(
    BuildContext context,
    String label,
    IconData? icon,
    VoidCallback? onPressed, {
    bool tonal = false,
  }) {
    final style = FilledButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: _pad),
    );
    final text = Text(label, maxLines: 1, overflow: TextOverflow.ellipsis);
    if (icon != null) {
      return tonal
          ? FilledButton.tonalIcon(
              style: style,
              onPressed: onPressed,
              icon: Icon(icon, size: 20),
              label: text,
            )
          : FilledButton.icon(
              style: style,
              onPressed: onPressed,
              icon: Icon(icon, size: 20),
              label: text,
            );
    }
    return tonal
        ? FilledButton.tonal(style: style, onPressed: onPressed, child: text)
        : FilledButton(style: style, onPressed: onPressed, child: text);
  }
}
