import 'package:flutter/foundation.dart';

/// Coordinates active mission offer modals across Socket.IO, HTTP polling, and
/// FCM so the driver never sees duplicate stacked offer sheets, never re-accepts
/// an already-accepted mission, and auto-closes GoEat offers claimed elsewhere.
class MissionOfferCoordinator extends ChangeNotifier {
  MissionOfferCoordinator._();
  static final MissionOfferCoordinator instance = MissionOfferCoordinator._();

  final Set<String> _shownGoWashIds = <String>{};
  final Set<String> _shownGoEatIds = <String>{};
  final Set<String> _acceptedGoWashIds = <String>{};
  final Set<String> _acceptedGoEatIds = <String>{};

  String? _activeOfferId;
  String? _activeOfferService;
  VoidCallback? _dismissActiveOffer;

  String? get activeOfferId => _activeOfferId;
  String? get activeOfferService => _activeOfferService;
  bool get hasActiveOffer => _activeOfferId != null;

  bool isOfferActive(String service, String id) =>
      _activeOfferService == service && _activeOfferId == id;

  bool isGoWashShown(String bookingId) => _shownGoWashIds.contains(bookingId);
  bool isGoEatShown(String orderId) => _shownGoEatIds.contains(orderId);

  bool isGoWashAccepted(String bookingId) =>
      _acceptedGoWashIds.contains(bookingId);
  bool isGoEatAccepted(String orderId) => _acceptedGoEatIds.contains(orderId);

  bool markGoWashShown(String bookingId) {
    if (bookingId.isEmpty) return false;
    return _shownGoWashIds.add(bookingId);
  }

  bool markGoEatShown(String orderId) {
    if (orderId.isEmpty) return false;
    return _shownGoEatIds.add(orderId);
  }

  void markGoWashAccepted(String bookingId) {
    if (bookingId.isEmpty) return;
    _acceptedGoWashIds.add(bookingId);
    _shownGoWashIds.add(bookingId);
  }

  void markGoEatAccepted(String orderId) {
    if (orderId.isEmpty) return;
    _acceptedGoEatIds.add(orderId);
    _shownGoEatIds.add(orderId);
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

  /// Dismisses whichever offer modal is currently open (used on logout/offline).
  void dismissActiveOffer() {
    final dismiss = _dismissActiveOffer;
    _activeOfferService = null;
    _activeOfferId = null;
    _dismissActiveOffer = null;
    if (dismiss != null) {
      notifyListeners();
      dismiss();
    }
  }

  /// Dismisses an open GoEat offer modal if another driver claimed [orderId].
  void dismissGoEatOfferIfActive(String orderId) {
    markGoEatShown(orderId);
    if (_activeOfferService == 'goeat' && _activeOfferId == orderId) {
      dismissActiveOffer();
    }
  }

  void clearAll() {
    _shownGoWashIds.clear();
    _shownGoEatIds.clear();
    _acceptedGoWashIds.clear();
    _acceptedGoEatIds.clear();
    _activeOfferService = null;
    _activeOfferId = null;
    _dismissActiveOffer = null;
    notifyListeners();
  }
}
