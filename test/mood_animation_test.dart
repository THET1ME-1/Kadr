import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadr/widgets/diary/mood_animation.dart';

/// Выбранная эмоция живёт, даже если выбрана до открытия окна: раньше
/// анимация запускалась только переключением, и такие стояли неподвижно.
void main() {
  Future<void> load(WidgetTester tester, Widget w) async {
    await tester.pumpWidget(MaterialApp(home: Center(child: w)));
    // Файл анимации читается вне фейкового времени теста.
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  testWidgets('выбранная заранее эмоция сразу играет', (tester) async {
    await load(tester, const MoodAnimation(emoji: '🔥', play: true));
    expect(tester.hasRunningAnimations, isTrue);
    // Отыграла свои круги и замерла: экран успокаивается.
    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('невыбранная стоит, выбор её оживляет, снятие гасит', (
    tester,
  ) async {
    await load(tester, const MoodAnimation(emoji: '🔥'));
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(child: MoodAnimation(emoji: '🔥', play: true)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(child: MoodAnimation(emoji: '🔥')),
      ),
    );
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.hasRunningAnimations, isFalse);
  });
}
