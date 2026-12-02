// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:office_view/office_view.dart';

import 'app.dart';
import 'opening.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  registerFontLicenses();
  runApp(
    ViewerApp(
      initial: [for (final path in args) Incoming(path, path.split(Platform.pathSeparator).last)],
    ),
  );
}
