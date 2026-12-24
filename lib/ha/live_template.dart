import 'dart:async';

import 'package:flutter/foundation.dart';

import 'connection.dart';

/// What Home Assistant makes of a template, followed until [dispose]. HA
/// renders it again when something in it changes, and every minute when it
/// has `now()`, and sends the result only when that is another one. Null until
/// the first; the last one stays while the connection is away.
class LiveTemplate extends ValueNotifier<String?> {
  LiveTemplate(this.conn, this.template, this.variables) : super(null) {
    conn.status.addListener(_sync);
    _sync();
  }

  final HaConnection conn;
  final String template;
  final Map<String, dynamic> variables;
  Future<void> Function()? _unsub;
  int _generation = -1;
  bool _gone = false;

  static bool isTemplate(String text) => text.contains('{{') || text.contains('{%');

  Future<void> _sync() async {
    if (_gone || conn.status.value != HaStatus.online || _generation == conn.generation) return;
    final of = _generation = conn.generation;
    _unsub = null; // the old socket took its subscription along
    try {
      final unsub = await conn.subscribe({
        'type': 'render_template',
        'template': template,
        'variables': variables,
      }, (event) {
        if (!_gone && event is Map && event.containsKey('result')) value = '${event['result'] ?? ''}'.trim();
      });
      if (_gone) {
        if (of == conn.generation) await unsub();
      } else if (of == _generation) {
        _unsub = unsub;
      }
    } catch (e) {
      debugPrint('template refused: $e');
    }
  }

  @override
  void dispose() {
    _gone = true;
    conn.status.removeListener(_sync);
    _unsub?.call();
    super.dispose();
  }
}
