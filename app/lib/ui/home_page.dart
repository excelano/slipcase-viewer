// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../opening.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.onOpen});

  final void Function(Incoming) onOpen;

  Future<void> _choose() async {
    final file = await openFile();
    if (file != null) onOpen(Incoming(file.path, file.name));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.appTitle)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.inventory_2_outlined,
                  size: 64,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(height: 16),
                Text(l10n.homeHeading, style: text.headlineSmall, textAlign: TextAlign.center),
                const SizedBox(height: 12),
                Text(l10n.homeBody, style: text.bodyMedium, textAlign: TextAlign.center),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: _choose,
                  icon: const Icon(Icons.folder_open),
                  label: Text(l10n.chooseFile),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
