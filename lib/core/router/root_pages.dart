import 'dart:async';

import 'package:flutter/material.dart';

/// Sent up by the first screen once all of it is built and it may be shown.
class ScreenReady extends Notification {
  const ScreenReady();
}

/// The pages that take turns at the bottom of the app: the lock screen and
/// the tabs. Screens opened on top of them move as the theme says (iOS style:
/// in from the right with this page drifting left; forms up from the bottom).
///
/// The tabs come forward out of the lock screen when the app unlocks, like an
/// iPhone's home screen. The lock screen is there at once: fading it in would
/// leave the user's money in view for a moment.
class RootPage extends Page<void> {
  const RootPage({required this.child, required this.zoomIn, super.key, super.name, super.arguments});

  final Widget child;

  /// Waits for [ScreenReady], unseen, then comes forward.
  final bool zoomIn;

  @override
  Route<void> createRoute(BuildContext context) => _RootRoute(this);
}

class _RootRoute extends PageRoute<void> with MaterialRouteTransitionMixin<void> {
  _RootRoute(RootPage page) : super(settings: page);

  RootPage get _page => settings as RootPage;

  /// Only keeps the lock screen underneath until [_ZoomIn] is done, which ends
  /// it early.
  @override
  Duration get transitionDuration => _page.zoomIn ? const Duration(seconds: 6) : Duration.zero;

  @override
  Duration get reverseTransitionDuration => Duration.zero;

  @override
  bool get maintainState => true;

  /// The lock screen stands still while the tabs come forward over it.
  @override
  bool canTransitionTo(TransitionRoute<dynamic> nextRoute) =>
      nextRoute is! _RootRoute && super.canTransitionTo(nextRoute);

  @override
  Widget buildContent(BuildContext context) => _page.child;

  void _arrived() => controller?.value = 1;

  @override
  Widget buildTransitions(BuildContext context, Animation<double> a, Animation<double> next, Widget child) {
    // Only how it gives way to the screen above comes from the theme.
    final page = super.buildTransitions(context, kAlwaysCompleteAnimation, next, child);
    return _page.zoomIn ? _ZoomIn(onDone: _arrived, child: page) : page;
  }
}

/// Building Home takes a few long frames, and an animation running through
/// them would jump. So it is built unseen while the PIN's tick stands still,
/// and only then comes forward.
class _ZoomIn extends StatefulWidget {
  const _ZoomIn({required this.onDone, required this.child});

  final VoidCallback onDone;
  final Widget child;

  @override
  State<_ZoomIn> createState() => _ZoomInState();
}

class _ZoomInState extends State<_ZoomIn> with SingleTickerProviderStateMixin {
  late final AnimationController _ctl;
  late final Animation<double> _fade;
  late final Animation<double> _scale;
  late final Timer _latest;
  bool _begun = false;

  @override
  void initState() {
    super.initState();
    _ctl = AnimationController(vsync: this, duration: const Duration(milliseconds: 460));
    _fade = CurvedAnimation(
      parent: _ctl,
      curve: const Interval(0, 0.55, curve: Curves.easeOut),
    );
    _scale = Tween<double>(begin: 0.93, end: 1).animate(CurvedAnimation(parent: _ctl, curve: Curves.easeOutCubic));
    // Never leave the user looking at the lock screen for long.
    _latest = Timer(const Duration(milliseconds: 2500), _begin);
  }

  void _begin() {
    if (_begun || !mounted) return;
    _begun = true;
    _latest.cancel();
    if (MediaQuery.disableAnimationsOf(context)) {
      _ctl.value = 1;
      widget.onDone();
    } else {
      _ctl.forward().whenComplete(widget.onDone);
    }
  }

  @override
  void dispose() {
    _latest.cancel();
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => NotificationListener<ScreenReady>(
    onNotification: (_) {
      _begin();
      return true;
    },
    child: FadeTransition(
      opacity: _fade,
      child: ScaleTransition(scale: _scale, child: widget.child),
    ),
  );
}
