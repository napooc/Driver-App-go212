import 'package:driver_app/core/domain/offer_expiry_controller.dart';
import 'package:driver_app/core/widgets/offer_countdown_builder.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<String> decisions;
  late Duration offset;
  OfferExpiryController? lastController;

  setUp(() {
    decisions = [];
    offset = Duration.zero;
    lastController = null;
  });

  Future<void> showOffer(
    WidgetTester t, {
    Map<String, dynamic> data = const {},
  }) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OfferCountdownBuilder(
            data: data,
            now: () => t.binding.clock.now().add(offset),
            onAccept: () => decisions.add('accept'),
            onReject: () => decisions.add('reject'),
            builder: (ctx, ctrl) {
              lastController = ctrl;
              return Column(
                children: [
                  Text('${ctrl.remainingSeconds}'),
                  TextButton(
                    onPressed: ctrl.accept,
                    child: const Text('Accepter'),
                  ),
                  TextButton(
                    onPressed: ctrl.reject,
                    child: const Text('Refuser'),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  for (final reduced in [false, true]) {
    testWidgets('30s countdown works with disableAnimations=$reduced',
        (t) async {
      t.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(disableAnimations: reduced);
      addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);

      await showOffer(t);
      expect(lastController!.remainingSeconds, 30);
      await t.pump(const Duration(milliseconds: 1500));
      expect(decisions, isEmpty);
      await t.pump(const Duration(milliseconds: 28499));
      expect(lastController!.remainingSeconds, 1);
      expect(decisions, isEmpty);
      await t.pump(const Duration(milliseconds: 1));
      expect(decisions, ['reject']);
      lastController!.accept();
      expect(decisions, ['reject']);
    });
  }

  testWidgets('accept before expiry wins once', (t) async {
    await showOffer(t);
    await t.pump(const Duration(milliseconds: 29999));
    await t.tap(find.text('Accepter'));
    lastController!.reject();
    await t.pump(const Duration(seconds: 2));
    expect(decisions, ['accept']);
  });

  testWidgets('manual reject cancels expiry and ignores second tap', (t) async {
    await showOffer(t);
    await t.tap(find.text('Refuser'));
    lastController!.reject();
    await t.pump(const Duration(seconds: 31));
    expect(decisions, ['reject']);
  });

  testWidgets('late tap after deadline cannot accept', (t) async {
    await showOffer(t);
    offset = const Duration(seconds: 30);
    lastController!.accept();
    expect(decisions, ['reject']);
  });

  testWidgets('lifecycle resume recomputes time and expires once', (t) async {
    await showOffer(t);
    final observer =
        t.state(find.byType(OfferCountdownBuilder)) as WidgetsBindingObserver;
    offset = const Duration(seconds: 12);
    observer.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await t.pump();
    expect(lastController!.remainingSeconds, 18);

    offset = const Duration(seconds: 31);
    observer.didChangeAppLifecycleState(AppLifecycleState.resumed);
    observer.didChangeAppLifecycleState(AppLifecycleState.resumed);
    expect(decisions, ['reject']);
  });

  testWidgets('ISO-8601 fractional second deadline overrides default',
      (t) async {
    final end =
        t.binding.clock.now().toUtc().add(const Duration(milliseconds: 4250));
    await showOffer(t, data: {'expiresAt': end.toIso8601String()});
    expect(lastController!.remainingSeconds, 5);
    await t.pump(const Duration(milliseconds: 4249));
    expect(decisions, isEmpty);
    await t.pump(const Duration(milliseconds: 1));
    expect(decisions, ['reject']);
  });

  testWidgets('pre-expired offer rejects immediately post-frame', (t) async {
    await showOffer(t, data: {
      'offer_expires_at':
          t.binding.clock.now().subtract(const Duration(seconds: 1)),
    });
    expect(decisions, ['reject']);
  });

  testWidgets('disposal cancels pending timer cleanly', (t) async {
    await showOffer(t);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 32));
    expect(decisions, isEmpty);
  });
}
