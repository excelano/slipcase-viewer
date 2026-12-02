// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:math' as math;

const builtInFormats = {
  0: 'General', 1: '0', 2: '0.00', 3: '#,##0', 4: '#,##0.00', 9: '0%', 10: '0.00%', 11: '0.00E+00',
  12: '# ?/?', 13: '# ??/??', 14: 'm/d/yyyy', 15: 'd-mmm-yy', 16: 'd-mmm', 17: 'mmm-yy', 18: 'h:mm AM/PM',
  19: 'h:mm:ss AM/PM', 20: 'h:mm', 21: 'h:mm:ss', 22: 'm/d/yyyy h:mm', 37: '#,##0 ;(#,##0)',
  38: '#,##0 ;[Red](#,##0)', 39: '#,##0.00;(#,##0.00)', 40: '#,##0.00;[Red](#,##0.00)', 45: 'mm:ss',
  46: '[h]:mm:ss', 47: 'mm:ss.0', 48: '##0.0E+0', 49: '@',
};

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October',
  'November', 'December',
];
const _days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

List<String> _sections(String code) {
  final out = <String>[];
  final current = StringBuffer();
  var quoted = false;
  var bracket = false;
  for (var i = 0; i < code.length; i++) {
    final c = code[i];
    if (c == '"' && !bracket) quoted = !quoted;
    if (!quoted && c == '[') bracket = true;
    if (!quoted && c == ']') bracket = false;
    if (c == '\\' && i + 1 < code.length) {
      current.write(c + code[++i]);
      continue;
    }
    if (c == ';' && !quoted && !bracket) {
      out.add(current.toString());
      current.clear();
    } else {
      current.write(c);
    }
  }
  out.add(current.toString());
  return out;
}

String _clean(String section) => section.replaceAllMapped(RegExp(r'\[([^\]]*)\]'), (m) {
  final inner = m[1]!;
  if (inner.startsWith(r'$')) {
    final symbol = inner.substring(1).split('-').first;
    return symbol.isEmpty ? '' : '"$symbol"';
  }
  if (RegExp(r'^(h+|m+|s+)$', caseSensitive: false).hasMatch(inner)) return '[$inner]';
  return '';
});

bool isDateFormat(String code) {
  final section = _clean(_sections(code).first).replaceAll(RegExp(r'"[^"]*"|\\.|_.|\*.'), '');
  return RegExp('[ymdhs]', caseSensitive: false).hasMatch(section.replaceAll(RegExp('General', caseSensitive: false), ''));
}

const _colors = {
  'black': 0x000000, 'blue': 0x0000FF, 'cyan': 0x00FFFF, 'green': 0x00FF00, 'magenta': 0xFF00FF,
  'red': 0xFF0000, 'white': 0xFFFFFF, 'yellow': 0xFFFF00,
};

String _pick(List<String> sections, double value) {
  if (sections.length >= 2 && value < 0) return sections[1];
  if (sections.length >= 3 && value == 0) return sections[2];
  return sections.first;
}

int? formatColor(double value, String code) {
  final m = RegExp(r'\[([A-Za-z]+)\]').firstMatch(_pick(_sections(code), value));
  final rgb = m == null ? null : _colors[m[1]!.toLowerCase()];
  return rgb == null ? null : 0xFF000000 | rgb;
}

String formatValue(double value, String code, {bool date1904 = false}) {
  final sections = _sections(code);
  if (value.isNaN || value.isInfinite) return '$value';
  final section = _pick(sections, value);
  final magnitude = sections.length >= 2 && value < 0 ? -value : value;
  final cleaned = _clean(section);
  if (cleaned.trim().toLowerCase() == 'general' || cleaned.trim().isEmpty) {
    return general(magnitude == value || sections.length < 2 ? value : -magnitude);
  }
  if (isDateFormat(cleaned)) return _date(value, cleaned, date1904: date1904);
  final tokens = _tokens(cleaned);
  if (tokens.any((t) => t.kind == '/')) return _fraction(magnitude, tokens);
  return _number(magnitude, tokens);
}

String general(double value) {
  if (value == value.roundToDouble() && value.abs() < 1e11) return value.toInt().toString();
  final abs = value.abs();
  if (abs >= 1e11 || abs < 1e-9) {
    final s = value.toStringAsExponential(5).replaceAll(RegExp(r'\.?0+e'), 'e');
    final m = RegExp(r'^(-?[\d.]+)e([+-])(\d+)$').firstMatch(s)!;
    return '${m[1]}E${m[2]}${m[3]!.padLeft(2, '0')}';
  }
  final digits = math.max(0, 10 - (abs >= 1 ? (math.log(abs) / math.ln10).floor() : 0));
  var s = value.toStringAsFixed(math.min(digits, 20));
  if (s.contains('.')) s = s.replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '');
  return s;
}

typedef _Token = ({String kind, String text});

List<_Token> _tokens(String section) {
  final out = <_Token>[];
  for (var i = 0; i < section.length; i++) {
    final c = section[i];
    if (c == '"') {
      final end = section.indexOf('"', i + 1);
      out.add((kind: 'literal', text: section.substring(i + 1, end < 0 ? section.length : end)));
      i = end < 0 ? section.length : end;
    } else if (c == '\\' && i + 1 < section.length) {
      out.add((kind: 'literal', text: section[++i]));
    } else if (c == '_' && i + 1 < section.length) {
      i++;
      out.add((kind: 'literal', text: ' '));
    } else if (c == '*' && i + 1 < section.length) {
      i++;
    } else if ('0#?'.contains(c)) {
      out.add((kind: 'digit', text: c));
    } else if (c == '.' || c == ',' || c == '%' || c == '/') {
      out.add((kind: c, text: c));
    } else if ((c == 'E' || c == 'e') && i + 1 < section.length && (section[i + 1] == '+' || section[i + 1] == '-')) {
      out.add((kind: 'E', text: section[++i]));
    } else if (c == '@') {
      out.add((kind: 'literal', text: ''));
    } else {
      out.add((kind: 'literal', text: c));
    }
  }
  return out;
}

String _fraction(double value, List<_Token> tokens) {
  final slash = tokens.indexWhere((t) => t.kind == '/');
  final left = tokens.sublist(0, slash);
  final right = tokens.sublist(slash + 1);
  final firstDigit = left.indexWhere((t) => t.kind == 'digit');
  final prefix = left.take(firstDigit < 0 ? 0 : firstDigit).map((t) => t.text).join();
  final space = left.lastIndexWhere((t) => t.kind == 'literal' && t.text.trim().isEmpty);
  final mixed = space > firstDigit && left.sublist(0, space).any((t) => t.kind == 'digit');
  final denominatorEnd = right.lastIndexWhere((t) => t.kind == 'digit' || (t.kind == 'literal' && RegExp(r'^\d$').hasMatch(t.text)));
  final denominatorTokens = right.take(denominatorEnd + 1).toList();
  final suffix = right.skip(denominatorEnd + 1).map((t) => t.text).join();
  final fixed = denominatorTokens.every((t) => t.kind == 'literal') ? int.tryParse(denominatorTokens.map((t) => t.text).join()) : null;
  final places = denominatorTokens.where((t) => t.kind == 'digit').length;
  final magnitude = value.abs();
  var whole = mixed ? magnitude.truncate() : 0;
  final rest = magnitude - whole;
  var numerator = 0;
  var denominator = fixed ?? 1;
  if (fixed != null && fixed > 0) {
    numerator = (rest * fixed).round();
  } else {
    var best = double.infinity;
    final limit = math.min(math.pow(10, math.max(1, places)).toInt() - 1, 9999);
    for (var d = 1; d <= limit; d++) {
      final n = (rest * d).round();
      final error = (rest - n / d).abs();
      if (error < best - 1e-12) {
        best = error;
        numerator = n;
        denominator = d;
      }
      if (error == 0) break;
    }
  }
  if (mixed && numerator == denominator) {
    whole++;
    numerator = 0;
  }
  final out = StringBuffer(prefix);
  if (value < 0) out.write('-');
  if (mixed) {
    if (whole != 0 || numerator == 0) out.write(whole);
    if (numerator != 0) out.write('${whole != 0 ? ' ' : ''}$numerator/$denominator');
  } else {
    out.write('$numerator/$denominator');
  }
  out.write(suffix);
  return out.toString();
}

String _number(double value, List<_Token> tokens) {
  final first = tokens.indexWhere((t) => t.kind == 'digit');
  if (first < 0) return tokens.map((t) => t.text).join();
  final last = tokens.lastIndexWhere((t) => t.kind == 'digit');
  final prefix = tokens.take(first).map((t) => t.text).join();
  final suffix = StringBuffer();
  final body = <_Token>[];
  for (final (i, t) in tokens.indexed) {
    if (i < first) continue;
    if (i > last) {
      if (t.kind == ',' && body.isNotEmpty) {
        body.add(t);
      } else {
        suffix.write(t.text);
      }
    } else if (t.kind == 'literal' && body.any((b) => b.kind == '.' || b.kind == 'E')) {
      suffix.write(t.text);
    } else {
      body.add(t);
    }
  }
  var v = value;
  if (tokens.any((t) => t.kind == '%')) v *= 100;
  final exponentAt = body.indexWhere((t) => t.kind == 'E');
  final mantissa = exponentAt < 0 ? body : body.sublist(0, exponentAt);
  final exponentDigits = exponentAt < 0 ? 0 : body.skip(exponentAt + 1).where((t) => t.kind == 'digit').length;
  final point = mantissa.indexWhere((t) => t.kind == '.');
  final integer = point < 0 ? mantissa : mantissa.sublist(0, point);
  final fraction = point < 0 ? <_Token>[] : mantissa.sublist(point + 1).where((t) => t.kind == 'digit').toList();
  var trailingCommas = 0;
  for (var i = integer.length - 1; i >= 0 && integer[i].kind == ','; i--) {
    trailingCommas++;
  }
  var scaling = trailingCommas;
  for (var i = mantissa.length - 1; point >= 0 && i > point && mantissa[i].kind == ','; i--) {
    scaling++;
  }
  v /= math.pow(1000, scaling);
  final grouping = integer.take(integer.length - trailingCommas).any((t) => t.kind == ',');
  final integerDigits = integer.where((t) => t.kind == 'digit').toList();
  final minInteger = integerDigits.where((t) => t.text == '0').length;
  final minFraction = fraction.where((t) => t.text == '0').length;
  var exponent = 0;
  if (exponentAt >= 0 && v != 0) {
    final step = math.max(1, integerDigits.length);
    exponent = (math.log(v.abs()) / math.ln10).floor();
    if (step > 1) exponent = (exponent / step).floor() * step;
    v /= math.pow(10, exponent);
  }
  var text = v.abs().toStringAsFixed(fraction.length);
  if (double.parse(text) >= 10 && exponentAt >= 0 && integerDigits.length <= 1) {
    exponent++;
    text = (v.abs() / 10).toStringAsFixed(fraction.length);
  }
  final parts = text.split('.');
  var whole = parts.first;
  var decimals = parts.length > 1 ? parts[1] : '';
  while (decimals.length > minFraction && decimals.endsWith('0')) {
    decimals = decimals.substring(0, decimals.length - 1);
  }
  if (whole == '0' && minInteger == 0) whole = '';
  if (integer.any((t) => t.kind == 'literal')) {
    whole = _place(whole, integer);
  } else {
    whole = whole.padLeft(minInteger, '0');
    if (grouping) {
      whole = whole.replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => ',');
    }
  }
  final out = StringBuffer(prefix);
  if (value < 0 && v.abs() >= 0.5 * math.pow(10, -fraction.length)) out.write('-');
  out.write(whole);
  if (point >= 0 && (decimals.isNotEmpty || fraction.isNotEmpty)) out.write('.$decimals');
  if (exponentAt >= 0) {
    final sign = exponent < 0 ? '-' : (body[exponentAt].text == '+' ? '+' : '');
    out.write('E$sign${exponent.abs().toString().padLeft(exponentDigits, '0')}');
  }
  out.write(suffix);
  return out.toString();
}

String _date(double serial, String section, {required bool date1904}) {
  final days = serial.floor();
  var seconds = ((serial - days) * 86400).round();
  var day = days;
  if (seconds >= 86400) {
    day++;
    seconds -= 86400;
  }
  final base = date1904 ? DateTime.utc(1904) : (day >= 61 ? DateTime.utc(1899, 12, 30) : DateTime.utc(1899, 12, 31));
  final date = base.add(Duration(days: day));
  final hours = seconds ~/ 3600;
  final minutes = seconds % 3600 ~/ 60;
  final secs = seconds % 60;
  final meridiem = RegExp('AM/PM|A/P', caseSensitive: false).hasMatch(section);
  final out = StringBuffer();
  var afterHour = false;
  for (var i = 0; i < section.length;) {
    final rest = section.substring(i);
    final lower = rest.toLowerCase();
    String run(String c) => RegExp('^$c+', caseSensitive: false).firstMatch(rest)![0]!;
    if (rest.startsWith('"')) {
      final end = section.indexOf('"', i + 1);
      out.write(section.substring(i + 1, end < 0 ? section.length : end));
      i = end < 0 ? section.length : end + 1;
    } else if (rest.startsWith(r'\') && rest.length > 1) {
      out.write(rest[1]);
      i += 2;
    } else if (rest.startsWith('_') && rest.length > 1) {
      out.write(' ');
      i += 2;
    } else if (rest.startsWith('*') && rest.length > 1) {
      i += 2;
    } else if (lower.startsWith('[h')) {
      final end = section.indexOf(']', i);
      out.write('${days * 24 + hours}'.padLeft(end - i - 1, '0'));
      i = end + 1;
      afterHour = true;
    } else if (lower.startsWith('[m')) {
      final end = section.indexOf(']', i);
      out.write('${(days * 24 + hours) * 60 + minutes}'.padLeft(end - i - 1, '0'));
      i = end + 1;
    } else if (lower.startsWith('[s')) {
      final end = section.indexOf(']', i);
      out.write('${((days * 24 + hours) * 60 + minutes) * 60 + secs}'.padLeft(end - i - 1, '0'));
      i = end + 1;
    } else if (lower.startsWith('am/pm')) {
      out.write(hours < 12 ? 'AM' : 'PM');
      i += 5;
    } else if (lower.startsWith('a/p')) {
      out.write(hours < 12 ? 'A' : 'P');
      i += 3;
    } else if (lower.startsWith('y')) {
      final n = run('y').length;
      out.write(n <= 2 ? '${date.year % 100}'.padLeft(2, '0') : '${date.year}');
      i += n;
    } else if (lower.startsWith('d')) {
      final n = run('d').length;
      out.write(switch (n) {
        1 => '${date.day}',
        2 => '${date.day}'.padLeft(2, '0'),
        3 => _days[date.weekday - 1].substring(0, 3),
        _ => _days[date.weekday - 1],
      });
      i += n;
    } else if (lower.startsWith('h')) {
      final n = run('h').length;
      final h = meridiem ? (hours % 12 == 0 ? 12 : hours % 12) : hours;
      out.write(n >= 2 ? '$h'.padLeft(2, '0') : '$h');
      i += n;
      afterHour = true;
    } else if (lower.startsWith('m')) {
      final n = run('m').length;
      final ahead = section.substring(i + n).replaceAll(RegExp(r'^[^a-zA-Z]*'), '').toLowerCase();
      final minute = n <= 2 && (afterHour || ahead.startsWith('s'));
      if (minute) {
        out.write(n == 2 ? '$minutes'.padLeft(2, '0') : '$minutes');
      } else {
        final month = _months[date.month - 1];
        out.write(switch (n) {
          1 => '${date.month}',
          2 => '${date.month}'.padLeft(2, '0'),
          3 => month.substring(0, 3),
          5 => month[0],
          _ => month,
        });
      }
      afterHour = false;
      i += n;
    } else if (lower.startsWith('s')) {
      final n = run('s').length;
      out.write(n >= 2 ? '$secs'.padLeft(2, '0') : '$secs');
      i += n;
      final fraction = RegExp(r'^\.0+').firstMatch(section.substring(i));
      if (fraction != null) {
        final digits = fraction[0]!.length - 1;
        final part = ((serial * 86400) % 1).toStringAsFixed(digits).substring(1);
        out.write(part);
        i += fraction[0]!.length;
      }
    } else {
      out.write(section[i]);
      i++;
    }
  }
  return out.toString();
}

String _place(String digits, List<_Token> pattern) {
  final out = <String>[];
  var remaining = digits;
  final slots = pattern.where((t) => t.kind == 'digit').length;
  var slot = 0;
  for (final t in pattern.reversed) {
    if (t.kind == 'literal') {
      out.add(t.text);
    } else if (t.kind == 'digit') {
      slot++;
      if (remaining.isNotEmpty) {
        final take = slot == slots ? remaining.length : 1;
        out.add(remaining.substring(remaining.length - take));
        remaining = remaining.substring(0, remaining.length - take);
      } else if (t.text == '0') {
        out.add('0');
      } else if (t.text == '?') {
        out.add(' ');
      }
    }
  }
  return out.reversed.join();
}
