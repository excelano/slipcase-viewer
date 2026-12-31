// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:office_view/office_view.dart';
import 'package:path_provider/path_provider.dart';
import 'package:slpc/slpc.dart';
import 'package:toml/toml.dart';

import 'content_kind.dart';

const viewerLimits = Limits(flyleafBytes: 256 * 1024, contentBytes: 1024 * 1024 * 1024);

const odfFileBytes = 256 * 1024 * 1024;

const tomlFileBytes = 1024 * 1024;

class Incoming {
  const Incoming(this.path, this.name);

  final String path;

  final String name;
}

sealed class Opened {
  const Opened(this.incoming);

  final Incoming incoming;

  Future<void> close() async {
    final dir = File(incoming.path).parent;
    if (dir.parent.path != (await _incomingDirectory()).path) return;
    try {
      await dir.delete(recursive: true);
    } on FileSystemException {
      return;
    }
  }
}

final class OpenedContainer extends Opened {
  OpenedContainer(super.incoming, this.container, this._file);

  final Container container;
  final RandomAccessFile _file;

  @override
  Future<void> close() async {
    await _file.close();
    await super.close();
  }
}

final class OpenedOdf extends Opened {
  const OpenedOdf(super.incoming, this.package);

  final OdfPackage package;
}

final class OpenedToml extends Opened {
  const OpenedToml(super.incoming, this.document, this.text);

  final Map<String, dynamic> document;
  final String text;
}

final class MalformedToml extends Opened {
  const MalformedToml(super.incoming, this.reason, [this.text]);

  final String reason;
  final String? text;
}

final class NotSlipcase extends Opened {
  const NotSlipcase(super.incoming, this.reason, {this.flyleafText});

  final String reason;
  final String? flyleafText;
}

final class Inaccessible extends Opened {
  const Inaccessible(super.incoming, this.reason);

  final String reason;
}

final class Unreadable extends Opened {
  const Unreadable(super.incoming, this.reason, {required this.overLimit, this.odf = false});

  final String reason;
  final bool overLimit;
  final bool odf;
}

Future<Opened> open(Incoming incoming) async {
  final RandomAccessFile file;
  try {
    file = await File(incoming.path).open();
  } on FileSystemException catch (e) {
    return Inaccessible(incoming, e.message);
  }
  if (extensionOf(incoming.name) == 'toml') {
    try {
      return await _readToml(incoming, file);
    } on FileSystemException catch (e) {
      return Inaccessible(incoming, e.message);
    } finally {
      await file.close();
    }
  }
  final OdfPackage? odf;
  try {
    odf = await _readOdf(file);
  } on NotOdfException catch (e) {
    await file.close();
    return Unreadable(incoming, e.reason, overLimit: false, odf: true);
  } on _TooLarge {
    await file.close();
    return Unreadable(incoming, 'larger than $odfFileBytes bytes', overLimit: true, odf: true);
  } on FileSystemException catch (e) {
    await file.close();
    return Inaccessible(incoming, e.message);
  }
  if (odf != null) {
    await file.close();
    return OpenedOdf(incoming, odf);
  }
  try {
    return OpenedContainer(incoming, Container.fromFile(file, limits: viewerLimits), file);
  } on NotAContainer catch (e) {
    await file.close();
    return NotSlipcase(incoming, e.reason, flyleafText: e.flyleafText);
  } on UndeterminedContainer catch (e) {
    await file.close();
    return Unreadable(incoming, e.reason, overLimit: e is LimitExceeded);
  }
}

Future<Opened> _readToml(Incoming incoming, RandomAccessFile file) async {
  final length = await file.length();
  if (length > tomlFileBytes) {
    return Unreadable(incoming, 'larger than $tomlFileBytes bytes', overLimit: true);
  }
  final bytes = await file.read(length);
  final String text;
  try {
    text = utf8.decode(bytes);
  } on FormatException catch (e) {
    return MalformedToml(incoming, 'not UTF-8: ${e.message}');
  }
  try {
    return OpenedToml(incoming, await Isolate.run(() => TomlDocument.parse(text).toMap()), text);
  } on TomlException catch (e) {
    return MalformedToml(incoming, '$e', text);
  } on FormatException catch (e) {
    return MalformedToml(incoming, e.message, text);
  }
}

class _TooLarge implements Exception {}

Future<OdfPackage?> _readOdf(RandomAccessFile file) async {
  final head = await file.read(128);
  await file.setPosition(0);
  if (OdfPackage.sniff(head) == null) return null;
  final length = await file.length();
  if (length > odfFileBytes) throw _TooLarge();
  return OdfPackage.read(await file.read(length));
}

Future<Directory> _cacheRoot() async => getApplicationCacheDirectory();

Future<Directory> _incomingDirectory() async => Directory('${(await _cacheRoot()).path}/incoming');

Future<Directory> outgoingDirectory() async => Directory('${(await _cacheRoot()).path}/outgoing');

Future<void> clearCache({List<Incoming> keep = const []}) async {
  final outgoing = await outgoingDirectory();
  if (await outgoing.exists()) await outgoing.delete(recursive: true);
  final incoming = await _incomingDirectory();
  if (!await incoming.exists()) return;
  final kept = {for (final i in keep) File(i.path).parent.path};
  await for (final entry in incoming.list()) {
    if (!kept.contains(entry.path)) await entry.delete(recursive: true);
  }
}
