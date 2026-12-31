// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:slipcase_viewer/l10n/app_localizations_en.dart';
import 'package:slipcase_viewer/l10n/app_localizations.dart';
import 'package:slipcase_viewer/metadata.dart';
import 'package:slipcase_viewer/opening.dart';
import 'package:slipcase_viewer/ui/metadata_panel.dart';
import 'package:slipcase_viewer/ui/problem_view.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('toml_test'));
  tearDown(() => dir.deleteSync(recursive: true));

  Future<Opened> opened(List<int> bytes, {String name = 'slipcase.flyleaf.toml'}) {
    final path = '${dir.path}/received';
    File(path).writeAsBytesSync(bytes);
    return open(Incoming(path, name));
  }

  Widget app(Widget body) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: body),
  );

  test('a .toml file opens with every key in source order', () async {
    final toml = await opened('''
slipcase_version = "1.1"
zeta = 1
[content]
file = "report.pdf"
'''.codeUnits);
    expect(toml, isA<OpenedToml>());
    final nodes = tomlNodes((toml as OpenedToml).document);
    expect(nodes.map((n) => n.label), ['slipcase_version', 'zeta', 'content']);
    expect(nodes.last.children.single.path, 'content.file');
  });

  test('the extension counts in any case, and a byte order mark is not a key', () async {
    final toml = await opened([0xEF, 0xBB, 0xBF, ...'a = 1'.codeUnits], name: 'CONFIG.TOML');
    expect((toml as OpenedToml).document.keys, ['a']);
  });

  test('TOML in a file of another name is not taken for a document', () async {
    expect(await opened('a = 1'.codeUnits, name: 'notes.txt'), isA<NotSlipcase>());
  });

  test('a file that is not valid TOML keeps its text to show', () async {
    final bad = await opened('a = \nb = 2\n'.codeUnits);
    expect((bad as MalformedToml).text, 'a = \nb = 2\n');
  });

  test('a file that is not UTF-8 has no text to show', () async {
    final bad = await opened([0x61, 0x3D, 0xFF]);
    expect((bad as MalformedToml).text, isNull);
  });

  test('a file over the limit is not parsed', () async {
    final big = await opened(List.filled(tomlFileBytes + 1, 0x23));
    expect((big as Unreadable).overLimit, isTrue);
  });

  testWidgets('the document shows as a tree and as its source', (tester) async {
    const source = '# a comment\ntitle = "Harbour"\n';
    final content = MetadataContent.toml(
      const OpenedToml(Incoming('', 'x.toml'), {'title': 'Harbour'}, source),
      AppLocalizationsEn(),
    );
    await tester.pumpWidget(app(MetadataPanel(content: content)));
    expect(find.text('Harbour'), findsOneWidget);
    await tester.tap(find.text('Source'));
    await tester.pump();
    expect(find.text(source), findsOneWidget);
  });

  testWidgets('an empty document says so', (tester) async {
    final content = MetadataContent.toml(
      const OpenedToml(Incoming('', 'x.toml'), {}, ''),
      AppLocalizationsEn(),
    );
    await tester.pumpWidget(app(MetadataPanel(content: content)));
    expect(find.text(AppLocalizationsEn().emptyToml), findsOneWidget);
  });

  testWidgets('invalid TOML shows the reason and the text', (tester) async {
    await tester.pumpWidget(
      app(const ProblemView(opened: MalformedToml(Incoming('', 'x.toml'), 'line 1', 'a ='))),
    );
    expect(find.text(AppLocalizationsEn().malformedToml), findsOneWidget);
    expect(find.text('line 1'), findsOneWidget);
    expect(find.text('a ='), findsOneWidget);
  });
}
