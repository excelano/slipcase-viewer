// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:slpc/slpc.dart';

const viewerLimits = Limits(flyleafBytes: 256 * 1024, contentBytes: 1024 * 1024 * 1024);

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
  const Unreadable(super.incoming, this.reason, {required this.overLimit});

  final String reason;
  final bool overLimit;
}

Future<Opened> open(Incoming incoming) async {
  final RandomAccessFile file;
  try {
    file = await File(incoming.path).open();
  } on FileSystemException catch (e) {
    return Inaccessible(incoming, e.message);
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
