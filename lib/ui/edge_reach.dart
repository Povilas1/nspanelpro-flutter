import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Lets what lies next to the rim of the glass be pressed on the rim.
///
/// The cards stop short of the edge of the screen, and a finger that aims at
/// one there lands on the margin as often as on the card. A touch within
/// [reach] of an edge finds what is [reach] in from it. Only the search moves:
/// a gesture still gets the finger's real position.
///
/// The idea is Carl's, https://github.com/carlreader/nspanelpro-flutter (MIT).
class EdgeReach extends SingleChildRenderObjectWidget {
  const EdgeReach({super.key, required this.reach, super.child});
  final EdgeInsets reach;

  @override
  RenderEdgeReach createRenderObject(BuildContext context) => RenderEdgeReach(reach);

  @override
  void updateRenderObject(BuildContext context, RenderEdgeReach renderObject) => renderObject.reach = reach;
}

class RenderEdgeReach extends RenderProxyBox {
  RenderEdgeReach(this.reach);
  EdgeInsets reach;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (!size.contains(position)) return false;
    final inner = reach.deflateRect(Offset.zero & size);
    if (inner.width < 1 || inner.height < 1) return super.hitTest(result, position: position);
    return super.hitTest(
      result,
      position: Offset(
        position.dx.clamp(inner.left, inner.right - 1),
        position.dy.clamp(inner.top, inner.bottom - 1),
      ),
    );
  }
}
