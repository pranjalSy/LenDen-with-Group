import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/period.dart';
import '../../features/lenden/data/lenden_repository.dart';
import '../../features/lenden/logic/lenden_providers.dart';

/// The entry list of one [period] (Home, a friend's ledger) and how it moves:
/// - another period slides in from the side it lies on; until it has loaded,
///   the old entries stay, so "No entries" never flashes in between;
/// - a new or restored entry opens its place in the list;
/// - a deleted entry closes its place instead of the list jumping up.
/// With "Remove animations" all of it is instant.
mixin EntryMotion<T extends ConsumerStatefulWidget> on ConsumerState<T>, SingleTickerProviderStateMixin<T> {
  Period get period;

  /// More changes than this at once (an import) just appear.
  static const int _maxMoving = 6;

  late final AnimationController _slide;
  late final Animation<double> _eased;
  bool _slideNext = false;
  double _side = 1;

  List<EntryItem>? _data;
  Period? _dataPeriod;
  final Set<String> _fresh = <String>{};
  final Map<String, ({EntryItem item, int at})> _closing = <String, ({EntryItem item, int at})>{};

  @override
  void initState() {
    super.initState();
    _slide = AnimationController(vsync: this, duration: const Duration(milliseconds: 260), value: 1);
    _eased = CurvedAnimation(parent: _slide, curve: Curves.easeOutCubic);
  }

  @override
  void dispose() {
    _slide.dispose();
    super.dispose();
  }

  /// The period's entries, or the last ones shown while they load. Null
  /// before the first load. Call from build.
  List<EntryItem>? watchEntries({String? personId}) {
    final now = ref.watch(periodEntriesProvider((period: period, personId: personId))).value;
    if (now == null || identical(now, _data)) return _data;
    final old = _data;
    final oldPeriod = _dataPeriod;
    _data = now;
    _dataPeriod = period;
    if (old == null || MediaQuery.disableAnimationsOf(context)) {
      _fresh.clear();
      _closing.clear();
    } else if (oldPeriod != period) {
      _fresh.clear();
      _closing.clear();
      _side = period.from.isAfter(oldPeriod!.from) ? 1 : -1;
      _slideNext = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() => _slideNext = false);
        _slide.forward(from: 0);
      });
    } else {
      final before = <String>{for (final e in old) e.id};
      final after = <String>{for (final e in now) e.id};
      _closing.removeWhere((id, _) => after.contains(id));
      final added = after.difference(before);
      final gone = before.difference(after);
      if (added.length <= _maxMoving) _fresh.addAll(added);
      if (gone.length <= _maxMoving) {
        for (var i = 0; i < old.length; i++) {
          if (gone.contains(old[i].id)) _closing[old[i].id] = (item: old[i], at: i);
        }
      }
    }
    return _data;
  }

  /// What the list draws: the entries, and any deleted ones still closing.
  List<EntryItem> get drawnEntries {
    final list = <EntryItem>[...?_data];
    for (final g in _closing.values) {
      list.insert(g.at.clamp(0, list.length), g.item);
    }
    return list;
  }

  bool isClosing(EntryItem e) => _closing.containsKey(e.id);

  /// Moves [child] in from the side when the period changes.
  Widget sliding(Widget child) {
    final a = _slideNext ? kAlwaysDismissedAnimation : _eased;
    return FadeTransition(
      key: child.key,
      opacity: a,
      child: SlideTransition(
        position: Tween<Offset>(begin: Offset(0.16 * _side, 0), end: Offset.zero).animate(a),
        child: child,
      ),
    );
  }

  /// Opens or closes the place of the list line for [items]: an entry, or a
  /// day header with all of its entries.
  Widget placing(List<EntryItem> items, {required Key key, required Widget child}) => _Place(
    key: key,
    opening: items.every((e) => _fresh.contains(e.id)),
    closing: items.every(isClosing),
    onOpened: () => _fresh.removeAll(items.map((e) => e.id)),
    onClosed: () {
      if (mounted) setState(() => _closing.removeWhere((id, _) => items.any((e) => e.id == id)));
    },
    child: child,
  );
}

class _Place extends StatefulWidget {
  const _Place({
    super.key,
    required this.opening,
    required this.closing,
    required this.onOpened,
    required this.onClosed,
    required this.child,
  });

  final bool opening;
  final bool closing;
  final VoidCallback onOpened;
  final VoidCallback onClosed;
  final Widget child;

  @override
  State<_Place> createState() => _PlaceState();
}

class _PlaceState extends State<_Place> with SingleTickerProviderStateMixin {
  late final AnimationController _ctl;
  late final Animation<double> _open;

  @override
  void initState() {
    super.initState();
    _ctl =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 320),
          reverseDuration: const Duration(milliseconds: 200),
          value: widget.opening ? 0 : 1,
        )..addStatusListener((s) {
          if (s == AnimationStatus.completed) widget.onOpened();
          if (s == AnimationStatus.dismissed && widget.closing) widget.onClosed();
        });
    _open = CurvedAnimation(parent: _ctl, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
    if (widget.closing) {
      _ctl.reverse();
    } else if (widget.opening) {
      _ctl.forward();
    }
  }

  @override
  void didUpdateWidget(_Place old) {
    super.didUpdateWidget(old);
    if (widget.closing == old.closing) return;
    widget.closing ? _ctl.reverse() : _ctl.forward();
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  // The same widgets at rest and moving, so a tile keeps its state (an open
  // swipe) as it closes. At rest nothing is clipped and no layer is made.
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _open,
    builder: (context, child) => ClipRect(
      clipBehavior: _open.value == 1 ? Clip.none : Clip.hardEdge,
      child: Align(alignment: Alignment.topCenter, heightFactor: _open.value, child: child),
    ),
    child: FadeTransition(
      opacity: _open,
      child: IgnorePointer(
        ignoring: widget.closing,
        child: ExcludeSemantics(excluding: widget.closing, child: widget.child),
      ),
    ),
  );
}
