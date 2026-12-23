// Draws the PNG app icons from the same LogoPainter the app uses.
// Run: flutter test tool/gen_icons_test.dart
//
// - android/app/src/main/res/mipmap-*/ic_launcher.png: the legacy icon for
//   launchers and screens that don't use the adaptive one;
// - design/icon/play_store_512.png: the Google Play listing icon (Play adds
//   its own rounded mask, so it is a full square);
// - res/drawable[-night]-*/splash_branding.png: the "LenDen" wordmark under
//   Android 12+'s splash (200 x 80 dp), light and dark. Roboto comes from
//   the Flutter SDK (Apache 2.0);
// - assets/splash/[N.Nx/]branding_{light,dark}.png: the same wordmark for
//   Flutter's SplashView. Rerun this after a brand colour change.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenden/core/theme/ld_tokens.dart';
import 'package:lenden/shared/widgets/logo_mark.dart';

const String _fonts = 'C:/flutter/bin/cache/artifacts/material_fonts';

Future<void> _loadRoboto() async {
  final loader = FontLoader('Roboto');
  for (final f in <String>['roboto-medium.ttf', 'roboto-bold.ttf']) {
    final bytes = File('$_fonts/$f').readAsBytesSync();
    loader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
  }
  await loader.load();
}

/// The wordmark, centred in a 200 x 80 dp box at [scale] pixels per dp.
Future<void> _branding(String path, double scale, LdColors c) async {
  final w = (200 * scale).round(), h = (80 * scale).round();
  final rec = ui.PictureRecorder();
  final canvas = Canvas(rec);
  final tp = TextPainter(
    textDirection: TextDirection.ltr,
    text: TextSpan(
      style: TextStyle(
        fontFamily: 'Roboto',
        fontSize: 22 * scale,
        height: 28 / 22,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2 * scale,
        color: c.text,
      ),
      children: <InlineSpan>[
        const TextSpan(text: 'Len'),
        TextSpan(text: 'D', style: TextStyle(color: c.brand)),
        const TextSpan(text: 'en'),
      ],
    ),
  )..layout();
  tp.paint(canvas, Offset((w - tp.width) / 2, (h - tp.height) / 2));
  final image = await rec.endRecording().toImage(w, h);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  File(path)
    ..createSync(recursive: true)
    ..writeAsBytesSync(bytes!.buffer.asUint8List());
}

Future<void> _png(String path, int px, LogoPainter painter) async {
  final rec = ui.PictureRecorder();
  painter.paint(Canvas(rec), Size(px.toDouble(), px.toDouble()));
  final image = await rec.endRecording().toImage(px, px);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  File(path)
    ..createSync(recursive: true)
    ..writeAsBytesSync(bytes!.buffer.asUint8List());
}

void main() {
  testWidgets('write the icon PNGs', (t) async {
    await t.runAsync(() async {
      const legacy = LogoPainter(background: LogoColors.green, backgroundRadius: 0.22, zoom: 1.3);
      const sizes = <String, int>{'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192};
      for (final e in sizes.entries) {
        await _png('android/app/src/main/res/mipmap-${e.key}/ic_launcher.png', e.value, legacy);
      }
      await _png('design/icon/play_store_512.png', 512, const LogoPainter(background: LogoColors.green, zoom: 1.3));
      await _png('design/icon/preview_1024.png', 1024, legacy);

      await _loadRoboto();
      const dpi = <String, double>{'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4};
      for (final e in dpi.entries) {
        await _branding('android/app/src/main/res/drawable-${e.key}/splash_branding.png', e.value, LdColors.light);
        await _branding('android/app/src/main/res/drawable-night-${e.key}/splash_branding.png', e.value, LdColors.dark);
        // The same pictures for Flutter's SplashView, so the wordmark doesn't
        // change when Android hands the splash over to the app.
        final dir = e.value == 1 ? 'assets/splash' : 'assets/splash/${e.value}x';
        await _branding('$dir/branding_light.png', e.value, LdColors.light);
        await _branding('$dir/branding_dark.png', e.value, LdColors.dark);
      }
    });
  });
}
