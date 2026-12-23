import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/security/auth_service.dart';
import '../../../core/security/security_providers.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/pin_pad.dart';
import '../logic/lock_logic.dart';

/// Opens LenDen with the fingerprint or the 4-digit PIN.
class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key});

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  final GlobalKey<PinPadState> _pad = GlobalKey<PinPadState>();
  String? _message;
  DateTime? _lockedUntil;
  Timer? _tick;
  bool _checking = false;

  /// Right PIN: the pad shows its tick, then [_open] unlocks.
  bool _accepted = false;
  bool _fingerReady = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final until = await ref.read(authServiceProvider).pinLockedUntil();
    if (until != null) _startWait(until);
    final enabled = ref.read(appSettingsProvider).biometricEnabled;
    final available = enabled && await ref.read(biometricsProvider).isAvailable();
    if (!mounted) return;
    setState(() => _fingerReady = available);
    // Ask for the fingerprint right away; cancel falls back to the PIN pad.
    if (available && until == null) unawaited(_finger());
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  void _startWait(DateTime until) {
    _tick?.cancel();
    setState(() => _lockedUntil = until);
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (!ref.read(clockProvider)().isBefore(until)) {
        _tick?.cancel();
        setState(() {
          _lockedUntil = null;
          _message = null;
        });
      } else {
        setState(() {});
      }
    });
  }

  Future<void> _finger() async {
    final ok = await ref.read(biometricsProvider).authenticate('Unlock LenDen');
    if (ok && mounted) ref.read(lockProvider.notifier).unlock();
  }

  Future<void> _check(String pin) async {
    setState(() => _checking = true);
    final r = await ref.read(authServiceProvider).checkPin(pin);
    if (!mounted) return;
    setState(() => _checking = false);
    switch (r) {
      case CheckOk():
        setState(() => _accepted = true);
      case CheckWrong(:final triesLeft):
        setState(() => _message = triesLeft == 1 ? 'Wrong PIN. 1 try left.' : 'Wrong PIN. $triesLeft tries left.');
        _pad.currentState?.clear(shake: true);
      case CheckLocked(:final until):
        _pad.currentState?.clear(shake: true);
        _startWait(until);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    final name = ref.watch(appSettingsProvider.select((s) => s.userName));
    final waiting = _lockedUntil != null;
    final left = waiting ? _lockedUntil!.difference(ref.read(clockProvider)()) : Duration.zero;
    final status = waiting ? 'Too many wrong tries. Try again in ${formatWait(left)}.' : _message;
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  const SizedBox(height: Ld.space6),
                  Icon(Icons.lock_rounded, size: 28, color: c.brand),
                  const SizedBox(height: Ld.space3),
                  Semantics(
                    header: true,
                    child: Text(
                      name.isEmpty ? 'Welcome back' : 'Welcome back, $name',
                      textAlign: TextAlign.center,
                      style: LdType.headline.copyWith(color: c.text),
                    ),
                  ),
                  SizedBox(
                    height: 44,
                    child: Center(
                      child: status == null
                          ? Text('Enter your PIN', style: LdType.caption.copyWith(color: c.textSecondary))
                          : Semantics(
                              liveRegion: true,
                              child: Text(status, textAlign: TextAlign.center, style: LdType.caption.copyWith(color: c.danger)),
                            ),
                    ),
                  ),
                  PinPad(
                    key: _pad,
                    enabled: !waiting && !_checking && !_accepted,
                    busy: _checking,
                    done: _accepted,
                    onDone: () => ref.read(lockProvider.notifier).unlock(),
                    onCompleted: _check,
                    leadingIcon: _fingerReady ? Icons.fingerprint_rounded : null,
                    leadingLabel: 'Use fingerprint',
                    onLeading: waiting ? null : _finger,
                  ),
                  const SizedBox(height: Ld.space4),
                  TextButton(
                    onPressed: () => context.push('/lock/forgot'),
                    style: TextButton.styleFrom(foregroundColor: c.brand, textStyle: LdType.label, minimumSize: const Size(48, 48)),
                    child: const Text('Forgot PIN?'),
                  ),
                  const SizedBox(height: Ld.space2),
                  Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
                    Icon(Icons.lock_outline_rounded, size: 14, color: c.textSecondary),
                    const SizedBox(width: Ld.space1),
                    Flexible(
                      child: Text('Stored only on this phone',
                          textAlign: TextAlign.center, style: LdType.caption.copyWith(color: c.textSecondary)),
                    ),
                  ]),
                  const SizedBox(height: Ld.space6),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
