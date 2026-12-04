import 'package:askmedi/pages/transitions.dart';
import 'package:askmedi/ui/backdrop.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _frame = Duration(milliseconds: 80);

Widget _backdrop({bool calm = false, bool tickers = true}) => MediaQuery(
  data: MediaQueryData(disableAnimations: calm),
  child: TickerMode(
    enabled: tickers,
    child: const Directionality(
      textDirection: TextDirection.ltr,
      child: LiquidBackdrop(child: SizedBox()),
    ),
  ),
);

double _phase(WidgetTester tester) =>
    (tester.state(find.byType(LiquidBackdrop)) as dynamic).phase as double;

void main() {
  testWidgets('drift moves forward over time', (tester) async {
    await tester.pumpWidget(_backdrop());
    final start = _phase(tester);
    await tester.pump(const Duration(seconds: 9));
    // 9 s of a 36 s loop is a quarter turn.
    expect(_phase(tester) - start, closeTo(0.25, 0.01));
  });

  testWidgets('idle backdrop does not ask for a frame every vsync', (tester) async {
    await tester.pumpWidget(_backdrop());
    await tester.pump(_frame);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('reduced motion holds the backdrop still', (tester) async {
    await tester.pumpWidget(_backdrop(calm: true));
    await tester.pump(const Duration(seconds: 5));
    expect(_phase(tester), 0.18);
  });

  testWidgets('a covered page stops drifting', (tester) async {
    await tester.pumpWidget(_backdrop(tickers: false));
    final start = _phase(tester);
    await tester.pump(const Duration(seconds: 5));
    expect(_phase(tester), start);
  });

  testWidgets('paused app holds the drift and resumes without a jump', (tester) async {
    await tester.pumpWidget(_backdrop());
    await tester.pump(const Duration(seconds: 2));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    final held = _phase(tester);
    await tester.pump(const Duration(seconds: 10));
    expect(_phase(tester), held);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(_frame);
    expect(_phase(tester), closeTo(held, 0.01));
  });

  testWidgets('a full page pushed over the chat stops the chat drifting', (tester) async {
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(navigatorKey: nav, home: const LiquidBackdrop(child: SizedBox())),
    );
    nav.currentState!.push(slideFromRight<void>(const SizedBox()));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1)); // transition done
    final home = find.byType(LiquidBackdrop, skipOffstage: false).first;
    double phase() => (tester.state(home) as dynamic).phase as double;
    final held = phase();
    await tester.pump(const Duration(seconds: 5));
    expect(phase(), held);
  });
}
