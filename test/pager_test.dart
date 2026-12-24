import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nspanel_app/ui/pager.dart';

void main() {
  // The forum report: an automation sets the page entity to 0 when the
  // screensaver comes on, and nothing happens. Someone had swiped to another
  // page by hand, and HA's "0" was the value it had last asked for.
  testWidgets('HA turns the page after a swipe by hand, also to the page it asked for last', (t) async {
    final jump = PageJump();
    final shown = <int>[];
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PanelPager(
            jump: jump,
            onPage: shown.add,
            pages: [for (final n in ['one', 'two', 'three']) Center(child: Text(n))],
          ),
        ),
      ),
    );
    expect(find.text('one'), findsOneWidget);

    // a swipe by hand to the second page
    await t.drag(find.byType(PageView), const Offset(-500, 0));
    await t.pumpAndSettle();
    expect(shown.last, 1);

    // HA: page 0 - never asked for before, but 0 is where the notifier starts
    jump.go(0);
    await t.pumpAndSettle();
    expect(shown.last, 0);
    expect(find.text('one'), findsOneWidget);

    // HA: page 2, a swipe back by hand, then page 2 again
    jump.go(2);
    await t.pumpAndSettle();
    expect(shown.last, 2);
    await t.drag(find.byType(PageView), const Offset(500, 0));
    await t.pumpAndSettle();
    expect(shown.last, 1);
    jump.go(2);
    await t.pumpAndSettle();
    expect(shown.last, 2);
    expect(find.text('three'), findsOneWidget);

    // out of range is the last page, not an exception
    jump.go(0);
    await t.pumpAndSettle();
    jump.go(9);
    await t.pumpAndSettle();
    expect(shown.last, 2);
    expect(t.takeException(), isNull);
  });

  testWidgets('a touch on the rim of the glass presses the card beside it', (t) async {
    t.view.physicalSize = const Size(480, 480);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final pressed = <String>[];
    Widget card(String name) => Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (d) => pressed.add(name),
        child: SizedBox.expand(child: Text(name)),
      ),
    );
    Widget row(String a, String b) => Expanded(
      child: Row(children: [card(a), const SizedBox(width: 12), card(b)]),
    );
    final page = Column(children: [row('a', 'b'), const SizedBox(height: 12), row('c', 'd')]);
    await t.pumpWidget(MaterialApp(home: Scaffold(body: PanelPager(pages: [page]))));
    for (final at in const [Offset(1, 100), Offset(478, 100), Offset(100, 479), Offset(479, 479), Offset(300, 0)]) {
      await t.tapAt(at);
    }
    expect(pressed, ['a', 'b', 'c', 'd', 'b']);
    pressed.clear();
    // between two cards is still neither of them
    await t.tapAt(const Offset(240, 479));
    await t.tapAt(const Offset(1, 240));
    expect(pressed, isEmpty);

    // the dots are no card
    await t.pumpWidget(MaterialApp(home: Scaffold(body: PanelPager(key: UniqueKey(), pages: [page, page]))));
    await t.tapAt(const Offset(100, 475));
    expect(pressed, isEmpty);
    await t.tapAt(const Offset(1, 100));
    expect(pressed, ['a']);
  });
}
