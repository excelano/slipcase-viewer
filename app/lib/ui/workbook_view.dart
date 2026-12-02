// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:material_ui/material_ui.dart';
import 'package:office_view/office_view.dart';

import '../handoff.dart';
import '../l10n/app_localizations.dart';

class WorkbookView extends StatefulWidget {
  const WorkbookView({super.key, required this.workbook});

  final Workbook workbook;

  @override
  State<WorkbookView> createState() => _WorkbookViewState();
}

class _WorkbookViewState extends State<WorkbookView> {
  late int _index = widget.workbook.active;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final sheets = widget.workbook.sheets;
    final sheet = sheets.isEmpty ? null : sheets[_index];
    return Column(
      children: [
        if (sheet != null && sheet.truncated)
          Material(
            color: scheme.tertiaryContainer,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Text(
                l10n.sheetTruncated(sheet.rowHeights.length),
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.onTertiaryContainer),
              ),
            ),
          ),
        Expanded(
          child: sheet == null || sheet.isEmpty
              ? Center(child: Text(l10n.emptySheet, style: theme.textTheme.bodyMedium))
              : SheetView(
                  key: ValueKey(_index),
                  sheet: sheet,
                  onLink: openLink,
                  headerColor: scheme.surfaceContainer,
                  headerTextColor: scheme.onSurfaceVariant,
                ),
        ),
        if (sheets.length > 1)
          Material(
            color: scheme.surfaceContainer,
            child: SafeArea(
              top: false,
              child: SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  children: [
                    for (final (i, s) in sheets.indexed)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(s.name),
                          selected: i == _index,
                          showCheckmark: false,
                          onSelected: (_) => setState(() => _index = i),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
