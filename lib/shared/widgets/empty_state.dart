import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// A calm empty state: an icon in a soft circle, one line of title, one line
/// of help, and an optional action.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Ld.space6, vertical: Ld.space10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(color: c.surface3, shape: BoxShape.circle),
            child: Icon(icon, size: 30, color: c.textSecondary),
          ),
          const SizedBox(height: Ld.space4),
          Text(title, textAlign: TextAlign.center, style: LdType.rowTitle.copyWith(color: c.text)),
          const SizedBox(height: Ld.space1),
          Text(message, textAlign: TextAlign.center, style: LdType.caption.copyWith(color: c.textSecondary)),
          if (action != null) ...<Widget>[const SizedBox(height: Ld.space5), action!],
        ],
      ),
    );
  }
}
