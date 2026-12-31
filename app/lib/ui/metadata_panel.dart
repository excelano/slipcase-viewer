// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:office_view/office_view.dart';
import 'package:slpc/slpc.dart' as slpc;

import '../l10n/app_localizations.dart';
import '../metadata.dart';
import '../opening.dart';
import 'source_view.dart';

class MetadataContent {
  const MetadataContent({
    required this.header,
    required this.sections,
    required this.emptyNote,
    required this.copySourceLabel,
    this.source,
    String? shownSource,
    this.members = const [],
  }) : shownSource = shownSource ?? source;

  factory MetadataContent.flyleaf(slpc.Container container, AppLocalizations l10n) {
    final outline = FlyleafOutline.of(container.flyleaf);
    return MetadataContent(
      header: 'Slipcase ${container.version} · ${slpc.displayName(container.contentName)}',
      sections: [
        MetadataSection(outline.general),
        for (final p in outline.profiles)
          MetadataSection(
            p.fields.toList(),
            title: p.title,
            subtitle: p.version == null ? p.uri : '${p.uri} · ${l10n.profileVersion(p.version!)}',
          ),
      ],
      emptyNote: l10n.onlyRequiredKeys,
      copySourceLabel: l10n.copyFlyleaf,
      source: container.flyleafText,
      members: container.otherMembers,
    );
  }

  factory MetadataContent.toml(OpenedToml opened, AppLocalizations l10n) => MetadataContent(
    header: 'TOML',
    sections: [MetadataSection(tomlNodes(opened.document))],
    emptyNote: l10n.emptyToml,
    copySourceLabel: l10n.copySource,
    source: opened.text,
  );

  factory MetadataContent.odf(OdfPackage package, AppLocalizations l10n) {
    final meta = package.meta;
    final kind = switch (package.kind) {
      OdfKind.text => l10n.odfText,
      OdfKind.spreadsheet => l10n.odfSpreadsheet,
      OdfKind.presentation => l10n.odfPresentation,
      OdfKind.other => 'OpenDocument',
    };
    final problem = package.metaProblem;
    return MetadataContent(
      header: meta?.generator == null ? kind : '$kind · ${generatorLabel(meta!.generator!)}',
      sections: [
        if (meta != null)
          for (final (fields, title) in [
            (meta.dublinCore, 'Dublin Core'),
            (meta.odf, 'OpenDocument'),
            (meta.custom, l10n.customProperties),
          ])
            if (fields.isNotEmpty) MetadataSection(fields.map(metaNode).toList(), title: title),
      ],
      emptyNote: problem == null ? l10n.noOdfMetadata : l10n.metaUnreadable(problem),
      copySourceLabel: l10n.copyMetaXml,
      source: meta?.source,
      shownSource: meta?.indentedSource,
    );
  }

  final String header;
  final List<MetadataSection> sections;
  final String emptyNote;
  final String copySourceLabel;
  final String? source;
  final String? shownSource;
  final List<String> members;
}

sealed class _Row {
  const _Row();
}

final class _SectionRow extends _Row {
  const _SectionRow(this.title, [this.subtitle]);

  final String title;
  final String? subtitle;
}

final class _NoteRow extends _Row {
  const _NoteRow(this.text);

  final String text;
}

final class _NodeRow extends _Row {
  const _NodeRow(this.node, this.depth);

  final MetadataNode node;
  final int depth;
}

final class _MemberRow extends _Row {
  const _MemberRow(this.name);

  final String name;
}

class MetadataPanel extends StatefulWidget {
  const MetadataPanel({super.key, required this.content, this.scrollController});

  final MetadataContent content;
  final ScrollController? scrollController;

  @override
  State<MetadataPanel> createState() => _MetadataPanelState();
}

class _MetadataPanelState extends State<MetadataPanel> {
  late final Set<String> _expanded = {
    for (final s in widget.content.sections) ...s.nodes.map((n) => n.path),
  };
  bool _source = false;
  String _query = '';

  List<_Row> _rows(AppLocalizations l10n) {
    final rows = <_Row>[];
    void add(MetadataNode node, int depth) {
      if (_query.isNotEmpty && !node.matches(_query)) return;
      rows.add(_NodeRow(node, depth));
      if (_query.isNotEmpty || _expanded.contains(node.path)) {
        for (final child in node.children) {
          add(child, depth + 1);
        }
      }
    }

    for (final section in widget.content.sections) {
      final start = rows.length;
      for (final node in section.nodes) {
        add(node, 0);
      }
      final title = section.title;
      if (title != null && (_query.isEmpty || rows.length > start)) {
        rows.insert(start, _SectionRow(title, section.subtitle));
      }
    }
    if (_query.isEmpty) {
      if (rows.isEmpty) rows.add(_NoteRow(widget.content.emptyNote));
      final members = widget.content.members;
      if (members.isNotEmpty) {
        rows.add(_SectionRow(l10n.otherMembers));
        rows.add(_NoteRow(l10n.otherMembersNote));
        rows.addAll(members.map(_MemberRow.new));
      }
    } else if (rows.isEmpty) {
      rows.add(_NoteRow(l10n.noMatches));
    }
    return rows;
  }

  void _copy(String text) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(AppLocalizations.of(context).copied)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final content = widget.content;
    final source = content.source;
    final header = Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              content.header,
              style: theme.textTheme.titleSmall,
              overflow: TextOverflow.ellipsis,
              maxLines: 2,
            ),
          ),
          if (source != null)
            IconButton(
              tooltip: content.copySourceLabel,
              icon: const Icon(Icons.copy_all_outlined),
              onPressed: () => _copy(source),
            )
          else
            const SizedBox(height: 48),
        ],
      ),
    );
    final children = <Widget>[header];
    if (source != null) {
      children.add(
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SegmentedButton<bool>(
            segments: [
              ButtonSegment(
                value: false,
                label: Text(l10n.tree),
                icon: const Icon(Icons.account_tree_outlined),
              ),
              ButtonSegment(value: true, label: Text(l10n.source), icon: const Icon(Icons.code)),
            ],
            selected: {_source},
            onSelectionChanged: (s) => setState(() => _source = s.single),
          ),
        ),
      );
      children.add(const SizedBox(height: 8));
    }
    if (_source && source != null) {
      return ListView(
        controller: widget.scrollController,
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          ...children,
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SourceView(text: content.shownSource ?? source),
          ),
        ],
      );
    }
    final rows = _rows(l10n);
    if (content.sections.any((s) => s.nodes.isNotEmpty)) {
      children.add(
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            decoration: InputDecoration(
              hintText: l10n.search,
              prefixIcon: const Icon(Icons.search),
              isDense: true,
              border: const OutlineInputBorder(),
            ),
            onChanged: (q) => setState(() => _query = q.trim()),
          ),
        ),
      );
    }
    return ListView.builder(
      controller: widget.scrollController,
      padding: const EdgeInsets.only(bottom: 16),
      itemCount: children.length + rows.length,
      itemBuilder: (context, i) =>
          i < children.length ? children[i] : _row(context, rows[i - children.length]),
    );
  }

  Widget _row(BuildContext context, _Row row) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return switch (row) {
      _SectionRow(:final title, :final subtitle) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary),
            ),
            if (subtitle != null) SelectableText(subtitle, style: muted),
          ],
        ),
      ),
      _NoteRow(:final text) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Text(text, style: muted),
      ),
      _MemberRow(:final name) => ListTile(
        dense: true,
        leading: const Icon(Icons.insert_drive_file_outlined, size: 20),
        title: Text(slpc.displayName(name)),
      ),
      _NodeRow(:final node, :final depth) => _NodeTile(
        node: node,
        depth: depth,
        expanded: _query.isNotEmpty || _expanded.contains(node.path),
        typeLabel: _typeLabel(l10n, node.type),
        onToggle: node.isLeaf
            ? null
            : () => setState(() {
                if (!_expanded.remove(node.path)) _expanded.add(node.path);
              }),
        onCopyValue: node.value == null ? null : () => _copy(node.value!),
        onCopyPath: () => _copy(node.path),
      ),
    };
  }

  String _typeLabel(AppLocalizations l10n, ValueType type) => switch (type) {
    ValueType.table => l10n.typeTable,
    ValueType.array => l10n.typeArray,
    ValueType.string => l10n.typeString,
    ValueType.integer => l10n.typeInteger,
    ValueType.float => l10n.typeFloat,
    ValueType.boolean => l10n.typeBoolean,
    ValueType.dateTime => l10n.typeDateTime,
    ValueType.date => l10n.typeDate,
    ValueType.time => l10n.typeTime,
    ValueType.duration => l10n.typeDuration,
  };
}

class _NodeTile extends StatelessWidget {
  const _NodeTile({
    required this.node,
    required this.depth,
    required this.expanded,
    required this.typeLabel,
    required this.onToggle,
    required this.onCopyValue,
    required this.onCopyPath,
  });

  final MetadataNode node;
  final int depth;
  final bool expanded;
  final String typeLabel;
  final VoidCallback? onToggle;
  final VoidCallback? onCopyValue;
  final VoidCallback onCopyPath;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final muted = theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return InkWell(
      onTap: onToggle,
      child: Padding(
        padding: EdgeInsets.only(left: 8.0 + depth * 16, right: 0, top: 2, bottom: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 24,
              height: 32,
              child: onToggle == null
                  ? null
                  : Icon(expanded ? Icons.expand_more : Icons.chevron_right, size: 20),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: node.label,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          TextSpan(text: '  $typeLabel', style: muted),
                        ],
                      ),
                    ),
                    if (node.value != null)
                      Text(node.value!, maxLines: 4, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
            ),
            PopupMenuButton<VoidCallback>(
              icon: const Icon(Icons.more_vert, size: 18),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
              style: const ButtonStyle(
                visualDensity: VisualDensity.compact,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onSelected: (action) => action(),
              itemBuilder: (_) => [
                if (onCopyValue != null)
                  PopupMenuItem(value: onCopyValue, child: Text(l10n.copyValue)),
                PopupMenuItem(value: onCopyPath, child: Text(l10n.copyPath)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
