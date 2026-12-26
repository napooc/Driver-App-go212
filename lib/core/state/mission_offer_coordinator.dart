import 'package:flutter/foundation.dart';

/// Coordinates active mission offer modals across Socket.IO, HTTP polling, and
/// FCM so the driver never sees duplicate stacked offer sheets and so an open
/// GoEat offer closes automatically when another driver claims the order.
class MissionOfferCoordinator extends ChangeNotifier {
  MissionOfferCoordinator._();
  static final MissionOfferCoordinator instance = MissionOfferCoordinator._();

  final Set<String> _shownGoWashIds = <String>{};
  final Set<String> _shownGoEatIds = <String>{};

  String? _activeOfferId;
  String? _activeOfferService;
  VoidCallback? _dismissActiveOffer;

  String? get activeOfferId => _activeOfferId;
  String? get activeOfferService => _activeOfferService;

  bool isGoWashShown(String bookingId) => _shownGoWashIds.contains(bookingId);
  bool isGoEatShown(String orderId) => _shownGoEatIds.contains(orderId);

  bool markGoWashShown(String bookingId) {
    if (bookingId.isEmpty) return false;
    return _shownGoWashIds.add(bookingId);
  }

  bool markGoEatShown(String orderId) {
    if (orderId.isEmpty) return false;
    return _shownGoEatIds.add(orderId);
  }

  void registerActiveOffer({
    required String service,
    required String id,
    required VoidCallback onDismiss,
  }) {
    _activeOfferService = service;
    _activeOfferId = id;
    _dismissActiveOffer = onDismiss;
    notifyListeners();
  }

  void clearActiveOffer(String id) {
    if (_activeOfferId == id) {
      _activeOfferService = null;
      _activeOfferId = null;
      _dismissActiveOffer = null;
      notifyListeners();
    }
  }

  /// Dismisses an open GoEat offer modal if another driver claimed [orderId].
  void dismissGoEatOfferIfActive(String orderId) {
    markGoEatShown(orderId);
    if (_activeOfferService == 'goeat' && _activeOfferId == orderId) {
      final dismiss = _dismissActiveOffer;
      _activeOfferService = null;
      _activeOfferId = null;
      _dismissActiveOffer = null;
      notifyListeners();
      dismiss?.call();
    }
  }

  void clearAll() {
    _shownGoWashIds.clear();
    _shownGoEatIds.clear();
    _activeOfferService = null;
    _activeOfferId = null;
    _dismissActiveOffer = null;
    notifyListeners();
  }
}
