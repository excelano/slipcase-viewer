// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:slipcase_viewer/app.dart';
import 'package:slipcase_viewer/l10n/app_localizations.dart';
import 'package:slipcase_viewer/opening.dart';
import 'package:slipcase_viewer/ui/document_page.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const hold = Duration(seconds: 4);
  const samples = String.fromEnvironment('SAMPLES');
  const german = String.fromEnvironment('SHOTS_LANG') == 'de';
  const text = german ? 'hafen-gutachten.odt' : 'harbour-survey.odt';
  const sheet = german ? 'messwerte.ods' : 'readings.ods';
  const container = german ? 'hafen-gutachten.slpc' : 'harbour-survey.slpc';

  testWidgets('App Store screens', (tester) async {
    expect(samples, isNotEmpty, reason: 'shots.sh passes --dart-define=SAMPLES');
    await tester.pumpWidget(const ViewerApp());
    await tester.pumpAndSettle();
    final l = AppLocalizations.of(navigatorKey.currentContext!);
    final wide = tester.view.physicalSize.width / tester.view.devicePixelRatio >= 840;

    Future<void> settle() async {
      for (var i = 0; i < 100 && find.byType(CircularProgressIndicator).evaluate().isNotEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      await tester.pumpAndSettle();
    }

    Future<void> open(String name) async {
      navigatorKey.currentState!.popUntil((route) => route.isFirst);
      await tester.pumpAndSettle();
      navigatorKey.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => DocumentPage(incoming: Incoming('$samples/$name', name))),
      );
      await settle();
    }

    Future<void> tap(Finder finder) async {
      await tester.tap(finder.first);
      await settle();
    }

    Future<void> shoot(String name) async {
      await tester.pumpAndSettle();
      // ignore: avoid_print
      print('SHOT $name');
      await Future<void>.delayed(hold);
    }

    await open(text);
    await shoot('1-text');

    await open(sheet);
    if (wide) await tap(find.byTooltip(l.hideMetadata));
    await shoot('2-sheet');

    await open(container);
    if (!wide) await tap(find.byTooltip(l.showMetadata));
    await shoot('3-flyleaf');

    await tap(find.text(l.source));
    await shoot('4-source');
  });
}
