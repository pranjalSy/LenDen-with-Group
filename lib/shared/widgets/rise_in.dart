import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Grows a list tile to full size as it comes up from the bottom of the
/// screen, and shrinks it again on the way down.
///
/// It follows the finger: the size depends only on where the tile is, and
/// near the end of the list all tiles are full size, since they can come up no
/// further. The
/// work is one scale at paint time, with no rebuild, layout, ticker or
/// opacity layer, so it stays cheap on slow phones. Off with "Remove
/// animations".
class RiseIn extends SingleChildRenderObjectWidget {
  // The boundary lets the scale change without painting the tile again.
  RiseIn({super.key, required Widget child}) : super(child: RepaintBoundary(child: child));

  /// Size at the very bottom edge.
  static const double minScale = 0.8;

  /// Height above the bottom edge over which a tile reaches full size.
  static const double zone = 240;

  @override
  RenderObject createRenderObject(BuildContext context) => RenderRiseIn(
        position: Scrollable.of(context).position,
        screenHeight: MediaQuery.sizeOf(context).height,
        enabled: !MediaQuery.disableAnimationsOf(context),
      );

  @override
  void updateRenderObject(BuildContext context, RenderRiseIn renderObject) => renderObject
    ..position = Scrollable.of(context).position
    ..screenHeight = MediaQuery.sizeOf(context).height
    ..enabled = !MediaQuery.disableAnimationsOf(context)
    // Rebuilt with other neighbours (a search): it may sit elsewhere now.
    ..markNeedsPaint();
}

class RenderRiseIn extends RenderProxyBox {
  RenderRiseIn({required this._position, required this._screenHeight, required this._enabled});

  ScrollPosition _position;
  set position(ScrollPosition v) {
    if (identical(v, _position)) return;
    if (attached) {
      _position.removeListener(_onScroll);
      v.addListener(_onScroll);
    }
    _position = v;
  }

  // The whole screen, not the list: the keyboard shrinks the list, and tiles
  // in the middle would then be left small when it goes.
  double _screenHeight;
  set screenHeight(double v) => _screenHeight = v;

  bool _enabled;
  set enabled(bool v) => _enabled = v;

  double _scale = 1;

  /// The size it is drawn at now, 1 = full.
  double get scale => _scale;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _position.addListener(_onScroll);
  }

  @override
  void detach() {
    _position.removeListener(_onScroll);
    super.detach();
  }

  /// Height of the tile's top above the screen's bottom edge, and the scroll
  /// offset, when it was last painted.
  double _up = 0;
  double _pixels = 0;

  // Runs for every tile on every scrolled frame, so it only adds: finding a
  // tile's real place walks up the whole tree, which [paint] does just for
  // the few tiles near the edge.
  void _onScroll() {
    final next = _scaleAt(_up + _position.pixels - _pixels);
    if ((next - _scale).abs() > 0.001) markNeedsPaint();
  }

  double _scaleAt(double top) {
    if (!_enabled || top >= RiseIn.zone || !_position.hasContentDimensions) return 1;
    // What can't be scrolled any more counts as height.
    final up = top + (RiseIn.zone - _position.extentAfter).clamp(0.0, RiseIn.zone);
    if (up >= RiseIn.zone) return 1;
    final t = (up / RiseIn.zone).clamp(0.0, 1.0);
    return RiseIn.minScale + (1 - RiseIn.minScale) * Curves.easeOut.transform(t);
  }

  Matrix4 get _transform {
    final at = Offset(size.width / 2, size.height);
    return Matrix4.identity()
      ..translateByDouble(at.dx, at.dy, 0, 1)
      ..scaleByDouble(_scale, _scale, 1, 1)
      ..translateByDouble(-at.dx, -at.dy, 0, 1);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    _up = _screenHeight - localToGlobal(Offset.zero).dy;
    _pixels = _position.pixels;
    _scale = _scaleAt(_up);
    if (_scale == 1) {
      layer = null;
      super.paint(context, offset);
    } else {
      layer = context.pushTransform(
        needsCompositing,
        offset,
        _transform,
        super.paint,
        oldLayer: layer as TransformLayer?,
      );
    }
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) => transform.multiply(_transform);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) => result.addWithPaintTransform(
        transform: _transform,
        position: position,
        hitTest: (result, p) => super.hitTestChildren(result, position: p),
      );
}
