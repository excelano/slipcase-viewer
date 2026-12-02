// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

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

class NoticeCard extends StatelessWidget {
  const NoticeCard({
    super.key,
    required this.name,
    this.size,
    this.thumbnail,
    this.title,
    this.message,
    this.detail,
    this.onOpenIn,
    this.busy = false,
  });

  final String name;
  final int? size;
  final Uint8List? thumbnail;
  final String? title;
  final String? message;
  final String? detail;
  final void Function(BuildContext anchor)? onOpenIn;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final picture = thumbnail;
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
                  if (picture != null)
                    DecoratedBox(
                      decoration: BoxDecoration(border: Border.all(color: theme.dividerColor)),
                      child: Image.memory(picture, width: 160, gaplessPlayback: true),
                    )
                  else
                    Icon(Icons.description_outlined, size: 48, color: theme.colorScheme.primary),
                  const SizedBox(height: 12),
                  SelectableText(name, style: theme.textTheme.titleMedium, textAlign: TextAlign.center),
                  if (size != null) ...[
                    const SizedBox(height: 4),
                    Text(formatSize(context, size!), style: theme.textTheme.bodySmall),
                  ],
                  if (busy) ...[
                    const SizedBox(height: 16),
                    const LinearProgressIndicator(),
                  ],
                  if (title != null) ...[
                    const SizedBox(height: 16),
                    Text(title!, style: theme.textTheme.titleSmall, textAlign: TextAlign.center),
                  ],
                  if (message != null) ...[
                    const SizedBox(height: 16),
                    Text(message!, textAlign: TextAlign.center),
                  ],
                  if (detail != null) ...[
                    const SizedBox(height: 4),
                    SelectableText(detail!, textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
                  ],
                  if (onOpenIn != null) ...[
                    const SizedBox(height: 16),
                    Builder(
                      builder: (anchor) => FilledButton.icon(
                        onPressed: () => onOpenIn!(anchor),
                        icon: const Icon(Icons.ios_share),
                        label: Text(l10n.openIn),
                      ),
                    ),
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
