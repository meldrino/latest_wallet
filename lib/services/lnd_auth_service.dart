// lib/services/lnd_auth_service.dart
//
// Handles biometric authentication and JWT token management for the LND proxy.
// The JWT is obtained from meldrino.com/lnd-api/token after biometric passes.
// The token is stored in flutter_secure_storage and reused until it expires.
// Token lifetime is 24 hours.

import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

class LndAuthService {
  static const String _baseUrl = 'https://meldrino.com/lnd-api';
  static const String _jwtSecret = 'd24d71cf565a82fd026488be84a42b7d6565838553d5fd0a37693ddbb741a003';
  static const String _tokenKey = 'lnd_jwt_token';
  static const String _tokenExpKey = 'lnd_jwt_exp';

  static const FlutterSecureStorage _storage = FlutterSecureStorage();
  static final LocalAuthentication _auth = LocalAuthentication();

  // Cached token for this session
  static String? _cachedToken;
  static int? _cachedExp;

  /// Returns true if a valid (non-expired) token is already stored.
  static Future<bool> isAuthenticated() async {
    final token = await _storage.read(key: _tokenKey);
    final expStr = await _storage.read(key: _tokenExpKey);
    if (token == null || expStr == null) return false;
    final exp = int.tryParse(expStr) ?? 0;
    final nowSecs = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    // Consider expired 5 minutes early to avoid edge cases
    return nowSecs < exp - 300;
  }

  /// Returns the current valid JWT token, or null if not authenticated.
  static Future<String?> getToken() async {
    // Use cached token if still valid
    if (_cachedToken != null && _cachedExp != null) {
      final nowSecs = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      if (nowSecs < _cachedExp! - 300) return _cachedToken;
    }

    // Try stored token
    final token = await _storage.read(key: _tokenKey);
    final expStr = await _storage.read(key: _tokenExpKey);
    if (token != null && expStr != null) {
      final exp = int.tryParse(expStr) ?? 0;
      final nowSecs = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      if (nowSecs < exp - 300) {
        _cachedToken = token;
        _cachedExp = exp;
        return token;
      }
    }

    return null;
  }

  /// Triggers biometric authentication, then fetches a JWT from the LND proxy.
  /// Returns true if authentication succeeded and a token was obtained.
  /// Returns false if biometric failed or the server rejected the request.
  static Future<bool> authenticate() async {
    // Check if we already have a valid token
    final existing = await getToken();
    if (existing != null) return true;

    // Check device supports biometrics
    final deviceSupported = await _auth.isDeviceSupported();
    final canCheckBiometrics = await _auth.canCheckBiometrics;

    bool biometricPassed = false;

    if (deviceSupported && canCheckBiometrics) {
      try {
        biometricPassed = await _auth.authenticate(
          localizedReason: 'Authenticate to access your Lightning wallet',
          options: const AuthenticationOptions(biometricOnly: false),
        );
      } catch (e) {
        debugPrint('Biometric auth error: $e');
        biometricPassed = false;
      }
    } else {
      // No biometrics available — fall through without auth
      // This should not happen on Pixel 8 but handle gracefully
      debugPrint('Biometrics not available on this device');
      biometricPassed = false;
    }

    if (!biometricPassed) return false;

    // Fetch JWT from lnd_api.py
    try {
      final response = await http.post(
        Uri.parse('$_baseUrl/token'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'secret': _jwtSecret}),
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode != 200) {
        debugPrint('LND token request failed: ${response.statusCode}');
        return false;
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final token = data['token'] as String?;
      if (token == null || token.isEmpty) return false;

      // Decode JWT payload to get expiry (middle segment, base64)
      final parts = token.split('.');
      if (parts.length != 3) return false;
      // Add padding if needed
      String payload = parts[1];
      while (payload.length % 4 != 0) payload += '=';
      final decoded = jsonDecode(utf8.decode(base64Decode(payload))) as Map<String, dynamic>;
      final exp = decoded['exp'] as int? ?? 0;

      // Store token and expiry
      await _storage.write(key: _tokenKey, value: token);
      await _storage.write(key: _tokenExpKey, value: exp.toString());
      _cachedToken = token;
      _cachedExp = exp;

      debugPrint('LND JWT obtained, expires at $exp');
      return true;
    } catch (e) {
      debugPrint('LND token fetch error: $e');
      return false;
    }
  }

  /// Clears the stored token. Call this if a 401 is received from the proxy.
  static Future<void> clearToken() async {
    await _storage.delete(key: _tokenKey);
    await _storage.delete(key: _tokenExpKey);
    _cachedToken = null;
    _cachedExp = null;
  }

  /// Returns auth headers for LND proxy calls.
  /// Returns null if no valid token is available.
  static Future<Map<String, String>?> getAuthHeaders() async {
    final token = await getToken();
    if (token == null) return null;
    return {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
    };
  }
}
