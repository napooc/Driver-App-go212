import 'package:driver_app/core/widgets/driver_ui.dart';
import 'package:driver_app/core/widgets/offer_countdown.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<String> decisions;
  late Duration offset;
  setUp(() {
    decisions = [];
    offset = Duration.zero;
  });

  Future<void> showOffer(WidgetTester t,
      {bool food = false, Map<String, dynamic> data = const {}}) async {
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: OfferCountdown(
      data: data,
      food: food,
      now: () => t.binding.clock.now().add(offset),
      accept: () => decisions.add('accept'),
      reject: () => decisions.add('reject'),
    ))));
  }

  MissionOffer offer(WidgetTester t) =>
      t.widget<MissionOffer>(find.byType(MissionOffer));

  for (final reduced in [false, true]) {
    testWidgets('30 seconds with disableAnimations=$reduced', (t) async {
      t.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(disableAnimations: reduced);
      addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await showOffer(t, food: reduced);
      expect(offer(t).remaining, 30);
      await t.pump(const Duration(milliseconds: 1500));
      expect(decisions, isEmpty);
      await t.pump(const Duration(milliseconds: 28499));
      expect(offer(t).remaining, 1);
      expect(decisions, isEmpty);
      await t.pump(const Duration(milliseconds: 1));
      expect(decisions, ['reject']);
      offer(t).accept();
      expect(decisions, ['reject']);
    });
  }

  testWidgets('accept just before expiry wins once', (t) async {
    await showOffer(t);
    await t.pump(const Duration(milliseconds: 29999));
    await t.tap(find.text('Accepter'));
    offer(t).reject();
    await t.pump(const Duration(seconds: 2));
    expect(decisions, ['accept']);
  });

  testWidgets('manual reject cancels expiry and ignores second tap', (t) async {
    await showOffer(t, food: true);
    await t.tap(find.text('Refuser'));
    offer(t).reject();
    await t.pump(const Duration(seconds: 31));
    expect(decisions, ['reject']);
  });

  testWidgets('late tap before timer wakeup cannot accept', (t) async {
    await showOffer(t);
    offset = const Duration(seconds: 30);
    offer(t).accept();
    expect(decisions, ['reject']);
  });

  testWidgets('resume recomputes time and expires once', (t) async {
    await showOffer(t);
    final observer =
        t.state(find.byType(OfferCountdown)) as WidgetsBindingObserver;
    offset = const Duration(seconds: 12);
    observer.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await t.pump();
    expect(offer(t).remaining, 18);
    offset = const Duration(seconds: 31);
    observer.didChangeAppLifecycleState(AppLifecycleState.resumed);
    observer.didChangeAppLifecycleState(AppLifecycleState.resumed);
    expect(decisions, ['reject']);
  });

  testWidgets('absolute timestamp with fractional second overrides default',
      (t) async {
    final end =
        t.binding.clock.now().toUtc().add(const Duration(milliseconds: 4250));
    await showOffer(t, data: {'expiresAt': end.toIso8601String()});
    expect(offer(t).remaining, 5);
    await t.pump(const Duration(milliseconds: 4249));
    expect(decisions, isEmpty);
    await t.pump(const Duration(milliseconds: 1));
    expect(decisions, ['reject']);
  });

  testWidgets('expired offer is rejected immediately', (t) async {
    await showOffer(t, data: {
      'offer_expires_at':
          t.binding.clock.now().subtract(const Duration(seconds: 1))
    });
    expect(decisions, ['reject']);
  });

  testWidgets('invalid deadline falls back to 30s and disposal cancels expiry',
      (t) async {
    await showOffer(t, data: {'expiresAt': 'invalid'});
    expect(offer(t).remaining, 30);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 32));
    expect(decisions, isEmpty);
  });
}
