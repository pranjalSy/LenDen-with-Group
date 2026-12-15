import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// A `surface` card with the card radius and a hairline edge.
class LdCard extends StatelessWidget {
  const LdCard({super.key, required this.child, this.padding = EdgeInsets.zero});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Ld.radiusCard),
        border: Border.all(color: c.hairline),
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

/// A round 44dp icon button on `surface-3`.
class LdIconButton extends StatelessWidget {
  const LdIconButton({super.key, required this.icon, required this.label, this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    final enabled = onTap != null;
    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      label: label,
      // excludeSemantics drops the InkWell's tap, so give TalkBack its own.
      onTap: onTap,
      excludeSemantics: true,
      child: Opacity(
        opacity: enabled ? 1 : 0.4,
        child: Material(
          color: c.surface3,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(width: 44, height: 44, child: Icon(icon, size: 22, color: c.text)),
          ),
        ),
      ),
    );
  }
}
