// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:isolate';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:office_view/office_view.dart';

import '../handoff.dart';
import '../l10n/app_localizations.dart';
import 'deck_view.dart';
import 'notice_card.dart';
import 'workbook_view.dart';

class DocumentReader extends StatefulWidget {
  DocumentReader.odf({super.key, required OdfPackage package, required this.name, required this.onOpenIn})
    : thumbnail = package.thumbnail,
      locked = package.passwordProtected,
      _read = package.passwordProtected
          ? null
          : switch (package.kind) {
              OdfKind.text => () => Isolate.run(package.readText),
              OdfKind.spreadsheet => () => Isolate.run(package.readSheets),
              OdfKind.presentation => () => Isolate.run(package.readSlides),
              _ => null,
            };

  DocumentReader.ooxml({super.key, required OoxmlPackage package, required this.name, required this.onOpenIn})
    : thumbnail = package.thumbnail,
      locked = false,
      _read = switch (package.kind) {
        OoxmlKind.document => () => Isolate.run(package.readText),
        OoxmlKind.workbook => () => Isolate.run(package.readSheets),
        OoxmlKind.presentation => () => Isolate.run(package.readSlides),
      };

  final String name;
  final void Function(BuildContext anchor) onOpenIn;
  final Uint8List? thumbnail;
  final bool locked;
  final Future<Object> Function()? _read;

  @override
  State<DocumentReader> createState() => _DocumentReaderState();
}

class _DocumentReaderState extends State<DocumentReader> {
  late final Future<Object>? _content = widget._read?.call();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    NoticeCard notice({String? title, String? message, String? detail, bool busy = false}) => NoticeCard(
      name: widget.name,
      thumbnail: widget.thumbnail,
      title: title,
      message: message,
      detail: detail,
      busy: busy,
      onOpenIn: busy ? null : widget.onOpenIn,
    );
    final content = _content;
    if (widget.locked) return notice(title: l10n.passwordProtected);
    if (content == null) return notice(message: l10n.contentNotShownHere);
    return FutureBuilder<Object>(
      future: content,
      builder: (context, snapshot) {
        final error = snapshot.error;
        if (error != null) return notice(title: l10n.renderFailed, detail: '$error');
        final document = snapshot.data;
        if (document == null) return notice(busy: true);
        final scheme = Theme.of(context).colorScheme;
        return Column(
          children: [
            Material(
              color: scheme.surfaceContainer,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Row(
                  children: [
                    Icon(Icons.chrome_reader_mode_outlined, size: 18, color: scheme.onSurfaceVariant),
                    const SizedBox(width: 8),
                    Text(
                      l10n.readingView,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: switch (document) {
                Workbook() => WorkbookView(workbook: document),
                Deck() => DeckView(deck: document),
                FlowDocument() => SelectionArea(
                  child: FlowView(
                    document: document,
                    onLink: openLink,
                    notesTitle: l10n.notes,
                    backdrop: scheme.surfaceContainerHighest,
                  ),
                ),
                _ => throw StateError('unexpected reading model ${document.runtimeType}'),
              },
            ),
          ],
        );
      },
    );
  }
}
