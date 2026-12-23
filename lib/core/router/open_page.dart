import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:go_router/go_router.dart';

import '../../features/groups/logic/groups_providers.dart';
import '../../features/lenden/logic/lenden_providers.dart';
import '../period.dart';
import '../security/security_providers.dart';

/// Opens a group's page with its numbers already read.
Future<void> openGroup(BuildContext context, String id) =>
    _open(context, '/groups/$id', (_) => <_Read>[groupViewProvider(id)]);

/// Opens a friend's page with the balance and this month's entries already read.
Future<void> openFriend(BuildContext context, String id) => _open(
  context,
  '/contacts/$id',
  (box) => <_Read>[
    friendProvider(id),
    periodEntriesProvider((period: Period.month(box.read(clockProvider)()), personId: id)),
  ],
);

typedef _Read = ProviderListenable<AsyncValue<Object?>>;

/// Longer than reading ever takes; then the page opens anyway.
const Duration _longest = Duration(milliseconds: 200);

bool _opening = false;

/// Reads first, then pushes: a page that slides in empty and fills up a moment
/// later looks like a blink.
Future<void> _open(BuildContext context, String path, List<_Read> Function(ProviderContainer box) reads) async {
  // A second tap in the meantime must not open it twice.
  if (_opening) return;
  _opening = true;
  final box = ProviderScope.containerOf(context, listen: false);
  final ready = Completer<void>();
  final subs = <ProviderSubscription<AsyncValue<Object?>>>[];
  void check() {
    if (!ready.isCompleted && subs.every((s) => !s.read().isLoading)) ready.complete();
  }

  try {
    for (final r in reads(box)) {
      subs.add(box.listen(r, (_, _) => scheduleMicrotask(check)));
    }
    check();
    if (!ready.isCompleted) {
      final late = Timer(_longest, () {
        if (!ready.isCompleted) ready.complete();
      });
      await ready.future;
      late.cancel();
    }
  } finally {
    _opening = false;
  }
  if (context.mounted) await context.push(path);
  for (final s in subs) {
    s.close();
  }
}
