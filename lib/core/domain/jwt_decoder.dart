import 'dart:convert';

/// Parsed JWT claims for client-side session routing and expiry checks.
///
/// NOTE: Signature verification happens exclusively on the backend server;
/// these claims must never be treated as an authorization boundary.
class JwtClaims {
  const JwtClaims({
    required this.subject,
    required this.role,
    required this.phone,
    required this.name,
    this.expiresAt,
  });

  final String subject;
  final String role;
  final String phone;
  final String name;
  final DateTime? expiresAt;

  bool isExpiredAt(DateTime now) {
    final exp = expiresAt;
    if (exp == null) return false;
    return !now.isBefore(exp);
  }
}

class JwtDecoder {
  JwtDecoder._();

  /// Decodes the base64url JSON payload segment of a JWT, or returns `null`.
  static Map<String, dynamic>? decodePayload(String token) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return null;
      final normalized = base64Url.normalize(parts[1]);
      final decoded = jsonDecode(utf8.decode(base64Url.decode(normalized)));
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Parses typed [JwtClaims] from [token], or returns `null` if malformed.
  static JwtClaims? parseClaims(String token) {
    final payload = decodePayload(token);
    if (payload == null) return null;

    DateTime? expiresAt;
    final expRaw = payload['exp'];
    if (expRaw is num) {
      expiresAt = DateTime.fromMillisecondsSinceEpoch(
        expRaw.toInt() * 1000,
        isUtc: true,
      );
    } else if (expRaw is String) {
      final parsed = int.tryParse(expRaw.trim());
      if (parsed != null) {
        expiresAt = DateTime.fromMillisecondsSinceEpoch(
          parsed * 1000,
          isUtc: true,
        );
      }
    }

    return JwtClaims(
      subject: payload['sub']?.toString() ?? '',
      role: payload['role']?.toString() ?? '',
      phone: payload['phone']?.toString() ?? '',
      name: payload['name']?.toString() ?? '',
      expiresAt: expiresAt,
    );
  }
}
