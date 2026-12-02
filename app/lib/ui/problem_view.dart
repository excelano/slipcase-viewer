// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../opening.dart';
import 'source_view.dart';

class ProblemView extends StatelessWidget {
  const ProblemView({super.key, required this.opened});

  final Opened opened;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final (title, reason, flyleaf) = switch (opened) {
      NotSlipcase(:final reason, :final flyleafText) => (l10n.notAContainer, reason, flyleafText),
      Unreadable(:final reason, :final overLimit, :final odf) => (
        overLimit
            ? l10n.overLimit
            : odf
            ? l10n.unreadableDocument
            : l10n.unreadable,
        reason,
        null,
      ),
      Inaccessible(:final reason) => (l10n.inaccessible, reason, null),
      OpenedContainer() || OpenedOdf() => throw StateError('an opened document is not a problem'),
    };
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Icon(Icons.report_outlined, size: 48, color: theme.colorScheme.error),
        const SizedBox(height: 12),
        Text(title, style: theme.textTheme.titleLarge, textAlign: TextAlign.center),
        const SizedBox(height: 8),
        SelectableText(reason, textAlign: TextAlign.center),
        if (flyleaf != null) ...[
          const SizedBox(height: 24),
          Text(l10n.flyleafSource, style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          SourceView(text: flyleaf),
        ],
      ],
    );
  }
}
