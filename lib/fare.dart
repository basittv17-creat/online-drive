int? minor(String input, int digits) {
  var s = input.trim().replaceAll('٫', '.');
  for (final alphabet in ['۰۱۲۳۴۵۶۷۸۹', '٠١٢٣٤٥٦٧٨٩']) {
    for (var i = 0; i < 10; i++) {
      s = s.replaceAll(alphabet[i], '$i');
    }
  }
  if (!RegExp(r'^[0-9]{1,12}(\.[0-9]+)?$').hasMatch(s)) return null;
  final parts = s.split('.');
  final fraction = parts.length == 2 ? parts.last : '';
  if (fraction.length > digits) return null;
  final value = int.parse(parts.first + fraction.padRight(digits, '0'));
  return value > 0 ? value : null;
}

String fare(int value, int digits, String currency) {
  final s = value.toString().padLeft(digits + 1, '0');
  final split = s.length - digits;
  return '${s.substring(0, split)}${digits == 0 ? '' : '.${s.substring(split)}'} $currency';
}
