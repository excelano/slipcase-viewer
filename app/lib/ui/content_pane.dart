// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:io';
import 'dart:isolate';

import 'package:material_ui/material_ui.dart';
import 'package:office_view/office_view.dart';
import 'package:slpc/slpc.dart' as slpc;

import '../content_kind.dart';
import '../handoff.dart';
import '../l10n/app_localizations.dart';
import '../opening.dart';
import 'content_views.dart';
import 'notice_card.dart';
import 'document_reader.dart';

class ContentPane extends StatelessWidget {
  const ContentPane({super.key, required this.opened, required this.onOpenIn});

  final OpenedContainer opened;
  final void Function(BuildContext anchor) onOpenIn;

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
    return _RoutedContent(opened: opened, name: name, onOpenIn: onOpenIn);
  }
}

typedef _Route = ({ContentKind kind, File? file});

class _RoutedContent extends StatefulWidget {
  const _RoutedContent({required this.opened, required this.name, required this.onOpenIn});

  final OpenedContainer opened;
  final String name;
  final void Function(BuildContext anchor) onOpenIn;

  @override
  State<_RoutedContent> createState() => _RoutedContentState();
}

class _RoutedContentState extends State<_RoutedContent> {
  late final Future<_Route> _route = _prepare();

  Future<void> _discard() async {
    try {
      await (await _route).file?.parent.delete(recursive: true);
    } on Object {
      return;
    }
  }

  @override
  void dispose() {
    _discard();
    super.dispose();
  }

  Future<_Route> _prepare() async {
    final container = widget.opened.container;
    final path = widget.opened.incoming.path;
    final content = container.flyleaf['content'];
    final mediaType = content is Map ? content['media_type'] : null;
    final head = await contentHead(path);
    final kind = contentKind(container.contentName, mediaType is String ? mediaType : null, head);
    if (!_shown(kind)) return (kind: kind, file: null);
    if (kind == ContentKind.odf || (kind == ContentKind.ooxml && !Platform.isIOS)) {
      final size = container.contentSize;
      return (kind: size != null && size <= odfFileBytes ? kind : ContentKind.other, file: null);
    }
    var name = container.contentName;
    if (kind == ContentKind.pdf && extensionOf(name) != 'pdf') name = '$name.pdf';
    return (kind: kind, file: await extractContent(path, name));
  }

  static bool _shown(ContentKind kind) => kind != ContentKind.other;

  Widget _notice({String? message, String? title, String? detail, bool busy = false}) => NoticeCard(
    name: widget.name,
    size: widget.opened.container.contentSize,
    message: message,
    title: title,
    detail: detail,
    busy: busy,
    onOpenIn: busy ? null : widget.onOpenIn,
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return FutureBuilder<_Route>(
      future: _route,
      builder: (context, snapshot) {
        if (snapshot.hasError) return _notice(title: l10n.renderFailed, detail: '${snapshot.error}');
        final route = snapshot.data;
        if (route == null) return _notice(busy: true);
        final file = route.file;
        Widget fallback(BuildContext context) => Platform.isIOS && file != null
            ? QuickLookView(file: file)
            : _notice(title: l10n.renderFailed);
        return switch ((route.kind, file)) {
          (ContentKind.odf || ContentKind.ooxml, null) => _ContainedDocument(
            opened: widget.opened,
            name: widget.name,
            onOpenIn: widget.onOpenIn,
          ),
          (ContentKind.pdf || ContentKind.ooxml, final f?) when Platform.isIOS => QuickLookView(file: f),
          (ContentKind.pdf, final f?) => PdfContent(file: f),
          (ContentKind.image, final f?) => ImageContent(file: f, fallback: fallback),
          (ContentKind.video || ContentKind.audio, final f?) => MediaContent(
            file: f,
            audio: route.kind == ContentKind.audio,
            fallback: fallback,
          ),
          (ContentKind.text, final f?) => TextContent(file: f),
          (ContentKind.csv, final f?) => CsvContent(file: f, name: widget.name),
          _ => _notice(message: l10n.contentNotShownHere),
        };
      },
    );
  }
}

class _ContainedDocument extends StatefulWidget {
  const _ContainedDocument({required this.opened, required this.name, required this.onOpenIn});

  final OpenedContainer opened;
  final String name;
  final void Function(BuildContext anchor) onOpenIn;

  @override
  State<_ContainedDocument> createState() => _ContainedDocumentState();
}

class _ContainedDocumentState extends State<_ContainedDocument> {
  late final Future<Object> _package = _read(widget.opened.incoming.path);

  static Future<Object> _read(String path) => Isolate.run(() {
    final file = File(path).openSync();
    try {
      final bytes = slpc.Container.fromFile(file, limits: viewerLimits).readContentBytes();
      return OdfPackage.sniff(bytes) != null ? OdfPackage.read(bytes) : OoxmlPackage.read(bytes);
    } finally {
      file.closeSync();
    }
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return FutureBuilder<Object>(
      future: _package,
      builder: (context, snapshot) {
        final package = snapshot.data;
        if (package is OdfPackage) {
          return DocumentReader.odf(package: package, name: widget.name, onOpenIn: widget.onOpenIn);
        }
        if (package is OoxmlPackage) {
          return DocumentReader.ooxml(package: package, name: widget.name, onOpenIn: widget.onOpenIn);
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
