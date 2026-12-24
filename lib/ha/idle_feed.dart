import 'dart:async';

import 'package:flutter/foundation.dart';

import 'clock.dart';
import 'connection.dart';

/// What the idle screen needs besides entity states: Home Assistant's clock
/// and the daily forecast. Followed while anybody has [start]ed it; what was
/// last known is kept, so the screen comes back complete.
///
/// The time is Home Assistant's, not the panel's: a wall panel without NTP can
/// be months off and in another time zone. HA renders a template with `now()`
/// again every minute, and the panel's own clock only counts in between.
class IdleFeed extends ChangeNotifier {
  IdleFeed(this.conn, this.weather);
  final HaConnection conn;

  /// The weather entity the forecast is for; empty is no forecast.
  final String weather;

  Duration? _skew;
  Duration _zone = Duration.zero;
  List<Map> _forecast = const [];
  final _unsubs = <Future<void> Function()>[];
  final _retries = <Timer>[];
  int _users = 0;
  bool get _running => _users > 0;
  int _generation = -1;
  static const _slowest = Duration(minutes: 10);

  /// The time on the wall, as the fields of a UTC [DateTime]; null until Home
  /// Assistant has said what time it is.
  DateTime? get now {
    final skew = _skew;
    return skew == null ? null : DateTime.now().toUtc().add(skew + _zone);
  }

  /// One entry per day from today on, and the day it is for.
  List<({DateTime day, Map data})> get days {
    final n = now;
    if (n == null) return const [];
    final today = DateTime.utc(n.year, n.month, n.day);
    return [
      for (final f in _forecast)
        if (DateTime.tryParse(f['datetime']?.toString() ?? '') case final at?)
          if (at.toUtc().add(_zone) case final day when !day.isBefore(today))
            (day: day, data: f),
    ];
  }

  void start() {
    if (++_users > 1) return;
    conn.status.addListener(_sync);
    _sync();
  }

  void stop() {
    if (_users == 0 || --_users > 0) return;
    _generation = -1;
    conn.status.removeListener(_sync);
    for (final u in _unsubs) {
      u();
    }
    _forget();
  }

  void _forget() {
    _unsubs.clear();
    for (final r in _retries) {
      r.cancel();
    }
    _retries.clear();
  }

  @override
  void dispose() {
    if (_running) _users = 1;
    stop();
    super.dispose();
  }

  void _sync() {
    if (conn.status.value != HaStatus.online || _generation == conn.generation) return;
    _generation = conn.generation;
    _forget(); // the old socket took its subscriptions along
    _follow({'type': 'render_template', 'template': haTimeTemplate}, _onTime);
    if (weather.isNotEmpty) {
      _follow({
        'type': 'weather/subscribe_forecast',
        'forecast_type': 'daily',
        'entity_id': weather,
      }, _onForecast);
    }
  }

  /// Asks again when Home Assistant refuses: one that has just started answers
  /// before its weather entity exists.
  Future<void> _follow(
    Map<String, dynamic> payload,
    void Function(Map) onEvent, [
    Duration retry = const Duration(seconds: 10),
  ]) async {
    final of = _generation;
    bool current() => _running && of == _generation;
    try {
      final unsub = await conn.subscribe(payload, (e) {
        if (current() && e is Map) onEvent(e);
      });
      if (current()) {
        _unsubs.add(unsub);
      } else if (of == conn.generation) {
        await unsub(); // stopped while HA was answering
      }
    } catch (e) {
      debugPrint('idle screen: ${payload['type']} failed: $e');
      if (!current() || conn.status.value != HaStatus.online) return;
      _retries.add(
        Timer(retry, () {
          if (current()) _follow(payload, onEvent, retry * 2 > _slowest ? _slowest : retry * 2);
        }),
      );
    }
  }

  void _onTime(Map event) {
    final time = parseHaTime(event['result']);
    if (time == null) return;
    final skew = time.at.difference(DateTime.now().toUtc());
    final offset = time.zone;
    // the usual minute: the two clocks still agree, nothing to redraw
    final old = _skew;
    if (old != null && offset == _zone && (skew - old).abs() < const Duration(seconds: 1)) return;
    _skew = skew;
    _zone = offset;
    notifyListeners();
  }

  void _onForecast(Map event) {
    final list = event['forecast'];
    _forecast = list is List ? list.whereType<Map>().toList() : const [];
    notifyListeners();
  }
}
