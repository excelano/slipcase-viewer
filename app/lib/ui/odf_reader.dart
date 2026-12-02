// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:isolate';

import 'package:material_ui/material_ui.dart';
import 'package:office_view/office_view.dart';

import '../handoff.dart';
import '../l10n/app_localizations.dart';
import 'deck_view.dart';
import 'notice_card.dart';
import 'workbook_view.dart';

class OdfReader extends StatefulWidget {
  const OdfReader({super.key, required this.package, required this.name, required this.onOpenIn});

  final OdfPackage package;
  final String name;
  final void Function(BuildContext anchor) onOpenIn;

  @override
  State<OdfReader> createState() => _OdfReaderState();
}

class _OdfReaderState extends State<OdfReader> {
  late final Future<Object>? _content = widget.package.passwordProtected
      ? null
      : switch (widget.package.kind) {
          OdfKind.text => Isolate.run(widget.package.readText),
          OdfKind.spreadsheet => Isolate.run(widget.package.readSheets),
          OdfKind.presentation => Isolate.run(widget.package.readSlides),
          _ => null,
        };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final package = widget.package;
    NoticeCard notice({String? title, String? message, String? detail, bool busy = false}) => NoticeCard(
      name: widget.name,
      thumbnail: package.thumbnail,
      title: title,
      message: message,
      detail: detail,
      busy: busy,
      onOpenIn: busy ? null : widget.onOpenIn,
    );
    final content = _content;
    if (package.passwordProtected) return notice(title: l10n.passwordProtected);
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
