// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:material_ui/material_ui.dart';
import 'package:office_view/office_view.dart';

import '../handoff.dart';
import '../l10n/app_localizations.dart';

class DeckView extends StatefulWidget {
  const DeckView({super.key, required this.deck});

  final Deck deck;

  @override
  State<DeckView> createState() => _DeckViewState();
}

class _DeckViewState extends State<DeckView> {
  final _pages = PageController();
  int _index = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _go(int index) => _pages.animateToPage(
    index,
    duration: const Duration(milliseconds: 250),
    curve: Curves.easeOut,
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final slides = widget.deck.slides;
    if (slides.isEmpty) return Center(child: Text(l10n.noSlides, style: theme.textTheme.bodyMedium));
    final slide = slides[_index];
    return Column(
      children: [
        Expanded(
          child: ColoredBox(
            color: scheme.surfaceContainerHighest,
            child: PageView.builder(
              controller: _pages,
              itemCount: slides.length,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (context, i) => _SlidePage(slide: slides[i]),
            ),
          ),
        ),
        Material(
          color: scheme.surfaceContainer,
          child: SafeArea(
            top: false,
            child: SizedBox(
              height: 48,
              child: Row(
                children: [
                  IconButton(
                    tooltip: l10n.previousSlide,
                    icon: const Icon(Icons.chevron_left),
                    onPressed: _index > 0 ? () => _go(_index - 1) : null,
                  ),
                  Expanded(
                    child: Text(
                      slide.hidden
                          ? '${l10n.slideOf(_index + 1, slides.length)} · ${l10n.hiddenSlide}'
                          : l10n.slideOf(_index + 1, slides.length),
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.nextSlide,
                    icon: const Icon(Icons.chevron_right),
                    onPressed: _index < slides.length - 1 ? () => _go(_index + 1) : null,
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

class _SlidePage extends StatelessWidget {
  const _SlidePage({required this.slide});

  final Slide slide;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final view = Material(
      elevation: 2,
      clipBehavior: Clip.antiAlias,
      child: SlideView(slide: slide, onLink: openLink),
    );
    return SelectionArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final landscape = constraints.maxWidth > constraints.maxHeight * slide.size.aspectRatio;
          if (slide.notes.isEmpty) {
            return Center(child: Padding(padding: const EdgeInsets.all(16), child: view));
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (landscape)
                SizedBox(height: constraints.maxHeight * 0.75, child: Center(child: view))
              else
                view,
              const SizedBox(height: 16),
              Text(l10n.speakerNotes, style: theme.textTheme.titleSmall),
              const SizedBox(height: 8),
              Card(
                margin: EdgeInsets.zero,
                color: Colors.white,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                      textScaler: TextScaler.linear(MediaQuery.textScalerOf(context).scale(1) * 0.6),
                    ),
                    child: BlockColumn(blocks: slide.notes, onLink: openLink),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
