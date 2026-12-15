import 'package:flutter/material.dart';

/// "LenDen" with the D in the brand green, as on the splash and Home.
class Wordmark extends StatelessWidget {
  const Wordmark({super.key, required this.style, required this.brand, this.textAlign});

  /// The text style; its colour is used for "Len" and "en".
  final TextStyle style;

  /// The colour of the D.
  final Color brand;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'LenDen',
      header: true,
      child: ExcludeSemantics(
        child: Text.rich(
          TextSpan(children: <InlineSpan>[
            const TextSpan(text: 'Len'),
            TextSpan(text: 'D', style: TextStyle(color: brand)),
            const TextSpan(text: 'en'),
          ]),
          textAlign: textAlign,
          style: style,
        ),
      ),
    );
  }
}
