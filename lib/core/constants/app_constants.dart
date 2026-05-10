/// Application-wide constants
class AppConstants {
  AppConstants._();

  static const String appName = 'GO212 Driver';
  static const String appVersion = '1.0.0';

  // ── Mission Types ─────────────────────────────────────────
  static const String missionGoRide = 'GoRide';
  static const String missionLivraison = 'Livraison';
  static const String missionRecuperation = 'Récupération';

  // ── Mission Status ────────────────────────────────────────
  static const String statusPending = 'En attente';
  static const String statusActive = 'En cours';
  static const String statusCompleted = 'Terminée';
  static const String statusRefused = 'Refusée';

  // ── Delivery Steps ────────────────────────────────────────
  static const String stepAccepted = 'Acceptée';
  static const String stepEnRoute = 'En route';
  static const String stepArrived = 'Arrivé';
  static const String stepDelivered = 'Livré';

  // ── Quick Replies (Chat) ──────────────────────────────────
  static const List<String> quickReplies = [
    "J'arrive dans 5 min",
    "Je suis en route",
    "Je suis devant la porte",
    "Pouvez-vous descendre ?",
    "J'ai un petit retard",
    "Bien reçu, merci !",
  ];

  // ── Currency ──────────────────────────────────────────────
  static const String currency = 'DH';
}
