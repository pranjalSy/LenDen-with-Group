import 'dart:async';

import 'package:flutter/material.dart';

/// Holds the tabs; only [index] is on screen, the others keep their state.
///
/// Each entry of [prepare] is a tab that is built behind Home that long after
/// the app opens (its screen then grows bit by bit, see GrowInParts). Any
/// other tab, and one opened sooner, is built when it is first opened. So the
/// frame that opens the app builds Home alone.
class TabStack extends StatefulWidget {
  const TabStack({super.key, required this.index, required this.prepare, required this.children});

  final int index;
  final Map<int, Duration> prepare;
  final List<Widget> children;

  @override
  State<TabStack> createState() => _TabStackState();
}

class _TabStackState extends State<TabStack> {
  late final Set<int> _built = <int>{widget.index};
  late final List<Timer> _timers;

  @override
  void initState() {
    super.initState();
    _timers = <Timer>[
      for (final MapEntry(key: tab, value: after) in widget.prepare.entries)
        Timer(after, () {
          if (!_built.contains(tab)) setState(() => _built.add(tab));
        }),
    ];
  }

  @override
  void didUpdateWidget(TabStack old) {
    super.didUpdateWidget(old);
    _built.add(widget.index);
  }

  @override
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IndexedStack(
    index: widget.index,
    children: <Widget>[
      for (var i = 0; i < widget.children.length; i++)
        Offstage(
          offstage: i != widget.index,
          child: TickerMode(
            enabled: i == widget.index,
            child: _built.contains(i) ? widget.children[i] : const SizedBox.shrink(),
          ),
        ),
    ],
  );
}
