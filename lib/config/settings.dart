import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../l10n/strings.dart';
import 'idle.dart';

/// Two files in the app's private directory: the settings, and the last
/// dashboard config HA sent. Read synchronously at start - they are a few kB,
/// and waiting for a preferences plugin costs more than reading them.
abstract final class SettingsStore {
  static Directory? dir;

  static File? _file(String name) =>
      dir == null ? null : File('${dir!.path}${Platform.pathSeparator}$name');

  static String? read(String name) {
    try {
      final f = _file(name);
      return f != null && f.existsSync() ? f.readAsStringSync() : null;
    } catch (_) {
      return null;
    }
  }

  /// Written beside the file and moved over it, so a power cut leaves the old
  /// file or the new one, never half of either.
  static void write(String name, String data) {
    final f = _file(name);
    if (f == null) return;
    File('${f.path}.tmp')
      ..writeAsStringSync(data, flush: true)
      ..renameSync(f.path);
  }
}

/// Where Home Assistant is and how to prove who we are. Stored on the panel
/// and nowhere else.
class Settings {
  Settings({
    required this.url,
    required this.token,
    this.dashboard = '',
    this.cachedConfig,
    int textSize = 100,
    this.language = '',
    this.haLanguage = '',
    this.lightTheme = false,
    this.idleScreen,
    int popupTimeout = 30,
  }) {
    this.textSize = textSize;
    this.popupTimeout = popupTimeout;
  }

  String url;
  String token;

  /// Lovelace url_path of the dashboard to render; empty = the default one.
  String dashboard;

  /// The last dashboard config we fetched, so the panel has something to
  /// draw before HA answers - and something to draw when it does not.
  String? cachedConfig;

  /// In percent of the normal size.
  int get textSize => _textSize;
  set textSize(int v) => _textSize = v.clamp(minTextSize, maxTextSize);
  int _textSize = 100;
  static const minTextSize = 80, maxTextSize = 140;

  /// The panel's language: `en`, `nl`, `de`, or empty to follow Home
  /// Assistant. setup.json's `language` sets it.
  String language;

  /// Home Assistant's light theme instead of its dark one. setup.json's
  /// `theme` sets it: `light` or `dark`.
  bool lightTheme;

  /// What shows when the panel is left alone; null is nothing. setup.json's
  /// `idle_screen` sets it.
  IdleConfig? idleScreen;

  /// The language Home Assistant last said it speaks, kept so the panel
  /// starts in it before the websocket is up.
  String haLanguage;

  /// The language to draw in now: the panel's own, else HA's, else English.
  Lang get lang => langFromCode(language) ?? langFromCode(haLanguage) ?? Lang.en;

  /// Seconds untouched before a long-press page closes itself; 0 is never.
  int get popupTimeout => _popupTimeout;
  set popupTimeout(int v) => _popupTimeout = v.clamp(0, maxPopupTimeout);
  int _popupTimeout = 30;
  static const maxPopupTimeout = 600;

  static const _file = 'settings.json', _cache = 'dashboard.json';

  /// `nl`, `NL`, `nl-BE` -> `nl`; `auto`, empty, or a language the panel
  /// does not speak -> empty, which follows Home Assistant.
  static String _languageSetting(String? v) => langFromCode(v)?.name ?? '';

  /// Provisioning without a keyboard.
  ///
  /// A wall panel has no comfortable way to type a 180-character token. So on
  /// every launch the app looks for `setup.json` in its own external files
  /// directory - writable with a plain `adb push`, no storage permission - and
  /// if it is there, takes `url`, `token` and `dashboard` from it, saves them,
  /// and deletes the file. The token is there for exactly as long as it takes
  /// to read it once.
  ///
  ///   adb push setup.json /sdcard/Android/data/nl.mennovanhout.nspanel/files/setup.json
  static bool consumeSetupFile(Directory dir) {
    try {
      final f = File('${dir.path}${Platform.pathSeparator}setup.json');
      if (!f.existsSync()) return false;
      final raw = f.readAsStringSync();
      f.deleteSync();
      final j = jsonDecode(raw);
      if (j is! Map) return false;
      final s = fromSetup(j.cast<String, dynamic>(), load());
      if (s == null) return false;
      s.save();
      return true;
    } catch (e) {
      // the type only: a FormatException quotes the file, token included
      debugPrint('setup.json: ${e.runtimeType}');
      return false;
    }
  }

  /// setup.json on top of what the panel has. Partial: only the keys present
  /// are changed. Null without a url and a token.
  static Settings? fromSetup(Map<String, dynamic> j, Settings? current) {
    final url = j['url']?.toString().trim() ?? current?.url ?? '';
    final token = j['token']?.toString().trim() ?? current?.token ?? '';
    if (url.isEmpty || token.isEmpty) return null;
    return Settings(
      url: url,
      token: token,
      dashboard: j.containsKey('dashboard')
          ? (j['dashboard']?.toString().trim() ?? '')
          : (current?.dashboard ?? ''),
      cachedConfig: current?.cachedConfig,
      textSize: (j['text_size'] as num?)?.toInt() ?? current?.textSize ?? 100,
      language: j.containsKey('language')
          ? _languageSetting(j['language']?.toString())
          : current?.language ?? '',
      haLanguage: current?.haLanguage ?? '',
      popupTimeout:
          (j['popup_timeout'] as num?)?.toInt() ?? current?.popupTimeout ?? 30,
      lightTheme: j.containsKey('theme')
          ? j['theme'] == 'light'
          : current?.lightTheme ?? false,
      idleScreen: j.containsKey('idle_screen')
          ? IdleConfig.fromJson(j['idle_screen'])
          : current?.idleScreen,
    );
  }

  static Settings? load() {
    final raw = SettingsStore.read(_file);
    if (raw == null) return null;
    try {
      final j = (jsonDecode(raw) as Map).cast<String, dynamic>();
      return fromSetup(j, null)
        ?..haLanguage = j['ha_language']?.toString() ?? ''
        ..cachedConfig = SettingsStore.read(_cache);
    } catch (_) {
      return null;
    }
  }

  void save() => SettingsStore.write(
    _file,
    jsonEncode({
      'url': url,
      'token': token,
      'dashboard': dashboard,
      'text_size': textSize,
      'language': language,
      'ha_language': haLanguage,
      'popup_timeout': popupTimeout,
      'theme': lightTheme ? 'light' : 'dark',
      'idle_screen': ?idleScreen?.toJson(),
    }),
  );

  void cacheConfig(String json) {
    cachedConfig = json;
    SettingsStore.write(_cache, json);
  }

  /// The dashboard's url_path, however it was typed. People paste what the
  /// address bar shows, and that is `/dining-area/0` - the view index on the
  /// end, a slash on the front, sometimes the whole URL. HA wants `dining-area`.
  String get dashboardPath => normaliseDashboard(dashboard);

  /// The one view to draw, when the address names it (`lovelace/office`). A
  /// number is only what HA's address bar appends, and means all of them.
  String get dashboardView {
    final v = _segments(dashboard).skip(1).firstOrNull ?? '';
    return int.tryParse(v) == null ? v : '';
  }

  static List<String> _segments(String raw) {
    final s = raw.trim();
    final path = s.contains('://') ? Uri.tryParse(s)?.path ?? s : s;
    return path.split('/').where((p) => p.isNotEmpty).toList();
  }

  static String normaliseDashboard(String raw) {
    final parts = _segments(raw);
    if (parts.isEmpty) return '';
    if (parts.first == 'lovelace') return ''; // the default dashboard's own URL
    return parts.first;
  }

  Uri get base {
    var raw = url.trim();
    if (!raw.contains('://')) raw = 'http://$raw';
    return Uri.parse(raw);
  }

  Uri get wsUri {
    final b = base;
    return b.replace(
      scheme: b.scheme == 'https' ? 'wss' : 'ws',
      path: '/api/websocket',
    );
  }

  /// entity_picture and friends are relative to HA. Plain concatenation, not
  /// Uri.replace(path:), which would encode the `?` in
  /// `/api/media_player_proxy/x?token=…` and 404 every album cover.
  String resolve(String path) {
    if (!path.startsWith('/')) return path;
    final b = base;
    return '${b.scheme}://${b.authority}$path';
  }
}
