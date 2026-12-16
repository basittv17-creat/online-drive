import 'package:flutter_test/flutter_test.dart';
import 'package:online_drive/fare.dart';

void main() {
  test('cash in integer minor units', () {
    expect(minor('۳۰۰٫۵', 2), 30050);
    expect(minor('2.001', 2), isNull);
    expect(minor('2.0', 0), isNull);
    expect(minor('-1', 2), isNull);
    expect(minor('0', 2), isNull);
    expect(fare(5, 3, 'KWD'), '0.005 KWD');
  });
}
