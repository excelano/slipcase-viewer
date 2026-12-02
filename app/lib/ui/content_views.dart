// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:office_view/office_view.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:video_player/video_player.dart';

import '../l10n/app_localizations.dart';
import 'workbook_view.dart';

const textBytes = 4 * 1024 * 1024;
const csvBytes = 32 * 1024 * 1024;

class QuickLookView extends StatelessWidget {
  const QuickLookView({super.key, required this.file});

  final File file;

  @override
  Widget build(BuildContext context) => UiKitView(
    viewType: 'com.excelano.slipcase.viewer/quicklook',
    creationParams: {'path': file.path},
    creationParamsCodec: const StandardMessageCodec(),
  );
}

class PdfContent extends StatelessWidget {
  const PdfContent({super.key, required this.file});

  final File file;

  @override
  Widget build(BuildContext context) => PdfViewer.file(file.path);
}

class ImageContent extends StatelessWidget {
  const ImageContent({super.key, required this.file, required this.fallback});

  final File file;
  final WidgetBuilder fallback;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Theme.of(context).colorScheme.surfaceContainerHighest,
    child: InteractiveViewer(
      maxScale: 8,
      child: Center(
        child: Image.file(
          file,
          fit: BoxFit.contain,
          gaplessPlayback: true,
          errorBuilder: (context, _, _) => fallback(context),
        ),
      ),
    ),
  );
}

typedef _Read = ({String text, bool truncated});

Future<_Read> _readText(File file, int limit) => Isolate.run(() {
  final handle = file.openSync();
  try {
    final length = handle.lengthSync();
    final bytes = handle.readSync(math.min(length, limit));
    return (text: utf8.decode(bytes, allowMalformed: true), truncated: length > limit);
  } finally {
    handle.closeSync();
  }
});

class TextContent extends StatefulWidget {
  const TextContent({super.key, required this.file});

  final File file;

  @override
  State<TextContent> createState() => _TextContentState();
}

class _TextContentState extends State<TextContent> {
  late final Future<_Read> _text = _readText(widget.file, textBytes);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return FutureBuilder<_Read>(
      future: _text,
      builder: (context, snapshot) {
        final read = snapshot.data;
        if (read == null) return const Center(child: CircularProgressIndicator());
        final lines = const LineSplitter().convert(read.text);
        final style = theme.textTheme.bodyMedium?.copyWith(fontFamily: 'monospace', height: 1.4);
        return Column(
          children: [
            if (read.truncated) _Banner(l10n.textTruncated),
            Expanded(
              child: SelectionArea(
                child: ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: lines.length,
                  itemBuilder: (context, i) => Text(lines[i].isEmpty ? ' ' : lines[i], style: style),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class CsvContent extends StatefulWidget {
  const CsvContent({super.key, required this.file, required this.name});

  final File file;
  final String name;

  @override
  State<CsvContent> createState() => _CsvContentState();
}

class _CsvContentState extends State<CsvContent> {
  late final Future<(Workbook, bool)> _book = _read(widget.file, widget.name);

  static Future<(Workbook, bool)> _read(File file, String name) => Isolate.run(() async {
    final read = await _readText(file, csvBytes);
    final tsv = name.toLowerCase().endsWith('.tsv');
    return (Workbook([readCsv(read.text, name: name, delimiter: tsv ? '\t' : null)]), read.truncated);
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return FutureBuilder<(Workbook, bool)>(
      future: _book,
      builder: (context, snapshot) {
        final data = snapshot.data;
        if (data == null) return const Center(child: CircularProgressIndicator());
        return Column(
          children: [
            if (data.$2) _Banner(l10n.textTruncated),
            Expanded(child: WorkbookView(workbook: data.$1)),
          ],
        );
      },
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.tertiaryContainer,
      child: SizedBox(
        width: double.infinity,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Text(text, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onTertiaryContainer)),
        ),
      ),
    );
  }
}

class MediaContent extends StatefulWidget {
  const MediaContent({super.key, required this.file, required this.audio, required this.fallback});

  final File file;
  final bool audio;
  final WidgetBuilder fallback;

  @override
  State<MediaContent> createState() => _MediaContentState();
}

class _MediaContentState extends State<MediaContent> {
  late final VideoPlayerController _player = VideoPlayerController.file(widget.file);
  late final Future<void> _ready = _player.initialize();

  @override
  void initState() {
    super.initState();
    _player.addListener(_changed);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _player.removeListener(_changed);
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return FutureBuilder<void>(
      future: _ready,
      builder: (context, snapshot) {
        if (snapshot.hasError) return widget.fallback(context);
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final value = _player.value;
        if (value.hasError) return widget.fallback(context);
        final total = value.duration;
        final position = value.position > total ? total : value.position;
        return Column(
          children: [
            Expanded(
              child: ColoredBox(
                color: widget.audio ? theme.colorScheme.surfaceContainerHighest : Colors.black,
                child: Center(
                  child: widget.audio
                      ? Icon(Icons.music_note, size: 96, color: theme.colorScheme.onSurfaceVariant)
                      : AspectRatio(
                          aspectRatio: value.aspectRatio > 0 ? value.aspectRatio : 16 / 9,
                          child: VideoPlayer(_player),
                        ),
                ),
              ),
            ),
            Material(
              color: theme.colorScheme.surfaceContainer,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: value.isPlaying ? l10n.pause : l10n.play,
                        icon: Icon(value.isPlaying ? Icons.pause : Icons.play_arrow),
                        onPressed: () {
                          if (value.isPlaying) {
                            _player.pause();
                          } else {
                            if (position >= total) _player.seekTo(Duration.zero);
                            _player.play();
                          }
                        },
                      ),
                      Text(_time(position), style: theme.textTheme.labelMedium),
                      Expanded(
                        child: Slider(
                          value: position.inMilliseconds.toDouble(),
                          max: math.max(1, total.inMilliseconds).toDouble(),
                          onChanged: (v) => _player.seekTo(Duration(milliseconds: v.round())),
                        ),
                      ),
                      Text(_time(total), style: theme.textTheme.labelMedium),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  static String _time(Duration d) {
    final s = d.inSeconds;
    final m = s ~/ 60;
    final clock = '${m % 60}'.padLeft(m >= 60 ? 2 : 1, '0');
    final rest = '${s % 60}'.padLeft(2, '0');
    return m >= 60 ? '${m ~/ 60}:$clock:$rest' : '$clock:$rest';
  }
}
