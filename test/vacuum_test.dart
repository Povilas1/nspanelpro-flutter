import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nspanel_app/cards/env.dart';
import 'package:nspanel_app/cards/registry.dart';
import 'package:nspanel_app/cards/vacuum_map.dart';
import 'package:nspanel_app/config/settings.dart';
import 'package:nspanel_app/ha/connection.dart';
import 'package:nspanel_app/ha/states.dart';
import 'package:nspanel_app/ui/mushroom.dart';
import 'package:nspanel_app/ui/theme.dart';
import 'package:nspanel_app/util/text_scale.dart';

import 'connection_test.dart' show FakeHa, st;

const vacuum = {
  'type': 'custom:mushroom-vacuum-card',
  'entity': 'vacuum.robot',
  'name': 'Robot',
  'layout': 'vertical',
  'language': 'lt',
  'battery': 'sensor.battery',
  'status': 'sensor.status',
  'problems': ['sensor.error', 'sensor.dock'],
  'mode': 'select.mode',
  'map': 'image.map',
  'upkeep': [
    {'part': 'sensors', 'entity': 'sensor.sensors', 'reset': 'button.sensors'},
    {'part': 'filter', 'entity': 'sensor.filter', 'reset': 'button.filter'},
  ],
};

Map<String, dynamic> room(String name, num x0, num y0, num x1, num y1) =>
    {'name': name, 'x0': x0, 'y0': y0, 'x1': x1, 'y1': y1};

/// Y grows upwards in the vacuum's millimetres, downwards on the picture.
final mapAttributes = {
  'entity_picture': '/api/image_proxy/image.map?token=k',
  'calibration_points': [
    {'vacuum': {'x': 0, 'y': 0}, 'map': {'x': 100, 'y': 900}},
    {'vacuum': {'x': 1000, 'y': 0}, 'map': {'x': 200, 'y': 900}},
    {'vacuum': {'x': 0, 'y': 1000}, 'map': {'x': 100, 'y': 800}},
  ],
  'rooms': {
    '16': room('Kitchen', 0, 0, 3000, 2000),
    '17': room('Hall', 3000, 0, 5000, 5000),
    '18': room('Guest bathroom', 0, 2000, 3000, 5000),
  },
};

Map<String, Map<String, dynamic>> house() => {
  'vacuum.robot': st('vacuum.robot', 'docked', {
    'fan_speed': 'max',
    'fan_speed_list': ['quiet', 'balanced', 'turbo', 'max', 'max_plus', 'off', 'custom'],
  }),
  'sensor.battery': st('sensor.battery', '72', {}),
  'sensor.status': st('sensor.status', 'charging', {}),
  'sensor.error': st('sensor.error', 'none', {}),
  'sensor.dock': st('sensor.dock', 'ok', {}),
  'select.mode': st('select.mode', 'vac_and_mop', {
    'options': ['vacuum', 'vac_and_mop', 'mop', 'custom'],
  }),
  'sensor.sensors': st('sensor.sensors', '-6.5', {}),
  'sensor.filter': st('sensor.filter', '130.04', {}),
  'image.map': st('image.map', '2031-12-24T10:00:00+00:00', mapAttributes),
};

final asked = <Uri>[];

Future<FakeHa> mount(
  WidgetTester tester, {
  Map<String, Map<String, dynamic>> change = const {},
  double text = 1,
  Map<String, dynamic> card = vacuum,
}) async {
  tester.view.physicalSize = const Size(480, 480);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  asked.clear();
  VacuumMap.fetch = (u) async {
    asked.add(u);
    return base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');
  };
  final fake = FakeHa({...house(), ...change});
  final states = HaStates();
  final conn = HaConnection(transportFactory: () async => fake, token: 'good', states: states);
  final ready = Completer<void>();
  conn.onReady = ready.complete;
  await conn.start();
  await ready.future;
  addTearDown(() => unawaited(conn.dispose()));
  final env = PanelEnv(states: states, conn: conn, settings: Settings(url: 'http://fake', token: 'test'));
  await tester.pumpWidget(
    MaterialApp(
      theme: Ns.theme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: PanelTextScaler(text)),
        child: child!,
      ),
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(12),
          child: buildCard({'type': 'grid', 'columns': 2, 'cards': [card]}, env),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return fake;
}

Future<void> open(WidgetTester tester) async {
  await tester.tap(find.text('Robot'));
  await tester.pumpAndSettle();
}

/// Commands to the house so far.
List<String> calls(FakeHa f) => f.calls;

Future<void> press(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await tester.pump();
}

/// Lets the page's own timers run out.
Future<void> finish(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 40));
}

void main() {
  testWidgets('the card says what it does, and does nothing itself', (tester) async {
    final fake = await mount(tester);
    expect(tester.widget<MushroomCard>(find.byType(MushroomCard)).state, 'Įkrauna · 72%');
    await tester.longPress(find.text('Robot'));
    await tester.pumpAndSettle();
    expect(find.text('Siurblys'), findsOneWidget);
    expect(calls(fake), isEmpty);
    await finish(tester);
  });

  testWidgets('the map is followed and fetched only while the page is open', (tester) async {
    final fake = await mount(tester);
    bool followed() => fake.sent.any((m) => (m['entity_ids'] as List?)?.contains('image.map') ?? false);
    expect(followed(), isFalse);
    expect(asked, isEmpty);
    await open(tester);
    expect(followed(), isTrue);
    expect(asked.first.toString(), 'http://fake/api/image_proxy/image.map?token=k&state=2031-12-24T10%3A00%3A00%2B00%3A00');
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.text('Siurblys'), findsNothing);
    expect(fake.sent.where((m) => m['type'] == 'unsubscribe_events'), isNotEmpty);
    await finish(tester);
  });

  testWidgets('rooms come from the map; the chosen ones are cleaned, once', (tester) async {
    final fake = await mount(tester);
    await open(tester);
    expect(find.text('Valyti viską'), findsOneWidget);
    await press(tester, 'Hall');
    await press(tester, 'Kitchen');
    await press(tester, 'Guest bathroom');
    await press(tester, 'Kitchen');
    await press(tester, 'Valyti pažymėtus: 2');
    expect(calls(fake), [
      'vacuum.send_command {"entity_id":"vacuum.robot","command":"app_segment_clean","params":[{"segments":[17,18],"repeat":1}]}',
    ]);
    // it has not answered yet: a second tap must not start the whole house
    await press(tester, 'Valyti viską');
    expect(calls(fake), hasLength(1));
    await finish(tester);
  });

  testWidgets('rooms of the card itself: their order and names', (tester) async {
    final fake = await mount(
      tester,
      card: {
        ...vacuum,
        'rooms': [
          {'id': 17, 'name': 'Corridor'},
          {'id': 16, 'name': 'Cooking'},
        ],
      },
    );
    await open(tester);
    expect(find.text('Hall'), findsNothing);
    await press(tester, 'Corridor');
    await press(tester, 'Valyti pažymėtus: 1');
    expect(calls(fake).single, contains('"segments":[17]'));
    await finish(tester);
  });

  testWidgets('nothing chosen is everything; at home there is no way home', (tester) async {
    final fake = await mount(tester);
    await open(tester);
    await press(tester, 'Namo');
    expect(calls(fake), isEmpty);
    await press(tester, 'Valyti viską');
    expect(calls(fake), ['vacuum.start {"entity_id":"vacuum.robot"}']);
    await finish(tester);
  });

  testWidgets('while it cleans: pause and home, the rooms rest', (tester) async {
    final fake = await mount(tester, change: {'vacuum.robot': st('vacuum.robot', 'cleaning', {})});
    await open(tester);
    expect(find.text('Valo · 72%'), findsOneWidget);
    await press(tester, 'Hall');
    await press(tester, 'Pristabdyti');
    expect(calls(fake), ['vacuum.pause {"entity_id":"vacuum.robot"}']);
    fake.states['vacuum.robot']!['state'] = 'paused';
    fake.push('vacuum.robot');
    await tester.pumpAndSettle();
    await press(tester, 'Namo');
    expect(calls(fake).last, 'vacuum.return_to_base {"entity_id":"vacuum.robot"}');
    await finish(tester);
  });

  testWidgets('how to clean: shown as set, sent when picked', (tester) async {
    final fake = await mount(tester);
    await open(tester);
    await press(tester, 'Siurbti');
    await press(tester, 'Tyliai');
    expect(calls(fake), [
      'select.select_option {"entity_id":"select.mode","option":"vacuum"}',
      'vacuum.set_fan_speed {"entity_id":"vacuum.robot","fan_speed":"quiet"}',
    ]);
    await finish(tester);
  });

  testWidgets('upkeep: what is due has a button, the rest their hours', (tester) async {
    final fake = await mount(tester);
    await open(tester);
    await tester.tap(find.byWidgetPredicate((w) => w is MushroomPress && w.label == 'Priežiūra'));
    await tester.pumpAndSettle();
    expect(find.text('Reikia padaryti: 1'), findsOneWidget);
    expect(find.text('Nuvalyk jutiklius'), findsOneWidget);
    expect(find.text('liko 130 val.'), findsOneWidget);
    expect(find.textContaining('liko'), findsOneWidget);
    await press(tester, 'Atlikta');
    await press(tester, 'Atlikta');
    expect(calls(fake), ['button.press {"entity_id":"button.sensors"}']);
    await finish(tester);
  });

  testWidgets('what is wrong stands on the card and on the page', (tester) async {
    await mount(tester, change: {'sensor.dock': st('sensor.dock', 'water_empty', {})});
    expect(find.text('Baigėsi švarus vanduo'), findsOneWidget);
    await open(tester);
    expect(find.text('Baigėsi švarus vanduo'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('ten rooms and the largest text fit', (tester) async {
    await mount(
      tester,
      text: 1.4,
      card: {
        ...vacuum,
        'rooms': [for (var i = 0; i < 10; i++) {'id': i, 'name': 'Guest bathroom $i'}],
      },
    );
    await open(tester);
    expect(tester.takeException(), isNull);
    final tile = find.ancestor(of: find.text('Guest bathroom 9'), matching: find.byType(MushroomPress));
    expect(tester.getSize(tile).height, greaterThan(44));
    await finish(tester);
  });

  test('the rooms on the picture, without what the lidar saw outside', () {
    final r = roomsOnMap(mapAttributes)!;
    // 0..5000 mm both ways, a tenth of a pixel each, and a small margin
    expect(r, const Rect.fromLTRB(90, 390, 610, 910));
    expect(roomsOnMap(const {}), isNull);
    expect(roomsOnMap(const {'calibration_points': [1, 2, 3], 'rooms': {}}), isNull);
  });
}
