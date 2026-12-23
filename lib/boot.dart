import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'config/settings.dart';

/// Everything the app needs from Android, asked in one call: where its files
/// are, where `setup.json` lands, and whether adb asked for the setup screen.
class Boot {
  const Boot({this.settings, this.wantsSetup = false});

  final Settings? settings;
  final bool wantsSetup;

  static const _channel = MethodChannel('nl.mennovanhout.nspanel/boot');

  static Future<Boot> load() async {
    try {
      final m = await _channel.invokeMapMethod<String, dynamic>('boot');
      SettingsStore.dir = Directory(m!['files'] as String);
      final external = m['external'] as String?;
      if (external != null) Settings.consumeSetupFile(Directory(external));
      return Boot(settings: Settings.load(), wantsSetup: m['setup'] == true);
    } catch (e) {
      debugPrint('boot: $e');
      return const Boot(wantsSetup: true);
    }
  }
}
