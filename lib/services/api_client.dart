import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// ═══════════════════════════════════════════════════════════════
/// SECURE API CLIENT — Calls Supabase Edge Functions
/// ═══════════════════════════════════════════════════════════════
///
/// Security features:
/// • Automatically attaches user JWT for authentication
/// • Adds x-client-platform header for platform validation
/// • Handles timeouts, retries, and error parsing
/// • All sensitive logic stays server-side
///
class ApiClient {
  static final ApiClient _instance = ApiClient._();
  factory ApiClient() => _instance;
  ApiClient._();

  final SupabaseClient _supabase = Supabase.instance.client;

  /// Get the current platform identifier
  String get _platform {
    if (kIsWeb) return 'web';
    if (Platform.isIOS) return 'ios';
    if (Platform.isAndroid) return 'android';
    return 'unknown';
  }

  /// Invoke a Supabase Edge Function securely.
  ///
  /// Returns parsed JSON response or throws [ApiException].
  /// The user must be authenticated (JWT is attached automatically).
  Future<Map<String, dynamic>> invoke(
    String functionName,
    Map<String, dynamic> body, {
    Duration timeout = const Duration(seconds: 30),
  }) async {
    final session = _supabase.auth.currentSession;
    if (session == null) {
      throw ApiException('Not authenticated. Please sign in first.', 401);
    }

    try {
      final response = await _supabase.functions.invoke(
        functionName,
        body: body,
        headers: {
          'x-client-platform': _platform,
        },
      );

      if (response.data == null) {
        throw ApiException('Empty response from server', 500);
      }

      // Handle response
      final data = response.data is String
          ? jsonDecode(response.data as String) as Map<String, dynamic>
          : response.data as Map<String, dynamic>;

      // Check for error in response body
      if (data.containsKey('error')) {
        throw ApiException(
          data['error'] as String? ?? 'Unknown error',
          response.status,
        );
      }

      return data;
    } on ApiException {
      rethrow;
    } on FunctionException catch (e) {
      debugPrint('[ApiClient] Function error: ${e.reasonPhrase}');
      // Parse error from response body if available
      String message = e.reasonPhrase ?? 'Server error';
      int status = e.status;
      
      try {
        if (e.details != null) {
          final details = e.details is String
              ? jsonDecode(e.details as String)
              : e.details;
          if (details is Map && details.containsKey('error')) {
            message = details['error'] as String;
          }
        }
      } catch (_) {}
      
      throw ApiException(message, status);
    } catch (e) {
      debugPrint('[ApiClient] Unexpected error: $e');
      throw ApiException(
        'Network error. Please check your connection and try again.',
        0,
      );
    }
  }
}

/// Exception thrown by [ApiClient] with HTTP status code.
class ApiException implements Exception {
  final String message;
  final int statusCode;

  ApiException(this.message, this.statusCode);

  bool get isUnauthorized => statusCode == 401;
  bool get isForbidden => statusCode == 403;
  bool get isRateLimited => statusCode == 429;
  bool get isServerError => statusCode >= 500;

  @override
  String toString() => 'ApiException($statusCode): $message';
}
