import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nspanel_app/config/settings.dart';

void main() {
  group('the dashboard field takes whatever the address bar showed', () {
    final n = Settings.normaliseDashboard;

    test('a bare url_path', () => expect(n('dining-area'), 'dining-area'));
    test('with the view index HA appends', () => expect(n('/dining-area/0'), 'dining-area'));
    test('with a named view', () => expect(n('dining-area/kitchen'), 'dining-area'));
    test('the whole URL', () => expect(n('http://10.234.50.2:8123/dining-area/0'), 'dining-area'));
    test('whitespace and stray slashes', () => expect(n('  //dining-area/ '), 'dining-area'));
    test('empty means the default dashboard', () => expect(n(''), ''));
    test('the default dashboard by its own URL', () => expect(n('/lovelace/0'), ''));
  });

  test('wsUri is derived from the base URL', () {
    expect(Settings(url: 'http://10.0.0.2:8123', token: 't').wsUri.toString(),
        'ws://10.0.0.2:8123/api/websocket');
    expect(Settings(url: 'https://ha.example.com', token: 't').wsUri.toString(),
        'wss://ha.example.com/api/websocket');
    expect(Settings(url: '10.0.0.2:8123', token: 't').wsUri.toString(), 'ws://10.0.0.2:8123/api/websocket');
  });

  test('relative entity pictures resolve against HA', () {
    final s = Settings(url: 'http://10.0.0.2:8123', token: 't');
    expect(s.resolve('/api/media_player_proxy/x?token=1'), 'http://10.0.0.2:8123/api/media_player_proxy/x?token=1');
    expect(s.resolve('https://cdn.example.com/a.jpg'), 'https://cdn.example.com/a.jpg');
  });

  group('stored on the panel', () {
    late Directory dir;
    setUp(() => SettingsStore.dir = dir = Directory.systemTemp.createTempSync('ns'));
    tearDown(() {
      SettingsStore.dir = null;
      dir.deleteSync(recursive: true);
    });

    test('nothing stored is no settings', () => expect(Settings.load(), isNull));

    test('saved and loaded again, the cached dashboard too', () {
      Settings(
          url: 'http://ha:8123',
          token: 't',
          dashboard: 'panel',
          textSize: 110,
          language: 'nl',
          haLanguage: 'de',
          popupTimeout: 0,
          lightTheme: true,
        )
        ..save()
        ..cacheConfig('{"views":[]}');
      final s = Settings.load()!;
      expect((s.url, s.token, s.dashboard, s.textSize), ('http://ha:8123', 't', 'panel', 110));
      expect((s.language, s.haLanguage, s.popupTimeout), ('nl', 'de', 0));
      expect(s.lightTheme, isTrue);
      expect(s.cachedConfig, '{"views":[]}');
    });

    test('setup.json is taken once, on top of what is there', () {
      Settings(url: 'http://ha:8123', token: 't', dashboard: 'panel').save();
      final ext = Directory('${dir.path}/ext')..createSync();
      final f = File('${ext.path}/setup.json')..writeAsStringSync('{"dashboard":"other"}');
      expect(Settings.consumeSetupFile(ext), isTrue);
      expect(f.existsSync(), isFalse, reason: 'it can hold the token');
      expect(Settings.load()!.dashboard, 'other');
      expect(Settings.load()!.token, 't');
      expect(Settings.consumeSetupFile(ext), isFalse);
    });

    test('a broken file is no crash', () {
      File('${dir.path}/settings.json').writeAsStringSync('{"url":');
      expect(Settings.load(), isNull);
    });
  });

  test('no url or token anywhere is no settings', () {
    expect(Settings.fromSetup({'dashboard': 'x'}, null), isNull);
  });
}
