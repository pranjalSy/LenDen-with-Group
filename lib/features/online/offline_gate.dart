import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/feel.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/step_frame.dart';
import 'online_providers.dart';

/// Without internet the app can't be used: a popup that can't be closed covers
/// everything, and goes by itself once the internet is back. What was open
/// stays as it was underneath, a half-filled form too.
class OfflineGate extends ConsumerStatefulWidget {
  const OfflineGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<OfflineGate> createState() => _OfflineGateState();
}

class _OfflineGateState extends ConsumerState<OfflineGate> {
  late final AppLifecycleListener _life;

  @override
  void initState() {
    super.initState();
    // Back from Android's settings, perhaps with the internet on.
    _life = AppLifecycleListener(onResume: () => unawaited(ref.read(onlineProvider.notifier).check()));
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final blocked = ref.watch(offlineBlockProvider);
    ref.listen(offlineBlockProvider, (_, _) => Feel.tick());
    return Stack(
      children: <Widget>[
        ExcludeFocus(
          excluding: blocked,
          child: ExcludeSemantics(excluding: blocked, child: widget.child),
        ),
        Positioned.fill(
          child: IgnorePointer(
            ignoring: !blocked,
            child: AnimatedSwitcher(
              duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 260),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, a) => FadeTransition(opacity: a, child: child),
              child: blocked ? const _OfflinePopup() : const SizedBox.shrink(),
            ),
          ),
        ),
      ],
    );
  }
}

class _OfflinePopup extends ConsumerStatefulWidget {
  const _OfflinePopup();

  @override
  ConsumerState<_OfflinePopup> createState() => _OfflinePopupState();
}

class _OfflinePopupState extends ConsumerState<_OfflinePopup> {
  bool _checking = false;
  bool _still = false;

  /// Android tells of most changes; this also catches a Wi-Fi whose internet
  /// comes back while it stays connected.
  late final Timer _poll;

  @override
  void initState() {
    super.initState();
    _poll = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!_checking) unawaited(ref.read(onlineProvider.notifier).check());
    });
  }

  @override
  void dispose() {
    _poll.cancel();
    super.dispose();
  }

  Future<void> _check() async {
    if (_checking) return;
    setState(() {
      _checking = true;
      _still = false;
    });
    final on = await ref.read(onlineProvider.notifier).check();
    if (!mounted) return;
    setState(() {
      _checking = false;
      _still = !on;
    });
    if (!on) Feel.wrong();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    final note = _checking ? 'Checking…' : (_still ? 'Still no internet.' : 'Your entries are safe on this phone.');
    return ColoredBox(
      color: Colors.black.withValues(alpha: 0.6),
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Ld.space5),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Semantics(
                scopesRoute: true,
                namesRoute: true,
                explicitChildNodes: true,
                label: 'No internet',
                child: Material(
                  color: c.sheet,
                  borderRadius: BorderRadius.circular(Ld.radiusSheet),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(Ld.space5, Ld.space6, Ld.space5, Ld.space3),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(color: c.surface3, shape: BoxShape.circle),
                          child: Icon(Icons.wifi_off_rounded, size: 30, color: c.textSecondary),
                        ),
                        const SizedBox(height: Ld.space4),
                        Text(
                          'No internet connection',
                          textAlign: TextAlign.center,
                          style: LdType.headline.copyWith(color: c.text),
                        ),
                        const SizedBox(height: Ld.space2),
                        Text(
                          'Turn on Wi-Fi or mobile data to use LenDen. This closes by itself once you are online.',
                          textAlign: TextAlign.center,
                          style: LdType.body.copyWith(color: c.textSecondary),
                        ),
                        const SizedBox(height: Ld.space3),
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            note,
                            textAlign: TextAlign.center,
                            style: LdType.caption.copyWith(color: _still ? c.danger : c.textSecondary),
                          ),
                        ),
                        const SizedBox(height: Ld.space5),
                        PrimaryButton(
                          label: 'Turn on internet',
                          onPressed: () => unawaited(ref.read(networkSourceProvider).openSettings()),
                        ),
                        const SizedBox(height: Ld.space1),
                        TextButton(
                          onPressed: _check,
                          style: TextButton.styleFrom(
                            foregroundColor: c.brand,
                            textStyle: LdType.label,
                            minimumSize: const Size(48, 48),
                          ),
                          child: const Text('Check again'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Back while the popup is up leaves the app, instead of closing pages unseen
/// behind it.
class OfflineBackDispatcher extends RootBackButtonDispatcher {
  OfflineBackDispatcher(this.blocked);

  final bool Function() blocked;

  @override
  Future<bool> didPopRoute() async {
    if (!blocked()) return super.didPopRoute();
    await SystemNavigator.pop();
    return true;
  }
}
