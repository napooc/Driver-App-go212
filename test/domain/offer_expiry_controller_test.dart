import 'package:driver_app/core/domain/offer_expiry_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<String> decisions;
  late Duration offset;

  setUp(() {
    decisions = [];
    offset = Duration.zero;
  });

  OfferExpiryController makeController(
    WidgetTester t, {
    Map<String, dynamic> data = const {},
    Duration defaultDuration = const Duration(seconds: 30),
  }) =>
      OfferExpiryController(
        data: data,
        defaultDuration: defaultDuration,
        now: () => t.binding.clock.now().add(offset),
        onAccept: () => decisions.add('accept'),
        onReject: () => decisions.add('reject'),
      );

  testWidgets('default 30s countdown ticks on second boundaries and expires once',
      (t) async {
    final ctrl = makeController(t)..start();
    addTearDown(ctrl.dispose);

    expect(ctrl.remainingSeconds, 30);
    expect(ctrl.isUrgent, isFalse);
    await t.pump(const Duration(milliseconds: 1500));
    expect(ctrl.remainingSeconds, 29);
    expect(decisions, isEmpty);

    await t.pump(const Duration(milliseconds: 28499));
    expect(ctrl.remainingSeconds, 1);
    expect(ctrl.isUrgent, isTrue);
    expect(decisions, isEmpty);

    await t.pump(const Duration(milliseconds: 1));
    expect(decisions, ['reject']);
    ctrl.accept();
    expect(decisions, ['reject']);
  });

  testWidgets('accept just before deadline succeeds once and blocks reject',
      (t) async {
    final ctrl = makeController(t)..start();
    addTearDown(ctrl.dispose);

    await t.pump(const Duration(milliseconds: 29999));
    ctrl.accept();
    ctrl.reject();
    await t.pump(const Duration(seconds: 2));
    expect(decisions, ['accept']);
  });

  testWidgets('manual reject cancels timer and ignores repeated calls',
      (t) async {
    final ctrl = makeController(t)..start();
    addTearDown(ctrl.dispose);

    ctrl.reject();
    ctrl.reject();
    await t.pump(const Duration(seconds: 32));
    expect(decisions, ['reject']);
  });

  testWidgets('late accept after deadline routes to reject', (t) async {
    final ctrl = makeController(t)..start();
    addTearDown(ctrl.dispose);

    offset = const Duration(seconds: 30);
    ctrl.accept();
    expect(decisions, ['reject']);
  });

  testWidgets('syncNow recomputes remaining seconds after resume', (t) async {
    final ctrl = makeController(t)..start();
    addTearDown(ctrl.dispose);

    offset = const Duration(seconds: 12);
    ctrl.syncNow();
    expect(ctrl.remainingSeconds, 18);

    offset = const Duration(seconds: 31);
    ctrl.syncNow();
    ctrl.syncNow();
    expect(decisions, ['reject']);
  });

  testWidgets('parses ISO-8601 UTC/offset, 10/13-digit epoch, and DateTime',
      (t) async {
    final base = t.binding.clock.now().toUtc();

    final iso = base.add(const Duration(milliseconds: 4250));
    final isoCtrl = makeController(t, data: {'expiresAt': iso.toIso8601String()})
      ..start();
    addTearDown(isoCtrl.dispose);
    expect(isoCtrl.remainingSeconds, 5);
    await t.pump(const Duration(milliseconds: 4249));
    expect(decisions, isEmpty);
    await t.pump(const Duration(milliseconds: 1));
    expect(decisions, ['reject']);

    final epoch10 = (base.add(const Duration(seconds: 20)).millisecondsSinceEpoch ~/ 1000)
        .toString();
    expect(
      OfferExpiryController.parseServerDeadline({'offer_expires_at': epoch10}),
      isNotNull,
    );

    final epoch13 =
        base.add(const Duration(seconds: 20)).millisecondsSinceEpoch.toString();
    expect(
      OfferExpiryController.parseServerDeadline({'offerExpiresAt': epoch13}),
      isNotNull,
    );

    final dt = base.add(const Duration(seconds: 15));
    expect(
      OfferExpiryController.parseServerDeadline({'expires_at': dt}),
      dt,
    );
  });

  testWidgets('pre-expired deadline detected and invalid falls back to 30s',
      (t) async {
    final expiredCtrl = makeController(
      t,
      data: {
        'offer_expires_at':
            t.binding.clock.now().subtract(const Duration(seconds: 1)),
      },
    );
    addTearDown(expiredCtrl.dispose);
    expect(expiredCtrl.isPreExpired, isTrue);

    final fallbackCtrl = makeController(t, data: {'expiresAt': 'invalid'});
    addTearDown(fallbackCtrl.dispose);
    expect(fallbackCtrl.remainingSeconds, 30);
    expect(fallbackCtrl.isPreExpired, isFalse);
  });

  testWidgets('dispose cancels pending expiry timer', (t) async {
    final ctrl = makeController(t)..start();
    ctrl.dispose();
    await t.pump(const Duration(seconds: 35));
    expect(decisions, isEmpty);
  });
}
