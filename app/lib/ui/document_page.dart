// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:material_ui/material_ui.dart';
import 'package:slpc/slpc.dart' as slpc;

import '../handoff.dart';
import '../l10n/app_localizations.dart';
import '../opening.dart';
import 'content_pane.dart';
import 'metadata_panel.dart';
import 'document_reader.dart';
import 'problem_view.dart';

const _sideBySideWidth = 840.0;

class DocumentPage extends StatefulWidget {
  const DocumentPage({super.key, required this.incoming});

  final Incoming incoming;

  @override
  State<DocumentPage> createState() => _DocumentPageState();
}

class _DocumentPageState extends State<DocumentPage> {
  late final Future<Opened> _opened = open(widget.incoming);
  bool _panelOpen = true;

  @override
  void dispose() {
    _opened.then((o) => o.close());
    super.dispose();
  }

  Future<void> _openIn(Opened opened, BuildContext anchor) async {
    final box = anchor.findRenderObject() as RenderBox?;
    final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    try {
      await openIn(opened, origin: origin);
    } on Exception catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.handoffFailed('$e'))));
    }
  }

  void _showSheet(MetadataContent content) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.5,
        minChildSize: 0.25,
        maxChildSize: 1,
        builder: (_, controller) =>
            MetadataPanel(content: content, scrollController: controller),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Opened>(
      future: _opened,
      builder: (context, snapshot) {
        final opened = snapshot.data;
        if (opened == null) {
          return Scaffold(
            appBar: AppBar(title: Text(widget.incoming.name)),
            body: const Center(child: CircularProgressIndicator()),
          );
        }
        final l10n = AppLocalizations.of(context);
        return switch (opened) {
          OpenedContainer(:final container) => _documentScaffold(
            opened,
            title: slpc.displayName(container.contentName),
            metadata: MetadataContent.flyleaf(container, l10n),
            banner: container.versionRecognised ? null : l10n.versionWarning(container.version),
            body: ContentPane(opened: opened, onOpenIn: (anchor) => _openIn(opened, anchor)),
          ),
          OpenedOdf(:final package) => _documentScaffold(
            opened,
            title: slpc.displayName(widget.incoming.name),
            metadata: MetadataContent.odf(package, l10n),
            body: DocumentReader.odf(
              package: package,
              name: slpc.displayName(widget.incoming.name),
              onOpenIn: (anchor) => _openIn(opened, anchor),
            ),
          ),
          OpenedToml() => Scaffold(
            appBar: AppBar(
              title: Text(slpc.displayName(widget.incoming.name)),
              actions: [_openInButton(opened)],
            ),
            body: MetadataPanel(content: MetadataContent.toml(opened, l10n)),
          ),
          _ => Scaffold(
            appBar: AppBar(
              title: Text(slpc.displayName(widget.incoming.name)),
              actions: [_openInButton(opened)],
            ),
            body: ProblemView(opened: opened),
          ),
        };
      },
    );
  }

  Widget _openInButton(Opened opened) {
    final l10n = AppLocalizations.of(context);
    return Builder(
      builder: (anchor) => IconButton(
        tooltip: l10n.openIn,
        icon: const Icon(Icons.ios_share),
        onPressed: () => _openIn(opened, anchor),
      ),
    );
  }

  Widget _documentScaffold(
    Opened opened, {
    required String title,
    required MetadataContent metadata,
    required Widget body,
    String? banner,
  }) {
    final l10n = AppLocalizations.of(context);
    final wide = MediaQuery.sizeOf(context).width >= _sideBySideWidth;
    final content = Column(
      children: [
        if (banner != null) _Banner(icon: Icons.warning_amber, text: banner),
        Expanded(child: body),
      ],
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          _openInButton(opened),
          IconButton(
            tooltip: wide && _panelOpen ? l10n.hideMetadata : l10n.showMetadata,
            icon: const Icon(Icons.info_outline),
            onPressed: () => wide ? setState(() => _panelOpen = !_panelOpen) : _showSheet(metadata),
          ),
        ],
      ),
      body: wide && _panelOpen
          ? Row(
              children: [
                Expanded(child: content),
                const VerticalDivider(width: 1),
                SizedBox(width: 400, child: MetadataPanel(content: metadata)),
              ],
            )
          : content,
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.tertiaryContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Icon(icon, color: scheme.onTertiaryContainer),
            const SizedBox(width: 12),
            Expanded(
              child: Text(text, style: TextStyle(color: scheme.onTertiaryContainer)),
            ),
          ],
        ),
      ),
    );
  }
}
