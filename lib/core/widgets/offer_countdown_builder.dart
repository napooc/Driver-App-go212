import 'package:driver_app/core/domain/offer_expiry_controller.dart';
import 'package:material_ui/material_ui.dart';

/// Thin presentation adapter connecting [OfferExpiryController] to Flutter's
/// widget lifecycle and app foreground-resume notifications.
///
/// Both temporary modals and future redesigned offer UIs wrap this widget.
class OfferCountdownBuilder extends StatefulWidget {
  const OfferCountdownBuilder({
    super.key,
    required this.data,
    required this.onAccept,
    required this.onReject,
    required this.builder,
    this.defaultDuration = const Duration(seconds: 30),
    this.now = DateTime.now,
  });

  final Map<String, dynamic> data;
  final VoidCallback onAccept;
  final VoidCallback onReject;
  final Widget Function(BuildContext context, OfferExpiryController controller)
      builder;
  final Duration defaultDuration;
  final DateTime Function() now;

  @override
  State<OfferCountdownBuilder> createState() => _OfferCountdownBuilderState();
}

class _OfferCountdownBuilderState extends State<OfferCountdownBuilder>
    with WidgetsBindingObserver {
  late final OfferExpiryController _controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = OfferExpiryController(
      data: widget.data,
      defaultDuration: widget.defaultDuration,
      now: widget.now,
      onAccept: () {
        if (!mounted || ModalRoute.of(context)?.isActive == false) return;
        widget.onAccept();
      },
      onReject: () {
        if (!mounted || ModalRoute.of(context)?.isActive == false) return;
        widget.onReject();
      },
    );

    if (_controller.isPreExpired) {
      // Navigation callbacks must run after the first frame completes.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _controller.reject();
      });
    } else {
      _controller.start();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _controller.syncNow();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _controller,
        builder: (ctx, _) => widget.builder(ctx, _controller),
      );
}
