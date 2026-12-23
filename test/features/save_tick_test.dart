import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenden/shared/widgets/step_frame.dart';
import 'package:lenden/core/theme/app_theme.dart';

void main() {
  /// A page with a form on top whose Save is [button].
  Future<void> open(WidgetTester t, Widget Function(BuildContext) button, {bool still = false}) async {
    await t.pumpWidget(
      MaterialApp(
        theme: buildLdTheme(Brightness.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: still),
          child: child!,
        ),
        home: const Scaffold(body: Text('below')),
      ),
    );
    final nav = t.state<NavigatorState>(find.byType(Navigator));
    nav.push(
      MaterialPageRoute<void>(
        builder: (context) => Scaffold(
          body: Column(
            children: <Widget>[
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
              button(context),
            ],
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  for (final top in <bool>[true, false]) {
    final name = top ? 'top bar Save' : 'big Save';
    Widget Function(BuildContext) saver() {
      var busy = false, done = false;
      return (page) => StatefulBuilder(
        builder: (context, set) {
          Future<void> save() async {
            set(() => busy = true);
            await Future<void>.delayed(const Duration(milliseconds: 100));
            set(() => done = true);
          }

          void close() => Navigator.pop(page);
          return top
              ? SaveAction(onPressed: save, busy: busy, done: done, onDone: close)
              : PrimaryButton(label: 'Save', onPressed: save, busy: busy, done: done, onDone: close);
        },
      );
    }

    testWidgets('$name: spinner, tick, then the form closes', (t) async {
      await open(t, saver());
      await t.tap(find.text('Save'));
      await t.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await t.pump(const Duration(milliseconds: 110));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      expect(find.text('Close'), findsOneWidget);
      await t.pumpAndSettle();
      expect(find.text('Close'), findsNothing);
      expect(find.text('below'), findsOneWidget);
    });

    testWidgets('$name: closed by hand during the tick, the page below stays', (t) async {
      await open(t, saver());
      await t.tap(find.text('Save'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 110));
      await t.pump(const Duration(milliseconds: 400));
      await t.tap(find.text('Close'));
      await t.pumpAndSettle();
      expect(find.text('below'), findsOneWidget);
    });

    testWidgets('$name: at once with Remove animations', (t) async {
      await open(t, saver(), still: true);
      await t.tap(find.text('Save'));
      await t.pump(const Duration(milliseconds: 110));
      await t.pumpAndSettle();
      expect(find.text('Close'), findsNothing);
      expect(find.text('below'), findsOneWidget);
    });
  }
}
