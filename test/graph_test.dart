import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nspanel_app/ha/clock.dart';
import 'package:nspanel_app/ha/history.dart';
import 'package:nspanel_app/l10n/strings.dart';
import 'package:nspanel_app/ui/graph.dart';
import 'package:nspanel_app/ui/sheet.dart';

import 'connection_test.dart' show st;
import 'mushroom_test.dart' show mount;

const _minute = 60000, _hour = 60 * _minute;

/// 14:32 on a Tuesday, two hours ahead of UTC: nothing like this computer's.
const _said = '2031-12-23T14:32:00+02:00';
final HaTime _time = parseHaTime(_said)!;
final int _now = _time.at.millisecondsSinceEpoch;

SensorHistory _history(int hours, List<HistoryPoint> points) =>
    SensorHistory(hours: hours, time: _time, step: hours > 24 ? _hour : 5 * _minute, points: points);

HistoryPoint _at(int ago, double v, [double? low, double? high]) =>
    HistoryPoint(_now - ago, v, low ?? v, high ?? v);

GraphPainter _painter(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((p) => p.painter)
    .whereType<GraphPainter>()
    .single;

void main() {
  group('the time Home Assistant says', () {
    test('is read with its zone', () {
      expect(_time.at, DateTime.utc(2031, 12, 23, 12, 32));
      expect(_time.zone, const Duration(hours: 2));
      expect(parseHaTime('2031-12-23T14:32:00.123456-03:30')!.zone, const Duration(hours: -3, minutes: -30));
      expect(parseHaTime('unknown'), isNull);
      expect(parseHaTime(null), isNull);
    });
  });

  group('the layout', () {
    test('round values around the line, round local times under it', () {
      final l = GraphLayout.of(
        _history(24, [for (var h = 23; h > 0; h--) _at(h * _hour, h == 5 ? 24.6 : 22.3)]),
        23.2,
        Strings.en,
      )!;
      expect([for (final v in l.values) v.label], ['22.0', '22.5', '23.0', '23.5', '24.0', '24.5', '25.0']);
      expect((l.values.first.f, l.values.last.f), (0, 1));
      expect([for (final v in l.times) v.label], ['16:00', '20:00', '00:00', '04:00', '08:00', '12:00']);
      expect(l.times.first.f, moreOrLessEquals(88 / 1440, epsilon: 1e-3));
      expect((l.high.value, hourMinute(l.high.at)), (24.6, '09:32'));
      expect(l.low.value, 22.3);
      // it ends in the state of the moment
      expect(l.lines.last.last.x, 1);
      expect(l.lines.last.last.y, moreOrLessEquals((23.2 - 22) / 3));
    });

    test('the times of the other ranges', () {
      List<String> times(int hours) =>
          [for (final t in GraphLayout.of(_history(hours, [_at(_hour, 1)]), 2, Strings.en)!.times) t.label];
      expect(times(6), ['09:00', '10:00', '11:00', '12:00', '13:00', '14:00']);
      expect(times(72), ['Sun', '12:00', 'Mon', '12:00', 'Tue', '12:00']);
      expect(times(168), ['Wed', 'Thu', 'Fri', 'Sat', 'Sun', 'Mon', 'Tue']);
    });

    test('a time without the sensor leaves a gap', () {
      final l = GraphLayout.of(
        _history(6, [for (final m in [300, 295, 290, 60, 55, 50]) _at(m * _minute, 20)]),
        null,
        Strings.en,
      )!;
      expect([for (final line in l.lines) line.length], [3, 3]);
      expect(l.lines.last.last.x, lessThan(1), reason: 'it is away now too');
    });

    test('a sensor that does not move is a flat line, also at nought', () {
      for (final v in [21.0, 0.0, -4.0, 100000.0]) {
        final l = GraphLayout.of(_history(24, [_at(10 * _minute, v), _at(5 * _minute, v)]), v, Strings.en)!;
        expect(l.values.length, inInclusiveRange(2, 8));
        for (final p in l.lines.single) {
          expect(p.y, inInclusiveRange(0, 1));
        }
      }
    });

    test('nothing recorded is nothing to draw', () {
      expect(GraphLayout.of(_history(24, const []), 21, Strings.en), isNull);
      expect(GraphLayout.of(_history(6, [_at(9 * _hour, 1)]), 21, Strings.en), isNull);
    });
  });

  test('recorded states become periods: quiet ones hold, away ones are gone', () {
    const step = 5 * _minute;
    final points = SensorHistory.gather(
      [
        {'lu': 10.0, 's': '1'},
        {'lu': 20.0, 's': '3'},
        {'lu': 610.0, 's': 'unavailable'},
        {'lu': 1300.0, 's': '7'},
      ],
      0,
      30 * _minute,
      step,
    );
    expect([for (final p in points) (p.at ~/ step, p.mean, p.low, p.high)], [
      (0, 2, 1, 3),
      (1, 3, 3, 3),
      (4, 7, 7, 7),
      (5, 7, 7, 7),
    ]);
  });

  final sensors = {
    'sensor.h': st('sensor.h', '45.79', {'device_class': 'humidity', 'unit_of_measurement': '%'}),
    'sensor.word': st('sensor.word', 'fine', {}),
  };
  const badges = [
    {'type': 'entity', 'entity': 'sensor.h', 'name': 'Bathroom humidity', 'show_name': false},
    {'type': 'entity', 'entity': 'sensor.word'},
  ];
  List<Map<String, dynamic>> rows() => [
    for (var i = 280; i > 0; i--)
      {'start': _now - i * 5 * _minute, 'mean': i == 100 ? 79.0 : 45.0, 'min': 45.0, 'max': i == 100 ? 80.1 : 45.0},
  ];

  for (final size in const [Size(480, 480), Size(500, 889)]) {
    testWidgets('a tap on a badge opens its graph, on $size', (tester) async {
      final fake = await mount(tester, screen: size, badges: badges, change: sensors);
      fake
        ..renderTemplate = ((_) => _said)
        ..statistics = rows();
      Iterable<Map<String, dynamic>> asked() =>
          fake.sent.where((m) => m['type'] == 'recorder/statistics_during_period');
      await tester.tap(find.text('Fine'));
      await tester.pumpAndSettle();
      expect(find.byType(GraphPage), findsNothing);
      expect(asked(), isEmpty, reason: 'nothing is asked for until somebody looks');

      await tester.tap(find.text('45.8%'));
      await tester.pumpAndSettle();
      expect(find.byType(GraphPage), findsOneWidget);
      expect(find.text('Bathroom humidity'), findsOneWidget);
      expect(find.text('45.8%'), findsOneWidget);
      expect(find.text('80.1%'), findsOneWidget);
      expect(find.text('06:12'), findsOneWidget);
      expect(asked().single['start_time'], '2031-12-22T12:32:00.000Z');
      expect(asked().single['period'], '5minute');
      expect(fake.renderTemplateIds, isEmpty, reason: 'the time is asked once');
      expect(_painter(tester).layout.lines.single, hasLength(281));
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('7 d'));
      await tester.pumpAndSettle();
      expect((asked().last['start_time'], asked().last['period']), ('2031-12-16T12:32:00.000Z', 'hour'));
      expect(find.text('Tue 06:12'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(find.byType(GraphPage), findsNothing);
      expect(fake.calls, isEmpty);
    });
  }

  testWidgets('without statistics it is the recorded states; without those it says so', (tester) async {
    final fake = await mount(tester, badges: badges, change: sensors);
    fake.renderTemplate = (_) => _said;
    await tester.tap(find.text('45.8%'));
    await tester.pumpAndSettle();
    expect(find.text('No history'), findsOneWidget);
    fake
      ..statistics = []
      ..history = [
        {'lu': (_now - 3 * _hour) / 1000, 's': '40'},
        {'lu': (_now - _hour) / 1000, 's': '50'},
      ];
    // the same range again, after a failure
    await tester.tap(find.text('24 h'));
    await tester.pumpAndSettle();
    expect(find.text('No history'), findsNothing);
    expect(find.text('40.0%'), findsOneWidget);
    // left alone it closes, as every page does
    await tester.pump(Sheets.autoClose! + const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.byType(GraphPage), findsNothing);
  });

  testWidgets('a badge with an action of its own opens nothing; the largest text fits', (tester) async {
    final fake = await mount(
      tester,
      text: 1.4,
      badges: [
        {...badges.first, 'tap_action': {'action': 'none'}},
        {...badges.first, 'show_name': true},
      ],
      change: sensors,
    );
    fake
      ..renderTemplate = ((_) => _said)
      ..statistics = rows();
    await tester.tap(find.text('45.8%'));
    await tester.pumpAndSettle();
    expect(find.byType(GraphPage), findsNothing);
    await tester.tap(find.textContaining('Bathroom humidity'));
    await tester.pumpAndSettle();
    expect(find.byType(GraphPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
