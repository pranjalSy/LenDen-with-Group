import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../feel.dart';
import 'root_pages.dart';
import '../../features/groups/logic/groups_providers.dart';
import '../../features/lenden/ui/entry_form_screen.dart';
import '../../shared/widgets/glass.dart';
import '../../shared/widgets/glass_nav_bar.dart';
import '../theme/app_theme.dart';

/// The main app frame: the current tab, the floating glass nav bar, and the
/// "+" menu (You gave, You took, Split a bill).
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  static const List<NavItem> items = <NavItem>[
    NavItem(icon: Icons.home_rounded, label: 'Home'),
    NavItem(icon: Icons.person_rounded, label: 'Contacts'),
    NavItem(icon: Icons.groups_rounded, label: 'Groups'),
    NavItem(icon: Icons.settings_rounded, label: 'Settings'),
  ];

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> with SingleTickerProviderStateMixin {
  bool _menuOpen = false;

  /// The frame that opens the app builds only the tab, the next one the nav
  /// bar, which slides in once Home is ready ([ScreenReady]). The + menu is
  /// built later, or when opened.
  bool _barBuilt = false;
  bool _barIn = false;
  bool _menuBuilt = false;
  Timer? _menuLater;

  /// The groups are read behind Home, so their tab opens with them.
  ProviderSubscription<Object?>? _groups;

  void _bringBar() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _barBuilt = true);
    });
    // Should Home take too long, the bar comes without it.
    _menuLater = Timer(const Duration(milliseconds: 2400), () {
      setState(() => _menuBuilt = _barIn = true);
      _groups = ProviderScope.containerOf(context, listen: false).listen(groupsProvider, (_, _) {});
    });
  }

  /// Runs while a second back press leaves the app.
  Timer? _exit;
  static const Duration _exitWindow = Duration(seconds: 2);

  /// Back on a tab: close the keyboard, then the + menu, then go to Home;
  /// on Home, leave only on a second press within [_exitWindow].
  void _back() {
    if (MediaQuery.viewInsetsOf(context).bottom > 0) {
      FocusManager.instance.primaryFocus?.unfocus();
      return;
    }
    if (_menuOpen) {
      _setMenu(false);
      return;
    }
    if (widget.shell.currentIndex != 0) {
      widget.shell.goBranch(0);
      return;
    }
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    if (_exit?.isActive ?? false) {
      _exit!.cancel();
      SystemNavigator.pop();
      return;
    }
    _exit = Timer(_exitWindow, () {});
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Press back again to exit'),
        duration: _exitWindow,
        // Above the floating nav bar, like the Undo bar.
        margin: EdgeInsets.fromLTRB(Ld.space4, 0, Ld.space4, Ld.sizeTabbar + 18 + Ld.space3),
      ),
    );
  }

  /// Drives the + menu: items grow out of the + button one after another
  /// (nearest first) and leave faster than they came, the way they came.
  late final AnimationController _menu;

  /// Each item's own part of [_menu], by its distance from the + button.
  late final List<CurvedAnimation> _items;

  @override
  void initState() {
    super.initState();
    _bringBar();
    _menu = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
      reverseDuration: const Duration(milliseconds: 150),
    );
    _items = <CurvedAnimation>[
      for (var i = 0; i < 3; i++)
        CurvedAnimation(
          parent: _menu,
          curve: Interval(i * 0.14, i * 0.14 + 0.6, curve: Curves.easeOutCubic),
          reverseCurve: Curves.easeInCubic,
        ),
    ];
  }

  @override
  void dispose() {
    _exit?.cancel();
    _menuLater?.cancel();
    _groups?.close();
    for (final a in _items) {
      a.dispose();
    }
    _menu.dispose();
    super.dispose();
  }

  void _setMenu(bool open) {
    setState(() {
      _menuOpen = open;
      _menuBuilt = _menuBuilt || open;
    });
    if (MediaQuery.disableAnimationsOf(context)) {
      _menu.value = open ? 1 : 0;
    } else if (open) {
      _menu.forward();
    } else {
      _menu.reverse();
    }
  }

  void _go(int i) {
    _setMenu(false);
    widget.shell.goBranch(i, initialLocation: i == widget.shell.currentIndex);
  }

  void _open(EntryKind kind) {
    _setMenu(false);
    context.push('/entry/new?kind=${kind.name}');
  }

  /// One menu item, [i] places away from the + button.
  Widget _grow(int i, Widget child) {
    final a = _items[i];
    return FadeTransition(
      opacity: a,
      child: SlideTransition(
        position: Tween<Offset>(begin: Offset(0.08, 0.35 + 0.25 * i), end: Offset.zero).animate(a),
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.6, end: 1).animate(a),
          alignment: Alignment.bottomRight,
          child: child,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final fast = MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 200);
    // With the keyboard up the body shrinks, and the floating bar used to ride
    // up over the list (Contacts search). Slide it away until the keyboard goes.
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: NotificationListener<ScreenReady>(
        onNotification: (_) {
          if (!_barIn) setState(() => _barIn = true);
          return false;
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
                      onTap: () => _setMenu(false),
                      child: ColoredBox(color: c.scrim),
                    ),
                  ),
                ),
              ),
              if (_menuBuilt)
                Positioned(
                  right: 14,
                  bottom: 18 + bottom + Ld.sizeFab + 12,
                  child: IgnorePointer(
                    ignoring: !_menuOpen,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: <Widget>[
                        _grow(
                          2,
                          _MenuItem(
                            icon: Icons.call_split_rounded,
                            label: 'Split a bill',
                            color: c.text,
                            onTap: () => _open(EntryKind.split),
                          ),
                        ),
                        const SizedBox(height: Ld.space2),
                        // Arrows follow the money: took comes in (↙), gave goes out (↗).
                        _grow(
                          1,
                          _MenuItem(
                            icon: Icons.south_west_rounded,
                            label: 'You took',
                            color: c.owe,
                            onTap: () => _open(EntryKind.took),
                          ),
                        ),
                        const SizedBox(height: Ld.space2),
                        _grow(
                          0,
                          _MenuItem(
                            icon: Icons.north_east_rounded,
                            label: 'You gave',
                            color: c.get,
                            onTap: () => _open(EntryKind.gave),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (_barBuilt)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: IgnorePointer(
                    ignoring: keyboard,
                    child: AnimatedSlide(
                      offset: keyboard || !_barIn ? const Offset(0, 1.5) : Offset.zero,
                      duration: _menuBuilt || fast == Duration.zero ? fast : const Duration(milliseconds: 460),
                      curve: Curves.easeOutCubic,
                      child: AnimatedOpacity(
                        opacity: keyboard ? 0 : 1,
                        duration: fast,
                        child: GlassNavBar(
                          items: AppShell.items,
                          index: widget.shell.currentIndex,
                          onTap: _go,
                          plusOpen: _menuOpen,
                          onPlus: () => _setMenu(!_menuOpen),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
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
      Feel.tick();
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
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(icon, size: 20, color: color),
                const SizedBox(width: Ld.space2),
                Text(label, style: LdType.label.copyWith(color: c.text)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
