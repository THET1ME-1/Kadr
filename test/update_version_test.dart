import 'package:flutter_test/flutter_test.dart';
import 'package:kadr/services/update_service.dart';

/// Пробная сборка (0.33.0-beta.1) младше релиза с тем же номером: после неё
/// самообновление предлагает финальный 0.33.0, а не молчит.
void main() {
  test('релиз новее своей беты', () {
    expect(UpdateService.isNewer('0.33.0', '0.33.0-beta.1'), isTrue);
  });
  test('старый релиз не новее беты следующей версии', () {
    expect(UpdateService.isNewer('0.32.1', '0.33.0-beta.1'), isFalse);
  });
  test('обычные версии сравниваются по числам', () {
    expect(UpdateService.isNewer('0.33.1', '0.33.0'), isTrue);
    expect(UpdateService.isNewer('0.33.0', '0.33.0'), isFalse);
    expect(UpdateService.isNewer('0.33.0-beta.2', '0.33.0-beta.1'), isTrue);
  });
}
