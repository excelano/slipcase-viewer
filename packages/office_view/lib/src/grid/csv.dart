// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:math' as math;

import '../text/model.dart';
import 'model.dart';

const _maxRows = 100000;
const _maxColumns = 1024;
const _charWidth = 7.0;
const _rowHeight = 0.1783 * 96;
final _number = RegExp(r'^[+-]?(\d+([.,]\d+)?|\d{1,3}([.,]\d{3})+([.,]\d+)?)([eE][+-]?\d+)?%?$');

Sheet readCsv(String text, {String name = '', String? delimiter}) {
  final source = text.startsWith('﻿') ? text.substring(1) : text;
  final separator = delimiter ?? _guess(source);
  final rows = <List<String>>[];
  var row = <String>[];
  final field = StringBuffer();
  var quoted = false;
  var truncated = false;
  void endField() {
    if (row.length < _maxColumns) row.add(field.toString());
    field.clear();
  }

  void endRow() {
    endField();
    rows.add(row);
    row = <String>[];
  }

  for (var i = 0; i < source.length; i++) {
    final c = source[i];
    if (quoted) {
      if (c == '"') {
        if (i + 1 < source.length && source[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          quoted = false;
        }
      } else {
        field.write(c);
      }
    } else if (c == '"' && field.isEmpty) {
      quoted = true;
    } else if (c == separator) {
      endField();
    } else if (c == '\n' || c == '\r') {
      if (c == '\r' && i + 1 < source.length && source[i + 1] == '\n') i++;
      endRow();
      if (rows.length >= _maxRows) {
        truncated = i + 1 < source.length;
        break;
      }
    } else {
      field.write(c);
    }
  }
  if (field.isNotEmpty || row.isNotEmpty) endRow();

  final columns = rows.fold(0, (n, r) => math.max(n, r.length));
  final widths = List<double>.filled(columns, 48);
  for (final r in rows.take(1000)) {
    for (final (c, value) in r.indexed) {
      final longest = value.split('\n').fold(0, (n, line) => math.max(n, line.length));
      widths[c] = math.max(widths[c], math.min(320, longest * _charWidth + 8));
    }
  }
  const style = CellStyle(text: TextFormat(kind: FontKind.sans, size: 10));
  const numberStyle = CellStyle(text: TextFormat(kind: FontKind.sans, size: 10), align: HorizontalAlign.right);
  return Sheet(
    name,
    columnWidths: widths,
    rowHeights: [
      for (final r in rows) _rowHeight * r.fold(1, (n, v) => math.max(n, '\n'.allMatches(v).length + 1)),
    ],
    columnNumbers: [for (var i = 0; i < columns; i++) i],
    rowNumbers: [for (var i = 0; i < rows.length; i++) i],
    rows: [
      for (final r in rows)
        [
          for (final value in r)
            if (value.isEmpty)
              null
            else
              _number.hasMatch(value.trim())
                  ? GridCell(
                      paragraphs: [
                        [TextRun(value, numberStyle.text)],
                      ],
                      kind: CellKind.number,
                      style: numberStyle,
                    )
                  : GridCell(
                      paragraphs: [
                        for (final line in value.split('\n')) [TextRun(line, style.text)],
                      ],
                      style: style,
                    ),
        ],
    ],
    truncated: truncated,
  );
}

String _guess(String text) {
  final end = text.indexOf('\n');
  final line = end < 0 ? text : text.substring(0, end);
  var best = ',';
  var bestCount = 0;
  for (final candidate in [',', ';', '\t', '|']) {
    var count = 0;
    var quoted = false;
    for (var i = 0; i < line.length; i++) {
      if (line[i] == '"') quoted = !quoted;
      if (!quoted && line[i] == candidate) count++;
    }
    if (count > bestCount) {
      best = candidate;
      bestCount = count;
    }
  }
  return best;
}
