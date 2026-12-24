import 'dart:math' as math;

import '../l10n/strings.dart';
import 'clock.dart';
import 'connection.dart';

/// One period of a sensor: when it began, and the mean, lowest and highest.
/// Times here are milliseconds since the epoch.
class HistoryPoint {
  const HistoryPoint(this.at, this.mean, this.low, this.high);
  final int at;
  final double mean, low, high;
}

/// A sensor over the hours up to [end], by Home Assistant's clock.
///
/// How it is asked for, and the look of the graph, come from
/// https://github.com/perfrankling/nspanelpro-flutter (MIT).
class SensorHistory {
  const SensorHistory({required this.hours, required this.time, required this.step, required this.points});
  final int hours;
  final HaTime time;

  /// The length of one period.
  final int step;
  final List<HistoryPoint> points;

  int get end => time.at.millisecondsSinceEpoch;
  int get start => end - hours * _hour;

  /// The fields of the local time in a UTC [DateTime].
  DateTime local(int at) => DateTime.fromMillisecondsSinceEpoch(at, isUtc: true).add(time.zone);

  static const _hour = 3600000;

  /// From Home Assistant's statistics, five minutes at a time, or an hour
  /// beyond a day: a day is 288 points whatever the sensor does. One without
  /// statistics (no `state_class`) comes from its recorded states, gathered
  /// into the same periods here.
  static Future<SensorHistory> fetch(HaConnection conn, String entity, int hours) async {
    final time = await fetchHaTime(conn);
    final hourly = hours > 24;
    final step = hourly ? _hour : _hour ~/ 12;
    final end = time.at.millisecondsSinceEpoch, start = end - hours * _hour;
    final from = DateTime.fromMillisecondsSinceEpoch(start, isUtc: true).toIso8601String();
    List rows(Object? answer) => answer is Map && answer[entity] is List ? answer[entity] as List : const [];

    var points = const <HistoryPoint>[];
    try {
      final answer = await conn.send({
        'type': 'recorder/statistics_during_period',
        'start_time': from,
        'statistic_ids': [entity],
        'period': hourly ? 'hour' : '5minute',
        'types': ['mean', 'min', 'max'],
      });
      points = [
        for (final r in rows(answer).whereType<Map>())
          if ((r['start'], r['mean']) case (final num at, final num mean))
            HistoryPoint(
              at.round(),
              mean.toDouble(),
              ((r['min'] as num?) ?? mean).toDouble(),
              ((r['max'] as num?) ?? mean).toDouble(),
            ),
      ];
    } catch (_) {
      // no such command, or no recorder: the states may still be there
    }
    if (points.isEmpty) {
      final answer = await conn.send({
        'type': 'history/history_during_period',
        'start_time': from,
        'entity_ids': [entity],
        'minimal_response': true,
        'no_attributes': true,
        'significant_changes_only': false,
      });
      points = gather(rows(answer), start, end, step);
    }
    return SensorHistory(hours: hours, time: time, step: step, points: points);
  }

  /// Recorded states into periods. A quiet sensor holds its value; one that is
  /// away has none.
  static List<HistoryPoint> gather(List rows, int start, int end, int step) {
    final seen = <(int, double?)>[
      for (final r in rows.whereType<Map>())
        if ((r['lu'] ?? r['lc']) case final num at) ((at * 1000).round(), double.tryParse('${r['s']}')),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    final out = <HistoryPoint>[];
    var i = 0;
    double? last;
    for (var at = start ~/ step * step; at < end; at += step) {
      final values = <double>[];
      for (; i < seen.length && seen[i].$1 < at + step; i++) {
        last = seen[i].$2;
        if (last != null) values.add(last);
      }
      if (values.isEmpty && last != null) values.add(last);
      if (values.isEmpty) continue;
      out.add(
        HistoryPoint(
          at,
          values.reduce((a, b) => a + b) / values.length,
          values.reduce(math.min),
          values.reduce(math.max),
        ),
      );
    }
    return out;
  }
}

/// A line of the grid: how far along its axis, 0 to 1, and what it says.
typedef GraphTick = ({double f, String label});

/// Everything there is to draw, 0 to 1 from the left and from the bottom.
class GraphLayout {
  const GraphLayout._(this.lines, this.values, this.times, this.high, this.low);

  /// The mean, and its lowest and highest. A new line starts after a time
  /// without the sensor.
  final List<List<({double x, double y, double low, double high})>> lines;
  final List<GraphTick> values, times;

  /// The highest and lowest there was, and when.
  final ({double value, DateTime at}) high, low;

  /// [now] is the state at this moment, which ends the line. Null when there
  /// is nothing to draw.
  static GraphLayout? of(SensorHistory h, num? now, Strings t) {
    final start = h.start, end = h.end;
    final points = [
      for (final p in h.points)
        if (p.at >= start && p.at <= end) p,
    ];
    if (points.isEmpty) return null;
    if (now != null && now.isFinite) {
      final v = now.toDouble();
      points.add(HistoryPoint(end, v, v, v));
    }
    var high = points.first, low = points.first;
    for (final p in points) {
      if (p.high > high.high) high = p;
      if (p.low < low.low) low = p;
    }

    // a sensor that hardly moves is not blown up to look as if it did
    var bottom = low.low, top = high.high;
    final least = math.max(top.abs() * .02, 1e-3);
    if (top - bottom < least) {
      final more = (least - (top - bottom)) / 2;
      bottom -= more;
      top += more;
    }
    final step = niceStep(top - bottom, 4);
    bottom = (bottom / step + 1e-6).floor() * step;
    top = (top / step - 1e-6).ceil() * step;
    double x(int at) => (at - start) / (end - start);
    double y(double v) => (v - bottom) / (top - bottom);

    final lines = <List<({double x, double y, double low, double high})>>[];
    int? before;
    for (final p in points) {
      if (before == null || p.at - before > 3 * h.step) lines.add([]);
      before = p.at;
      lines.last.add((
        x: x(math.min(p.at + h.step ~/ 2, end)),
        y: y(p.mean),
        low: y(p.low),
        high: y(p.high),
      ));
    }
    final decimals = step >= 1 ? 0 : -((math.log(step) / math.ln10) + 1e-9).floor();
    return GraphLayout._(
      lines,
      [
        for (var i = 0; i <= ((top - bottom) / step).round(); i++)
          (
            f: i * step / (top - bottom),
            label: t.number(((bottom + i * step) + 0.0).toStringAsFixed(decimals).replaceFirst(RegExp(r'^-(?=0\.?0*$)'), '')),
          ),
      ],
      _times(h, t),
      (value: high.high, at: h.local(high.at)),
      (value: low.low, at: h.local(low.at)),
    );
  }

  /// Round local times: every hour of six, every fourth of a day, noon and
  /// midnight of three days, the midnights of a week.
  static List<GraphTick> _times(SensorHistory h, Strings t) {
    final every = h.hours <= 6 ? 1 : h.hours <= 24 ? 4 : h.hours <= 72 ? 12 : 24;
    final from = h.local(h.start), to = h.local(h.end);
    var at = DateTime.utc(from.year, from.month, from.day);
    final out = <GraphTick>[];
    for (; at.isBefore(to); at = at.add(Duration(hours: every))) {
      if (!at.isAfter(from)) continue;
      out.add((
        f: at.difference(from).inSeconds / to.difference(from).inSeconds,
        label: every >= 12 && at.hour == 0 ? t.dayShort(at) : hourMinute(at),
      ));
    }
    return out;
  }
}

String hourMinute(DateTime at) =>
    '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';

/// 1, 2 or 5 times a power of ten: whichever cuts [range] into the number of
/// parts nearest to [parts].
double niceStep(double range, int parts) {
  final power = math.pow(10, (math.log(range / parts) / math.ln10).floor()).toDouble();
  return [1, 2, 5, 10]
      .map((k) => k * power)
      .reduce((a, b) => (range / a - parts).abs() <= (range / b - parts).abs() ? a : b);
}
