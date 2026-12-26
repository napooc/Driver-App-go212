/// Outcome of attempting to restore a saved driver session on cold start.
enum SessionRestoreOutcome { authenticated, unauthenticated }

/// UI-agnostic authenticated driver identity.
class DriverProfile {
  const DriverProfile({
    required this.id,
    required this.name,
    required this.phone,
    this.email,
  });

  final String id;
  final String name;
  final String phone;
  final String? email;
}

/// Result of calling driver login.
class AuthLoginResult {
  const AuthLoginResult({
    required this.success,
    this.profile,
    this.errorMessage,
  });

  final bool success;
  final DriverProfile? profile;
  final String? errorMessage;
}
