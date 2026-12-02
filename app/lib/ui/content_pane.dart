// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:slpc/slpc.dart' as slpc;

import '../l10n/app_localizations.dart';

String formatSize(BuildContext context, int bytes) {
  final l10n = AppLocalizations.of(context);
  if (bytes < 1024) return l10n.bytes(bytes);
  final locale = Localizations.localeOf(context).toString();
  final number = NumberFormat('#,##0.#', locale);
  const units = ['KB', 'MB', 'GB', 'TB'];
  var value = bytes / 1024;
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  return '${number.format(value)} ${units[unit]}';
}

class ContentPane extends StatelessWidget {
  const ContentPane({super.key, required this.container, required this.onOpenIn});

  final slpc.Container container;
  final void Function(BuildContext anchor) onOpenIn;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final problem = container.contentProblem;
    final size = container.contentSize;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Card.outlined(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.description_outlined, size: 48, color: theme.colorScheme.primary),
                  const SizedBox(height: 12),
                  SelectableText(
                    slpc.displayName(container.contentName),
                    style: theme.textTheme.titleMedium,
                    textAlign: TextAlign.center,
                  ),
                  if (size != null) ...[
                    const SizedBox(height: 4),
                    Text(formatSize(context, size), style: theme.textTheme.bodySmall),
                  ],
                  const SizedBox(height: 16),
                  if (problem == null) ...[
                    Text(l10n.contentNotShownHere, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    Builder(
                      builder: (anchor) => FilledButton.icon(
                        onPressed: () => onOpenIn(anchor),
                        icon: const Icon(Icons.ios_share),
                        label: Text(l10n.openIn),
                      ),
                    ),
                  ] else ...[
                    Text(l10n.contentUnavailable, style: theme.textTheme.titleSmall),
                    const SizedBox(height: 4),
                    SelectableText(problem, textAlign: TextAlign.center),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
