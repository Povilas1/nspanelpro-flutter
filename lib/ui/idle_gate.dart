import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Lays [idle] over [child] once nobody has touched the panel for [after].
///
/// The first touch takes it away and does nothing else: whatever lies under
/// the finger does not hear of it, nor of any finger that joins it before it
/// lifts. The child stays built and painted below, so it is there at once.
///
/// It only draws. When the display dims or sleeps is up to Android.
class IdleGate extends StatefulWidget {
  const IdleGate({super.key, required this.after, required this.idle, required this.child});

  /// Null is never.
  final Duration? after;
  final WidgetBuilder idle;
  final Widget child;

  @override
  State<IdleGate> createState() => _IdleGateState();
}

class _IdleGateState extends State<IdleGate> {
  Timer? _timer;
  bool _idle = false;

  /// The finger that woke the panel, until it lifts.
  int? _waking;
  final _down = <int>{};

  @override
  void initState() {
    super.initState();
    // every touch there is, also those on a page over the dashboard
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
    _arm();
  }

  @override
  void dispose() {
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    _timer?.cancel();
    super.dispose();
  }

  void _arm() {
    _timer?.cancel();
    final after = widget.after;
    if (after != null && !_idle && _down.isEmpty) _timer = Timer(after, _sleep);
  }

  void _onPointer(PointerEvent e) {
    if (e is PointerDownEvent) {
      _down.add(e.pointer);
    } else if (e is PointerUpEvent || e is PointerCancelEvent) {
      _down.remove(e.pointer);
      if (e.pointer == _waking) setState(() => _waking = null);
    } else {
      return;
    }
    _arm();
  }

  void _sleep() {
    // a long-press page left open would hide the idle screen
    Navigator.of(context).popUntil((r) => r.isFirst);
    setState(() => _idle = true);
  }

  void _wake(PointerDownEvent e) => setState(() {
    _idle = false;
    _waking = e.pointer;
  });

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      AbsorbPointer(absorbing: _idle || _waking != null, child: widget.child),
      if (_idle)
        Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _wake,
          child: RepaintBoundary(child: widget.idle(context)),
        ),
    ],
  );
}
