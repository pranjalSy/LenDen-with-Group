import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/settings/app_settings.dart';
import '../../core/theme/app_theme.dart';

/// A Liquid Glass surface: blurred backdrop, translucent fill, a light rim on
/// top and a hairline contour. Used only for the nav bar, sheets and one
/// scroll-edge fade. It is the opaque `glass-solid` colour with no blur when
/// [solid] is set, when Settings › Glass level is Solid, under high contrast,
/// and on phones too weak for blur ([solidGlassProvider]).
class GlassSurface extends ConsumerWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(Ld.radiusFull)),
    this.solid = false,
    this.shadow = true,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final bool solid;
  final bool shadow;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.ld;
    final solid = this.solid ||
        ref.watch(solidGlassProvider) ||
        MediaQuery.highContrastOf(context) ||
        ref.watch(appSettingsProvider.select((s) => s.glassLevel)) == GlassLevel.solid;
    final decorated = DecoratedBox(
      decoration: BoxDecoration(
        color: solid ? c.glassSolid : c.glassFill,
        borderRadius: borderRadius,
        border: Border.all(color: c.glassContour, width: 0.75),
        gradient: solid
            ? null
            : LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[
                  Color.alphaBlend(c.glassRimLow, c.glassFill),
                  c.glassFill,
                ],
              ),
      ),
      child: DecoratedBox(
        // The rim: a 1px light edge, brightest at the top.
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          border: Border(top: BorderSide(color: c.glassRim, width: 1)),
        ),
        child: child,
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: borderRadius, boxShadow: shadow ? c.shadowFloat : null),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: solid
            ? decorated
            : BackdropFilter(
                filter: ImageFilter.blur(sigmaX: Ld.blurGlass / 2, sigmaY: Ld.blurGlass / 2),
                child: decorated,
              ),
      ),
    );
  }
}
