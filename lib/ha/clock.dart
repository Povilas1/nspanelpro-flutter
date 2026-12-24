import 'dart:async';

import 'connection.dart';

/// Home Assistant's clock: the moment it is, in UTC, and how far its time zone
/// is ahead of that. The panel's own clock may be months off and in another
/// zone, so whatever shows or asks for a time goes by this one.
typedef HaTime = ({DateTime at, Duration zone});

const haTimeTemplate = '{{ now().isoformat() }}';

/// [haTimeTemplate] as Home Assistant rendered it; null for anything else.
HaTime? parseHaTime(Object? rendered) {
  final text = '${rendered ?? ''}'.trim();
  final at = DateTime.tryParse(text);
  final zone = RegExp(r'([+-])(\d\d):(\d\d)$').firstMatch(text);
  if (at == null || zone == null) return null;
  final minutes = int.parse(zone[2]!) * 60 + int.parse(zone[3]!);
  return (at: at.toUtc(), zone: Duration(minutes: zone[1] == '-' ? -minutes : minutes));
}

/// What time it is, asked once.
Future<HaTime> fetchHaTime(HaConnection conn) async {
  final said = Completer<HaTime>();
  final unsub = await conn.subscribe({'type': 'render_template', 'template': haTimeTemplate}, (e) {
    final time = e is Map ? parseHaTime(e['result']) : null;
    if (time != null && !said.isCompleted) said.complete(time);
  });
  try {
    return await said.future.timeout(const Duration(seconds: 5));
  } finally {
    unawaited(unsub());
  }
}
