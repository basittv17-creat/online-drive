import '../lib/fare.dart';

void main() {
  for (final digits in [0, 1, 2, 3]) {
    for (final value in [1, 27, 1200, 30000, 999999999]) {
      final text = fare(value, digits, 'PKR').split(' ').first;
      if (minor(text, digits) != value) throw StateError(text);
    }
  }
  if (minor('۳۰۰٫۵', 2) != 30050 ||
      minor('1.001', 2) != null ||
      minor('-2', 2) != null ||
      minor('0', 2) != null) {
    throw StateError('invalid minor units');
  }
  print('24 cash parsing and display checks passed');
}
