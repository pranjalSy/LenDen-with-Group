import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenden/core/theme/ld_tokens.dart';
import 'package:lenden/shared/widgets/logo_mark.dart';
import 'package:lenden/shared/widgets/splash_view.dart';
import 'package:lenden/shared/widgets/wordmark.dart';

void main() {
  testWidgets('the splash shows the mark and the wordmark on the app background', (t) async {
    await t.pumpWidget(const SplashView());
    expect(find.byType(LogoMark), findsOneWidget);
    expect(find.bySemanticsLabel('LenDen'), findsOneWidget);
    final box = t.widget<ColoredBox>(find.byType(ColoredBox).first);
    expect(box.color, LdColors.light.bg);
  });

  testWidgets('in dark mode it uses the OLED background', (t) async {
    t.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(t.platformDispatcher.clearPlatformBrightnessTestValue);
    await t.pumpWidget(const SplashView());
    final box = t.widget<ColoredBox>(find.byType(ColoredBox).first);
    expect(box.color, LdColors.dark.bg);
  });

  testWidgets('the wordmark colours only the D', (t) async {
    await t.pumpWidget(const Directionality(
      textDirection: TextDirection.ltr,
      child: Wordmark(style: TextStyle(color: Color(0xFF111111)), brand: Color(0xFF0F5C45)),
    ));
    final rich = t.widget<Text>(find.byType(Text)).textSpan! as TextSpan;
    final spans = rich.children!.cast<TextSpan>();
    expect(spans.map((s) => s.text).join(), 'LenDen');
    expect(spans[1].style!.color, const Color(0xFF0F5C45));
    expect(find.bySemanticsLabel('LenDen'), findsOneWidget);
  });
}
