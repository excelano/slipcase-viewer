// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:flutter/services.dart';

import 'opening.dart';

class IncomingFiles {
  IncomingFiles(this.onOpen) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'open') {
        _parse(call.arguments).forEach(onOpen);
      }
    });
  }

  static const _channel = MethodChannel('com.excelano.slipcase.viewer/files');

  final void Function(Incoming) onOpen;

  Future<List<Incoming>> take() async {
    try {
      return _parse(await _channel.invokeMethod<List<Object?>>('take'));
    } on MissingPluginException {
      return const [];
    }
  }

  static List<Incoming> _parse(Object? arguments) => [
    for (final item in (arguments as List<Object?>? ?? const []).cast<Map<Object?, Object?>>())
      if (item['path'] case final String path)
        Incoming(path, item['name'] as String? ?? path.split('/').last),
  ];
}
