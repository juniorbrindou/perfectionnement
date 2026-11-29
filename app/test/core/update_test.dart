import 'package:flutter_test/flutter_test.dart';
import 'package:perfectionnement/state/update.dart';

void main() {
  test('versions comparées nombre par nombre', () {
    expect(AppUpdate.isNewer('0.8.1', '0.6.0'), isTrue);
    expect(AppUpdate.isNewer('0.6.10', '0.6.9'), isTrue);
    expect(AppUpdate.isNewer('0.8.1', '0.8.1'), isFalse);
    expect(AppUpdate.isNewer('0.8.0', '0.8.1'), isFalse);
  });
}
