import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nspanel_app/cards/env.dart';
import 'package:nspanel_app/config/idle.dart';
import 'package:nspanel_app/config/settings.dart';
import 'package:nspanel_app/ha/connection.dart';
import 'package:nspanel_app/ha/idle_feed.dart';
import 'package:nspanel_app/ha/states.dart';
import 'package:nspanel_app/l10n/strings.dart';
import 'package:nspanel_app/ui/backdrop.dart';
import 'package:nspanel_app/ui/christmas.dart';
import 'package:nspanel_app/ui/idle_gate.dart';
import 'package:nspanel_app/ui/idle_light.dart';
import 'package:nspanel_app/ui/idle_screen.dart';
import 'package:nspanel_app/ui/sky.dart';
import 'package:nspanel_app/ui/theme.dart';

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
          'light.a': st('light.a', 'on', {
            'supported_color_modes': ['brightness'],
          }),
          'light.b': st('light.b', 'off', {
            'supported_color_modes': ['brightness'],
          }),
          'sun.sun': st('sun.sun', 'below_horizon', {'elevation': -12.0}),
        })
        ..renderTemplate = ((_) => time)
        ..forecast = [day('2031-12-22', 9, 8), day('2031-12-23', 5.2, 4.1), day('2031-12-24', -0.3, -3.5)];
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
    Settings? set(Map<String, dynamic> j, [Settings? s]) =>
        Settings.fromSetup({'url': 'http://ha', 'token': 't', ...j}, s);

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
    var taps = 0, own = 0;
    Future<void> pump(WidgetTester tester, {Duration? after = const Duration(seconds: 60)}) {
      taps = own = 0;
      return tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: IdleGate(
              after: after,
              idle: (_, wake) => Stack(
                fit: StackFit.expand,
                children: [
                  Listener(behavior: HitTestBehavior.opaque, onPointerDown: wake, child: const Text('idle')),
                  Positioned(
                    bottom: 0,
                    child: ElevatedButton(onPressed: () => own++, child: const Text('lamp')),
                  ),
                ],
              ),
              child: Builder(
                builder: (context) => Column(
                  children: [
                    SizedBox(
                      height: 200,
                      width: 400,
                      child: ElevatedButton(onPressed: () => taps++, child: const Text('light')),
                    ),
                    TextButton(
                      onPressed: () =>
                          Navigator.of(context)
                              .push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('page')))),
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

    testWidgets('a button of the idle screen works and keeps it', (tester) async {
      await pump(tester);
      await tester.pump(const Duration(seconds: 61));
      await tester.tap(find.text('lamp'));
      await tester.pump();
      expect((own, taps), (1, 0));
      expect(find.text('idle'), findsOneWidget);
      await tester.pump(const Duration(seconds: 61));
      await tester.tapAt(tester.getCenter(find.text('light')));
      await tester.pump();
      expect(find.text('idle'), findsNothing);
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

    testWidgets('asks for the forecast again when Home Assistant had none yet', (tester) async {
      final (fake, _, conn) = await connect();
      final later = fake.forecast;
      fake.forecast = null;
      int asked() => fake.sent.where((m) => m['type'] == 'weather/subscribe_forecast').length;
      final feed = IdleFeed(conn, 'weather.home')..start();
      await tester.pump();
      expect((asked(), feed.days.length), (1, 0));
      await tester.pump(const Duration(seconds: 11));
      expect(asked(), 2);
      fake.forecast = later;
      await tester.pump(const Duration(seconds: 21));
      await tester.pump();
      expect((asked(), feed.days.length), (3, 2));
      await tester.pump(const Duration(hours: 1));
      expect(asked(), 3, reason: 'it has it');
      feed.stop();

      fake.forecast = null;
      feed.start();
      await tester.pump();
      expect(asked(), 4);
      feed.stop();
      await tester.pump(const Duration(hours: 1));
      expect(asked(), 4, reason: 'nobody is looking');
      feed.dispose();
      await tester.pump();
    });
  });

  for (final size in const [Size(480, 480), Size(500, 889)]) {
    testWidgets('the screen fits $size and says it in Lithuanian', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final (_, states, conn) = await connect();
      final feed = IdleFeed(conn, 'weather.home');
      final env = PanelEnv(
        states: states,
        conn: conn,
        settings: Settings(url: 'http://ha', token: 't'),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: IdleScreen(config: config, env: env, feed: feed, onWake: (_) {}),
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

  group('with lights', () {
    IdleConfig lit([Map<String, dynamic> more = const {}]) => IdleConfig.fromJson({
      ...config.toJson(),
      'lights': [
        {'entity': 'light.a', 'name': 'First'},
        {'entity': 'light.b', 'name': 'Second'},
        {'entity': 'switch.gate'},
      ],
      ...more,
    })!;

    test('only lights, four at most, and all of it reads back', () {
      final c = lit({'pictures': 'christmas', 'pictures_until': '2032-01-06', 'picture_minutes': 30});
      expect([for (final l in c.lights) l['entity']], ['light.a', 'light.b']);
      expect(IdleConfig.fromJson(c.toJson())!.toJson(), c.toJson());
      expect(
        IdleConfig.fromJson({
          'lights': [for (var i = 0; i < 6; i++) 'light.$i'],
        })!.lights,
        hasLength(4),
      );
    });

    test('the pictures take turns and end after their last day', () {
      final c = lit({'pictures': 'christmas', 'pictures_until': '2032-01-06'});
      final at = DateTime.utc(2032, 1, 6, 22, 59);
      expect(c.christmasAt(DateTime.utc(2032, 1, 6, 23, 59)), isTrue);
      expect(c.christmasAt(DateTime.utc(2032, 1, 7)), isFalse);
      expect(lit().christmasAt(at), isFalse);
      expect(lit({'pictures': 'christmas'}).christmasAt(at), isTrue);
    });

    test('each panel has an order of its own, without repeats', () {
      final c = lit({'pictures': 'christmas'});
      final start = DateTime.utc(2032);
      List<int> hours(int seed) => [
        for (var h = 0; h < 600; h++) c.pictureAt(start.add(Duration(hours: h)), seed: seed, count: 6),
      ];
      for (var seed = 0; seed < 40; seed++) {
        final seen = hours(seed);
        for (var h = 1; h < seen.length; h++) {
          expect(seen[h], isNot(seen[h - 1]));
        }
        expect(seen.toSet(), hasLength(6));
        expect(hours(seed), seen);
        final minutes = [
          for (var m = 0; m < 600; m++) c.pictureAt(start.add(Duration(minutes: m)), seed: seed, count: 6),
        ];
        expect([
          for (var m = 1; m < 600; m++)
            if (minutes[m] != minutes[m - 1]) m,
        ], hasLength(10 - (seed % 60 == 0 ? 1 : 0)));
      }
      expect({for (var seed = 0; seed < 40; seed++) hours(seed).take(6).join()}.length, greaterThan(30));
    });

    for (final (size, pictures) in const [
      (Size(480, 480), ''),
      (Size(480, 480), 'christmas'),
      (Size(500, 889), ''),
      (Size(500, 889), 'christmas'),
    ]) {
      testWidgets('$size "$pictures": a tap switches that light only, the rest wakes', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final (fake, states, conn) = await connect();
        final feed = IdleFeed(conn, 'weather.home');
        final env = PanelEnv(
          states: states,
          conn: conn,
          settings: Settings(url: 'http://ha', token: 't'),
        );
        var wakes = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: IdleScreen(config: lit({'pictures': pictures}), env: env, feed: feed, onWake: (_) => wakes++),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 10));
        await tester.pump(const Duration(milliseconds: 10));
        List<Map<String, dynamic>> calls() => [
          for (final m in fake.sent)
            if (m['type'] == 'call_service') m,
        ];
        await tester.tap(find.text('Second'));
        await tester.pump();
        expect(calls(), isEmpty, reason: 'just put up: nobody has seen the button yet');

        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1050)));
        final first = tester.getRect(find.byType(IdleLight).first),
            second = tester.getRect(find.byType(IdleLight).last);
        await tester.tapAt(Offset((first.right + second.left) / 2, first.center.dy));
        await tester.tapAt(Offset(first.center.dx, first.top - 5));
        await tester.pump();
        expect((calls().length, wakes), (0, 0), reason: 'a near miss');

        await tester.tap(find.text('Second'));
        await tester.pump(const Duration(milliseconds: 10));
        expect(calls(), hasLength(1));
        expect(calls().single['service'], 'turn_on');
        expect(calls().single.toString(), allOf(contains('light.b'), isNot(contains('light.a'))));
        expect(wakes, 0);

        await tester.tapAt(size.center(Offset.zero));
        expect((calls().length, wakes), (1, 1));

        // on the rim of the glass it is the button beside it
        await tester.tapAt(Offset(first.center.dx, size.height - 1));
        await tester.pump(const Duration(milliseconds: 10));
        expect((calls().length, wakes), (2, 1));
        expect(calls().last.toString(), contains('light.a'));
        await tester.pumpWidget(const SizedBox());
        feed.dispose();
        await tester.pump(const Duration(seconds: 2));
      });
    }
  });

  testWidgets('every Christmas picture paints, for any number of lamps', (tester) async {
    for (var picture = 0; picture < Christmas.count; picture++) {
      for (final light in SkyLight.values) {
        for (var n = 0; n <= IdleConfig.maxLights; n++) {
          await tester.pumpWidget(
            Directionality(
              textDirection: TextDirection.ltr,
              child: Christmas(
                picture: picture,
                light: light,
                lamps: [for (var i = 0; i < n; i++) i.isEven ? Colors.amber : null],
              ),
            ),
          );
          expect(tester.takeException(), isNull);
        }
      }
    }
    await tester.pumpWidget(const SizedBox());
  });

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

  group('behind the cards', () {
    final c = IdleConfig.fromJson({
      'weather': 'weather.home',
      'pictures': 'christmas',
      'behind_cards': true,
      'lights': [
        {'entity': 'light.a'},
        {'entity': 'light.b'},
      ],
    })!;

    test('it is a setting, off by default', () {
      expect(config.behindCards, isFalse);
      expect(IdleConfig.fromJson(c.toJson())!.behindCards, isTrue);
    });

    testWidgets('one small image, a new one only for something new to see', (tester) async {
      final (fake, states, conn) = (await tester.runAsync(connect))!;
      final env = PanelEnv(
        states: states,
        conn: conn,
        settings: Settings(url: 'http://ha', token: 't'),
      );
      final feed = IdleFeed(conn, 'weather.home');
      await tester.pumpWidget(
        Center(
          child: SizedBox.square(
            dimension: 480,
            child: Backdrop(config: c, env: env, feed: feed),
          ),
        ),
      );
      Future<ui.Image?> shown() async {
        await tester.pump(const Duration(seconds: 1));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1000)));
        await tester.pump();
        return tester
            .widget<RawImage>(find.descendant(of: find.byType(Backdrop), matching: find.byType(RawImage)))
            .image;
      }

      await shown();
      final first = await shown();
      expect((first!.width, first.height), (120, 120));

      // the idle screen comes and goes; the time is still followed after it
      feed
        ..start()
        ..stop();
      expect(fake.renderTemplateIds, isNotEmpty);

      fake.states['sun.sun'] = st('sun.sun', 'below_horizon', {'elevation': -14.0});
      fake.push('sun.sun');
      expect(await shown(), same(first));
      fake.states['light.b'] = st('light.b', 'on', {
        'supported_color_modes': ['brightness'],
      });
      fake.push('light.b');
      expect(await shown(), isNot(same(first)));

      await tester.pumpWidget(const SizedBox());
      feed.dispose();
    });

    testWidgets('names and states stay readable on a card, whatever lies behind it', (tester) async {
      addTearDown(() => Ns.light = Ns.glass = false);
      const amber = Color(0xFFFFB74A);
      Ns.glass = true;
      await tester.runAsync(() async {
        for (final theme in [false, true]) {
          Ns.light = theme;
          final card = Ns.card, text = Ns.text.computeLuminance(), muted = Ns.muted.computeLuminance();
          for (final light in SkyLight.values) {
            for (final scene in [
              for (var i = 0; i < Christmas.count; i++)
                Scene(light: light, picture: i, lamps: const [amber, amber, amber]),
              for (final w in ['sunny', 'partlycloudy', 'cloudy', 'fog', 'snowy', 'pouring'])
                Scene(light: light, condition: w),
            ]) {
              final recorder = ui.PictureRecorder();
              paintBackdrop(Canvas(recorder), const Size(120, 120), scene);
              final image = await recorder.endRecording().toImage(120, 120);
              final d = (await image.toByteData())!;
              var worst = 21.0;
              for (var p = 0; p < d.lengthInBytes; p += 4) {
                final behind = Color.fromARGB(255, d.getUint8(p), d.getUint8(p + 1), d.getUint8(p + 2));
                final l = Color.alphaBlend(card, behind).computeLuminance();
                for (final ink in [text, muted]) {
                  worst = min(worst, (max(l, ink) + .05) / (min(l, ink) + .05));
                }
              }
              expect(
                worst,
                greaterThan(4.5),
                reason: '${Ns.light ? 'light' : 'dark'} $light ${scene.picture} ${scene.condition}',
              );
            }
          }
        }
      });
    });
  });
}
