// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';

import 'incoming_files.dart';
import 'l10n/app_localizations.dart';
import 'language.dart';
import 'opening.dart';
import 'ui/document_page.dart';
import 'ui/home_page.dart';

const _slate = Color(0xFF38557F);

final navigatorKey = GlobalKey<NavigatorState>();

class ViewerApp extends StatefulWidget {
  const ViewerApp({super.key, this.initial = const []});

  final List<Incoming> initial;

  @override
  State<ViewerApp> createState() => _ViewerAppState();
}

class _ViewerAppState extends State<ViewerApp> {
  late final IncomingFiles _incoming = IncomingFiles(_show);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final pending = await _incoming.take();
      await clearCache(keep: pending);
      widget.initial.forEach(_show);
      pending.forEach(_show);
    });
  }

  void _show(Incoming incoming) {
    navigatorKey.currentState?.push(
      MaterialPageRoute<void>(builder: (_) => DocumentPage(incoming: incoming)),
    );
  }

  ThemeData _theme(Brightness brightness) => ThemeData(
    colorScheme: ColorScheme.fromSeed(seedColor: _slate, brightness: brightness),
  );

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navigatorKey,
      debugShowCheckedModeBanner: false,
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      locale: environmentLanguage,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: HomePage(onOpen: _show),
    );
  }
}
