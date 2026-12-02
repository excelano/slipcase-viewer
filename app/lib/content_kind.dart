// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:convert';
import 'dart:typed_data';

import 'package:office_view/office_view.dart';

enum ContentKind { odf, pdf, image, video, audio, text, csv, ooxml, other }

const _byExtension = {
  'odt': ContentKind.odf, 'ott': ContentKind.odf, 'ods': ContentKind.odf, 'ots': ContentKind.odf,
  'odp': ContentKind.odf, 'otp': ContentKind.odf,
  'pdf': ContentKind.pdf,
  'png': ContentKind.image, 'jpg': ContentKind.image, 'jpeg': ContentKind.image, 'gif': ContentKind.image,
  'webp': ContentKind.image, 'bmp': ContentKind.image, 'heic': ContentKind.image, 'heif': ContentKind.image,
  'mp4': ContentKind.video, 'm4v': ContentKind.video, 'mov': ContentKind.video, 'webm': ContentKind.video,
  'mkv': ContentKind.video, '3gp': ContentKind.video,
  'mp3': ContentKind.audio, 'm4a': ContentKind.audio, 'aac': ContentKind.audio, 'wav': ContentKind.audio,
  'ogg': ContentKind.audio, 'oga': ContentKind.audio, 'opus': ContentKind.audio, 'flac': ContentKind.audio,
  'txt': ContentKind.text, 'text': ContentKind.text, 'md': ContentKind.text, 'markdown': ContentKind.text,
  'toml': ContentKind.text, 'json': ContentKind.text, 'xml': ContentKind.text, 'yaml': ContentKind.text,
  'yml': ContentKind.text, 'log': ContentKind.text,
  'csv': ContentKind.csv, 'tsv': ContentKind.csv,
  'docx': ContentKind.ooxml, 'xlsx': ContentKind.ooxml, 'pptx': ContentKind.ooxml,
};

String extensionOf(String name) {
  final base = name.split('/').last;
  final dot = base.lastIndexOf('.');
  return dot <= 0 ? '' : base.substring(dot + 1).toLowerCase();
}

ContentKind? _byMediaType(String? type) {
  if (type == null) return null;
  final t = type.toLowerCase().split(';').first.trim();
  if (t.startsWith(odfMediaPrefix)) return ContentKind.odf;
  if (t.startsWith('application/vnd.openxmlformats-officedocument.')) return ContentKind.ooxml;
  if (t == 'application/pdf') return ContentKind.pdf;
  if (t == 'text/csv' || t == 'text/tab-separated-values') return ContentKind.csv;
  if (t.startsWith('image/')) return ContentKind.image;
  if (t.startsWith('video/')) return ContentKind.video;
  if (t.startsWith('audio/')) return ContentKind.audio;
  if (t.startsWith('text/') || t == 'application/toml' || t == 'application/json' || t == 'application/xml') {
    return ContentKind.text;
  }
  return null;
}

ContentKind contentKind(String name, String? mediaType, Uint8List head) {
  final byName = _byExtension[extensionOf(name)];
  final byType = _byMediaType(mediaType);
  if (byName != null && (byType == null || byType == byName)) return byName;
  return sniff(head) ?? byType ?? byName ?? ContentKind.other;
}

bool _starts(Uint8List b, List<int> magic, [int at = 0]) {
  if (b.length < at + magic.length) return false;
  for (var i = 0; i < magic.length; i++) {
    if (b[at + i] != magic[i]) return false;
  }
  return true;
}

ContentKind? sniff(Uint8List b) {
  if (_starts(b, ascii.encode('%PDF-'))) return ContentKind.pdf;
  if (_starts(b, [0x89, 0x50, 0x4E, 0x47]) ||
      _starts(b, [0xFF, 0xD8, 0xFF]) ||
      _starts(b, ascii.encode('GIF8')) ||
      _starts(b, ascii.encode('BM')) ||
      (_starts(b, ascii.encode('RIFF')) && _starts(b, ascii.encode('WEBP'), 8))) {
    return ContentKind.image;
  }
  if (_starts(b, ascii.encode('ftyp'), 4) && b.length >= 12) {
    final brand = ascii.decode(b.sublist(8, 12), allowInvalid: true);
    if (['heic', 'heix', 'mif1', 'msf1', 'avif'].contains(brand)) return ContentKind.image;
    if (brand.startsWith('M4A')) return ContentKind.audio;
    return ContentKind.video;
  }
  if (_starts(b, [0x1A, 0x45, 0xDF, 0xA3])) return ContentKind.video;
  if (_starts(b, ascii.encode('ID3')) || _starts(b, [0xFF, 0xFB]) || _starts(b, [0xFF, 0xF1]) ||
      _starts(b, ascii.encode('OggS')) || _starts(b, ascii.encode('fLaC')) ||
      (_starts(b, ascii.encode('RIFF')) && _starts(b, ascii.encode('WAVE'), 8))) {
    return ContentKind.audio;
  }
  if (_starts(b, [0x50, 0x4B, 0x03, 0x04])) {
    if (OdfPackage.sniff(b) != null) return ContentKind.odf;
    final nameLength = b.length >= 28 ? b[26] | b[27] << 8 : 0;
    if (b.length >= 30 + nameLength) {
      final first = ascii.decode(b.sublist(30, 30 + nameLength), allowInvalid: true);
      if (first == '[Content_Types].xml' || first.startsWith('word/') || first.startsWith('xl/') ||
          first.startsWith('ppt/') || first.startsWith('_rels/')) {
        return ContentKind.ooxml;
      }
    }
    return null;
  }
  if (b.isNotEmpty && !b.contains(0)) {
    for (var cut = 0; cut < 4 && cut < b.length; cut++) {
      try {
        utf8.decode(Uint8List.sublistView(b, 0, b.length - cut));
        return ContentKind.text;
      } on FormatException {
        continue;
      }
    }
  }
  return null;
}
