import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../features/lenden/ui/entry_form_screen.dart';
import '../../shared/widgets/glass.dart';
import '../../shared/widgets/glass_nav_bar.dart';
import '../theme/app_theme.dart';

/// The main app frame: the current tab, the floating glass nav bar, and the
/// "+" menu (You gave, You took, Split a bill).
class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  static const List<NavItem> items = <NavItem>[
    NavItem(icon: Icons.home_rounded, label: 'Home'),
    NavItem(icon: Icons.person_rounded, label: 'Contacts'),
    NavItem(icon: Icons.groups_rounded, label: 'Groups'),
    NavItem(icon: Icons.settings_rounded, label: 'Settings'),
  ];

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  bool _menuOpen = false;

  void _go(int i) {
    setState(() => _menuOpen = false);
    widget.shell.goBranch(i, initialLocation: i == widget.shell.currentIndex);
  }

  void _open(EntryKind kind) {
    setState(() => _menuOpen = false);
    context.push('/entry/new?kind=${kind.name}');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final fast = MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 200);
    return PopScope(
      canPop: !_menuOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _menuOpen) setState(() => _menuOpen = false);
      },
      child: Scaffold(
        extendBody: true,
        body: Stack(
          children: <Widget>[
            Positioned.fill(child: widget.shell),
            // Soft scrim behind the + menu; tapping it closes the menu.
            Positioned.fill(
              child: IgnorePointer(
                ignoring: !_menuOpen,
                child: AnimatedOpacity(
                  opacity: _menuOpen ? 1 : 0,
                  duration: fast,
                  child: GestureDetector(
                    onTap: () => setState(() => _menuOpen = false),
                    child: ColoredBox(color: c.scrim),
                  ),
                ),
              ),
            ),
            Positioned(
              right: 14,
              bottom: 18 + bottom + Ld.sizeFab + 12,
              child: IgnorePointer(
                ignoring: !_menuOpen,
                child: AnimatedSlide(
                  offset: _menuOpen ? Offset.zero : const Offset(0, 0.06),
                  duration: fast,
                  curve: Curves.easeOutCubic,
                  child: AnimatedOpacity(
                    opacity: _menuOpen ? 1 : 0,
                    duration: fast,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: <Widget>[
                        _MenuItem(icon: Icons.call_split_rounded, label: 'Split a bill', color: c.text, onTap: () => _open(EntryKind.split)),
                        const SizedBox(height: Ld.space2),
                        _MenuItem(icon: Icons.north_east_rounded, label: 'You took', color: c.owe, onTap: () => _open(EntryKind.took)),
                        const SizedBox(height: Ld.space2),
                        _MenuItem(icon: Icons.south_west_rounded, label: 'You gave', color: c.get, onTap: () => _open(EntryKind.gave)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: GlassNavBar(
                items: AppShell.items,
                index: widget.shell.currentIndex,
                onTap: _go,
                plusOpen: _menuOpen,
                onPlus: () => setState(() => _menuOpen = !_menuOpen),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MenuItem extends StatelessWidget {
  const _MenuItem({required this.icon, required this.label, required this.color, required this.onTap});

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    void tap() {
      HapticFeedback.selectionClick();
      onTap();
    }

    return Semantics(
      button: true,
      label: label,
      // excludeSemantics drops the child's tap, so give TalkBack its own.
      onTap: tap,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: tap,
        child: GlassSurface(
          solid: true,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Ld.space4, Ld.space3, Ld.space5, Ld.space3),
            child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
              Icon(icon, size: 20, color: color),
              const SizedBox(width: Ld.space2),
              Text(label, style: LdType.label.copyWith(color: c.text)),
            ]),
          ),
        ),
      ),
    );
  }
}
