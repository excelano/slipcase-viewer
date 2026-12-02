// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

String formatNumber(int n, String format) => switch (format) {
  'a' => _alphabetic(n).toLowerCase(),
  'A' => _alphabetic(n),
  'i' => _roman(n).toLowerCase(),
  'I' => _roman(n),
  '' => '',
  _ => '$n',
};

String _alphabetic(int n) {
  if (n < 1) return '$n';
  final letter = String.fromCharCode(0x41 + (n - 1) % 26);
  return letter * ((n - 1) ~/ 26 + 1);
}

const _numerals = [
  (1000, 'M'), (900, 'CM'), (500, 'D'), (400, 'CD'), (100, 'C'), (90, 'XC'),
  (50, 'L'), (40, 'XL'), (10, 'X'), (9, 'IX'), (5, 'V'), (4, 'IV'), (1, 'I'),
];

String _roman(int n) {
  if (n < 1 || n >= 4000) return '$n';
  final out = StringBuffer();
  var rest = n;
  for (final (value, numeral) in _numerals) {
    while (rest >= value) {
      out.write(numeral);
      rest -= value;
    }
  }
  return out.toString();
}
