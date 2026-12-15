import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// A tab screen: large left-aligned title, optional trailing button, and a
/// scrolling column that leaves room for the floating nav bar.
class ScreenScaffold extends StatelessWidget {
  const ScreenScaffold({super.key, required this.title, required this.children, this.trailing, this.titleWidget});

  final String title;

  /// Draws the title instead of plain [title] text (Home's wordmark).
  final Widget? titleWidget;
  final Widget? trailing;
  final List<Widget> children;

  /// Space under the content so the last row clears the nav bar.
  static const double navClearance = Ld.sizeTabbar + 18 + Ld.space6;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(Ld.space5, Ld.space3, Ld.space5, navClearance + bottom),
          children: <Widget>[
            SizedBox(
              height: 48,
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: titleWidget ??
                        Semantics(
                          header: true,
                          child: Text(title, style: LdType.title.copyWith(color: c.text)),
                        ),
                  ),
                  ?trailing,
                ],
              ),
            ),
            ...children,
          ],
        ),
      ),
    );
  }
}
