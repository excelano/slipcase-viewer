// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:flutter/services.dart' show MethodChannel;
import 'package:share_plus/share_plus.dart';
import 'package:slpc/slpc.dart';
import 'package:url_launcher/url_launcher.dart';

import 'opening.dart';

const _files = MethodChannel('com.excelano.slipcase.viewer/files');

Future<void> openIn(Opened opened, {Rect? origin}) async {
  final file = switch (opened) {
    OpenedContainer(:final incoming, :final container) => await extractContent(
      incoming.path,
      container.contentName,
    ),
    _ => await _copyRaw(opened.incoming),
  };
  if (Platform.isAndroid && await _files.invokeMethod<bool>('view', file.path) == true) return;
  if (Platform.isAndroid || Platform.isIOS) {
    await SharePlus.instance.share(
      ShareParams(files: [XFile(file.path)], sharePositionOrigin: origin),
    );
  } else if (!await launchUrl(Uri.file(file.path))) {
    throw FileSystemException('no app opened the file', file.path);
  }
}

const _linkSchemes = {'http', 'https', 'mailto'};

Future<void> openLink(String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null || !_linkSchemes.contains(uri.scheme.toLowerCase())) return;
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}

Future<Directory> _handoffDirectory() async {
  final id = Random.secure().nextInt(1 << 32).toRadixString(16);
  return Directory('${(await outgoingDirectory()).path}/$id').create(recursive: true);
}

Future<File> extractContent(String containerPath, String fileName) async {
  final dir = await _handoffDirectory();
  final target = '${dir.path}/${fileName.split('/').last}';
  await Isolate.run(() {
    final source = File(containerPath).openSync();
    final sink = File(target).openSync(mode: FileMode.writeOnly);
    try {
      final container = Container.fromFile(source, limits: viewerLimits);
      for (final chunk in container.readContent()) {
        sink.writeFromSync(chunk);
      }
    } finally {
      sink.closeSync();
      source.closeSync();
    }
  });
  return File(target);
}

Future<File> _copyRaw(Incoming incoming) async {
  final dir = await _handoffDirectory();
  final name = incoming.name.split(RegExp(r'[/\\]')).last;
  return File(incoming.path).copy('${dir.path}/${name.isEmpty ? 'file' : name}');
}

Future<Uint8List> contentHead(String containerPath, {int bytes = 512}) => Isolate.run(() {
  final source = File(containerPath).openSync();
  try {
    final out = BytesBuilder(copy: false);
    for (final chunk in Container.fromFile(source, limits: viewerLimits).readContent()) {
      out.add(chunk);
      if (out.length >= bytes) break;
    }
    final head = out.takeBytes();
    return head.length > bytes ? Uint8List.sublistView(head, 0, bytes) : head;
  } finally {
    source.closeSync();
  }
});
