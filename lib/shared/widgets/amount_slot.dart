import 'package:flutter/widgets.dart';

/// The trailing amount or value ("System", "₹ INR") in a row whose title
/// is [Expanded].
///
/// It takes only the width the amount needs, so the amount sits at the right
/// edge and the title gets the rest. A very long amount is capped at about
/// half of the row (the screen less [reserved], the card margins, padding
/// and avatar); with a scale-down [FittedBox] child it then shrinks instead of
/// overflowing. The title never gets less room than half the row.
///
/// Don't use [Flexible] here: next to an [Expanded] title both get flex 1,
/// the amount is always handed half the row and ends up in the middle.
class AmountSlot extends StatelessWidget {
  const AmountSlot({super.key, required this.child, this.reserved = 136});

  final Widget child;

  /// Width on the row's line that is not title or amount.
  final double reserved;

  @override
  Widget build(BuildContext context) {
    final cap = (MediaQuery.sizeOf(context).width - reserved) / 2;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: cap < 0 ? 0 : cap),
      child: child,
    );
  }
}
