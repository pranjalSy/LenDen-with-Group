import 'package:flutter/material.dart';

import '../../core/theme/ld_tokens.dart';
import 'logo_mark.dart';

/// The splash as Flutter draws it (design section "splash"): the app
/// background, the mark in the middle and the LenDen wordmark at the bottom.
/// It matches Android's own splash (res/drawable/splash_icon.xml and
/// splash_branding.png), so the hand-over from Android to the app is seamless.
///
/// The wordmark is the very same picture Android shows (both are drawn by
/// tool/gen_icons_test.dart), not live text: the app doesn't bundle Roboto, so
/// text fell back to the phone's own font and the word visibly changed at the
/// hand-over.
class SplashView extends StatelessWidget {
  const SplashView({super.key});

  /// Android's branding image: a 200 x 80 dp box, 60 dp above the bottom.
  static const Size brandingSize = Size(200, 80);
  static const double bottomGap = 60;

  @override
  Widget build(BuildContext context) {
    final dark = MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    final c = dark ? LdColors.dark : LdColors.light;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: c.bg,
        child: Stack(children: <Widget>[
          const Center(child: LogoMark()),
          Positioned(
            left: 0,
            right: 0,
            bottom: bottomGap,
            height: brandingSize.height,
            child: Center(
              child: Semantics(
                label: 'LenDen',
                header: true,
                child: Image.asset(
                  dark ? 'assets/splash/branding_dark.png' : 'assets/splash/branding_light.png',
                  width: brandingSize.width,
                  height: brandingSize.height,
                  excludeFromSemantics: true,
                  gaplessPlayback: true,
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
