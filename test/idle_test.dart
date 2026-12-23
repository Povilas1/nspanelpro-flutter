import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nspanel_app/cards/env.dart';
import 'package:nspanel_app/config/idle.dart';
import 'package:nspanel_app/config/settings.dart';
import 'package:nspanel_app/ha/connection.dart';
import 'package:nspanel_app/ha/idle_feed.dart';
import 'package:nspanel_app/ha/states.dart';
import 'package:nspanel_app/l10n/strings.dart';
import 'package:nspanel_app/ui/idle_gate.dart';
import 'package:nspanel_app/ui/idle_screen.dart';
import 'package:nspanel_app/ui/sky.dart';

import 'connection_test.dart' show FakeHa, st;

Map<String, dynamic> day(String date, num hi, num lo) => {
  'datetime': '${date}T10:00:00+00:00',
  'condition': 'rainy',
  'temperature': hi,
  'templow': lo,
};

/// Home Assistant with a clock that has nothing to do with this computer's.
Future<(FakeHa, HaStates, HaConnection)> connect({String time = '2031-12-23T17:05:20+02:00'}) async {
  final fake =
      FakeHa({
          'weather.home': st('weather.home', 'rainy', {'temperature': 5.0}),
          'sensor.out': st('sensor.out', '-0.4', {}),
          'sensor.in': st('sensor.in', '23.5699', {}),
          'sensor.hum': st('sensor.hum', '44.48', {}),
          'sun.sun': st('sun.sun', 'below_horizon', {'elevation': -12.0}),
        })
        ..renderTemplate = ((_) => time)
        ..forecast = [
          day('2031-12-22', 9, 8),
          day('2031-12-23', 5.2, 4.1),
          day('2031-12-24', -0.3, -3.5),
        ];
  final states = HaStates();
  final conn = HaConnection(transportFactory: () async => fake, token: 'good', states: states);
  final ready = Completer<void>();
  conn.onReady = ready.complete;
  await conn.start();
  await ready.future;
  addTearDown(() => unawaited(conn.dispose()));
  return (fake, states, conn);
}

const config = IdleConfig(
  weather: 'weather.home',
  outdoor: 'sensor.out',
  indoor: 'sensor.in',
  humidity: 'sensor.hum',
  language: 'lt',
);

void main() {
  group('settings', () {
    Settings? set(Map<String, dynamic> j, [Settings? s]) => Settings.fromSetup({'url': 'http://ha', 'token': 't', ...j}, s);

    test('off until setup.json has it', () => expect(set({})!.idleScreen, isNull));
    test('kept by a setup.json without it, and turned off by false', () {
      final on = set({
        'idle_screen': {'after': 90, 'weather': 'weather.home'},
      })!;
      expect(on.idleScreen!.after, const Duration(seconds: 90));
      expect(set({'theme': 'light'}, on)!.idleScreen!.weather, 'weather.home');
      expect(set({'idle_screen': false}, on)!.idleScreen, isNull);
    });
    test('what is written reads back the same', () {
      expect(IdleConfig.fromJson(config.toJson())!.toJson(), config.toJson());
    });
  });

  group('the gate', () {
    var taps = 0;
    Future<void> pump(WidgetTester tester, {Duration? after = const Duration(seconds: 60)}) {
      taps = 0;
      return tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: IdleGate(
              after: after,
              idle: (_) => const Text('idle'),
              child: Builder(
                builder: (context) => Column(
                  children: [
                    SizedBox(
                      height: 200,
                      width: 400,
                      child: ElevatedButton(onPressed: () => taps++, child: const Text('light')),
                    ),
                    TextButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('page'))),
                      ),
                      child: const Text('open'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('comes after the time, and the first tap presses nothing', (tester) async {
      await pump(tester);
      await tester.pump(const Duration(seconds: 59));
      expect(find.text('idle'), findsNothing);
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('idle'), findsOneWidget);
      await tester.tapAt(tester.getCenter(find.text('light')));
      await tester.pump();
      expect(find.text('idle'), findsNothing);
      expect(taps, 0);
      await tester.tap(find.text('light'));
      expect(taps, 1);
      await tester.pump(const Duration(seconds: 61));
      expect(find.text('idle'), findsOneWidget);
    });

    testWidgets('a second finger of the waking touch presses nothing either', (tester) async {
      await pump(tester);
      await tester.pump(const Duration(seconds: 61));
      final light = tester.getCenter(find.text('light'));
      final first = await tester.startGesture(light, pointer: 7);
      await tester.pump();
      final second = await tester.startGesture(light, pointer: 8);
      await second.up();
      await first.up();
      await tester.pump();
      expect(taps, 0);
      await tester.tap(find.text('light'));
      expect(taps, 1);
    });

    testWidgets('a touch starts the count again, a finger held down stops it', (tester) async {
      await pump(tester);
      await tester.pump(const Duration(seconds: 50));
      await tester.tap(find.text('light'));
      await tester.pump(const Duration(seconds: 50));
      expect(find.text('idle'), findsNothing);
      final finger = await tester.startGesture(tester.getCenter(find.text('light')));
      await tester.pump(const Duration(seconds: 90));
      expect(find.text('idle'), findsNothing);
      await finger.up();
      await tester.pump(const Duration(seconds: 61));
      expect(find.text('idle'), findsOneWidget);
    });

    testWidgets('a page left open closes for it', (tester) async {
      await pump(tester);
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 61));
      await tester.pumpAndSettle();
      expect(find.text('page'), findsNothing);
      expect(find.text('idle'), findsOneWidget);
    });

    testWidgets('never without a time', (tester) async {
      await pump(tester, after: null);
      await tester.pump(const Duration(hours: 5));
      expect(find.text('idle'), findsNothing);
    });
  });

  group('the feed', () {
    test('tells the time as Home Assistant does, and drops the days gone by', () async {
      final (_, _, conn) = await connect();
      final feed = IdleFeed(conn, 'weather.home')..start();
      addTearDown(feed.dispose);
      await pumpEventQueue();
      expect((feed.now!.year, feed.now!.day, feed.now!.hour, feed.now!.minute), (2031, 23, 17, 5));
      expect([for (final d in feed.days) d.day.day], [23, 24]);
    });

    test('leaves nothing subscribed when stopped, also while it was asking', () async {
      final (fake, _, conn) = await connect();
      final feed = IdleFeed(conn, 'weather.home')..start();
      addTearDown(feed.dispose);
      await pumpEventQueue();
      expect(fake.renderTemplateIds, hasLength(1));
      feed.stop();
      await pumpEventQueue();
      expect(fake.renderTemplateIds, isEmpty);
      feed
        ..start()
        ..stop();
      await pumpEventQueue();
      expect(fake.renderTemplateIds, isEmpty);
      expect(feed.now, isNotNull, reason: 'the next time it is there at once');
    });
  });

  for (final size in const [Size(480, 480), Size(500, 889)]) {
    testWidgets('the screen fits $size and says it in Lithuanian', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final (_, states, conn) = await connect();
      final feed = IdleFeed(conn, 'weather.home');
      final env = PanelEnv(states: states, conn: conn, settings: Settings(url: 'http://ha', token: 't'));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: IdleScreen(config: config, env: env, feed: feed),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 10));
      await tester.pump(const Duration(milliseconds: 10));
      expect(find.text('17:05'), findsOneWidget);
      expect(find.text('Antradienis, gruodžio 23 d.'), findsOneWidget);
      expect(find.text('Lietus'), findsOneWidget);
      expect(find.text('0°'), findsOneWidget, reason: 'the sensor, not the weather, and no -0');
      expect(find.text('23,6°  44 %'), findsOneWidget);
      expect(find.text('Šiandien'), findsOneWidget);
      expect(find.text('0°  -4°'), findsOneWidget);
      expect(find.text('9°  8°'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      feed.dispose();
      await tester.pump(const Duration(milliseconds: 10));
    });
  }

  testWidgets('every sky paints', (tester) async {
    for (final light in SkyLight.values) {
      for (final condition in ['', 'sunny', 'partlycloudy', 'cloudy', 'fog', 'rainy', 'pouring', 'snowy']) {
        await tester.pumpWidget(Sky(light: light, condition: condition));
        expect(tester.takeException(), isNull);
      }
    }
  });

  test('dusk is around sunset, and the hour decides without a sun', () {
    expect([skyLight(20, 0), skyLight(0, 0), skyLight(-12, 12)], SkyLight.values);
    expect([skyLight(null, 12), skyLight(null, 23)], [SkyLight.day, SkyLight.night]);
  });

  test('Lithuanian falls back to English', () {
    expect((Strings.lt.condition('sunny'), Strings.lt.off), ('Saulėta', 'Off'));
  });
}
