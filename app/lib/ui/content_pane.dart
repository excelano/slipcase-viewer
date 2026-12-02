// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:io';
import 'dart:isolate';

import 'package:material_ui/material_ui.dart';
import 'package:office_view/office_view.dart';
import 'package:slpc/slpc.dart' as slpc;

import '../l10n/app_localizations.dart';
import '../opening.dart';
import 'notice_card.dart';
import 'odf_reader.dart';

class ContentPane extends StatelessWidget {
  const ContentPane({super.key, required this.opened, required this.onOpenIn});

  final OpenedContainer opened;
  final void Function(BuildContext anchor) onOpenIn;

  static const _shownOdf = ['text', 'spreadsheet', 'presentation'];
  static const _shownExtensions = ['.odt', '.ott', '.ods', '.ots', '.odp', '.otp'];

  bool get _isShownOdf {
    final container = opened.container;
    final name = container.contentName.toLowerCase();
    final content = container.flyleaf['content'];
    final mediaType = content is Map ? content['media_type'] : null;
    return _shownExtensions.any(name.endsWith) ||
        (mediaType is String && _shownOdf.any((kind) => mediaType.startsWith('$odfMediaPrefix$kind')));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final container = opened.container;
    final name = slpc.displayName(container.contentName);
    final problem = container.contentProblem;
    if (problem != null) {
      return NoticeCard(
        name: name,
        size: container.contentSize,
        title: l10n.contentUnavailable,
        detail: problem,
      );
    }
    final size = container.contentSize;
    if (_isShownOdf && size != null && size <= odfFileBytes) {
      return _ContainedOdf(opened: opened, name: name, onOpenIn: onOpenIn);
    }
    return NoticeCard(name: name, size: size, message: l10n.contentNotShownHere, onOpenIn: onOpenIn);
  }
}

class _ContainedOdf extends StatefulWidget {
  const _ContainedOdf({required this.opened, required this.name, required this.onOpenIn});

  final OpenedContainer opened;
  final String name;
  final void Function(BuildContext anchor) onOpenIn;

  @override
  State<_ContainedOdf> createState() => _ContainedOdfState();
}

class _ContainedOdfState extends State<_ContainedOdf> {
  late final Future<OdfPackage> _package = _read(widget.opened.incoming.path);

  static Future<OdfPackage> _read(String path) => Isolate.run(() {
    final file = File(path).openSync();
    try {
      final bytes = slpc.Container.fromFile(file, limits: viewerLimits).readContentBytes();
      return OdfPackage.read(bytes);
    } finally {
      file.closeSync();
    }
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return FutureBuilder<OdfPackage>(
      future: _package,
      builder: (context, snapshot) {
        final package = snapshot.data;
        if (package != null) {
          return OdfReader(package: package, name: widget.name, onOpenIn: widget.onOpenIn);
        }
        final error = snapshot.error;
        return NoticeCard(
          name: widget.name,
          size: widget.opened.container.contentSize,
          busy: error == null,
          title: error == null ? null : l10n.renderFailed,
          detail: error?.toString(),
          onOpenIn: error == null ? null : widget.onOpenIn,
        );
      },
    );
  }
}
