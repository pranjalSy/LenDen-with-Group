import 'package:flutter/material.dart';

import '../../core/theme/ld_tokens.dart';
import 'logo_mark.dart';

/// The splash as Flutter draws it (design section "splash"): the app
/// background, the mark in the middle and the LenDen wordmark at the bottom.
/// It matches Android's own splash (res/drawable/splash_icon.xml and
/// splash_branding.png), so the hand-over from Android to the app is seamless.
class SplashView extends StatelessWidget {
  const SplashView({super.key});

  /// Wordmark size, and where Android puts its branding image: an 80 dp box
  /// 60 dp above the bottom, with the word in its middle.
  static const double wordSize = 22;
  static const double bottomGap = 60 + (80 - 28) / 2;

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
            child: Semantics(
              label: 'LenDen',
              child: ExcludeSemantics(
                child: Text.rich(
                  TextSpan(children: <InlineSpan>[
                    const TextSpan(text: 'Len'),
                    TextSpan(text: 'D', style: TextStyle(color: c.brand)),
                    const TextSpan(text: 'en'),
                  ]),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Roboto',
                    fontSize: wordSize,
                    height: 28 / 22,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.2,
                    color: c.text,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
