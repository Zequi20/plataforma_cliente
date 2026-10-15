import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../../core/config/app_env.dart';

/// Obtains Google ID tokens for `POST /auth/google`.
abstract interface class GoogleIdentityClient {
  /// Whether this build has the OAuth client IDs Google sign-in needs.
  bool get isConfigured;

  /// Opens the Google account picker. Returns null when the person closes it.
  Future<String?> requestIdToken();

  /// Forgets the selected account so the next sign-in shows the picker again.
  Future<void> signOut();

  /// Revokes the app's access to the Google account.
  Future<void> disconnect();
}

class GoogleIdentityException implements Exception {
  const GoogleIdentityException(this.description);

  final String description;

  @override
  String toString() => 'GoogleIdentityException: $description';
}

final googleIdentityClientProvider = Provider<GoogleIdentityClient>((ref) {
  return PluginGoogleIdentityClient(
    serverClientId: AppEnv.googleServerClientId,
    iosClientId: AppEnv.googleIosClientId,
  );
});

class PluginGoogleIdentityClient implements GoogleIdentityClient {
  PluginGoogleIdentityClient({
    required this.serverClientId,
    required this.iosClientId,
  });

  final String serverClientId;
  final String iosClientId;
  Future<void>? _initialization;

  GoogleSignIn get _googleSignIn => GoogleSignIn.instance;

  @override
  bool get isConfigured {
    if (kIsWeb || serverClientId.isEmpty) return false;
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => true,
      // Without the iOS client (and its URL scheme) the native SDK aborts.
      TargetPlatform.iOS => iosClientId.isNotEmpty,
      _ => false,
    };
  }

  @override
  Future<String?> requestIdToken() async {
    if (!isConfigured) {
      throw const GoogleIdentityException('Google sign-in is not configured.');
    }

    try {
      await _ensureInitialized();
      if (!_googleSignIn.supportsAuthenticate()) {
        throw const GoogleIdentityException(
          'authenticate() is not supported on this platform.',
        );
      }
      final account = await _googleSignIn.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        // Usually a missing serverClientId or a SHA-1 that does not match the
        // Android OAuth client.
        throw const GoogleIdentityException('Google returned no ID token.');
      }
      return idToken;
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) return null;
      throw GoogleIdentityException('${error.code.name}: ${error.description}');
    }
  }

  @override
  Future<void> signOut() async {
    if (!isConfigured) return;
    try {
      await _ensureInitialized();
      await _googleSignIn.signOut();
    } catch (error) {
      debugPrint('Google sign-out failed: ${error.runtimeType}');
    }
  }

  @override
  Future<void> disconnect() async {
    if (!isConfigured) return;
    try {
      await _ensureInitialized();
      await _googleSignIn.disconnect();
    } catch (error) {
      debugPrint('Google disconnect failed: ${error.runtimeType}');
    }
  }

  Future<void> _ensureInitialized() {
    final pending = _initialization;
    if (pending != null) return pending;

    final initialization = _googleSignIn.initialize(
      clientId: defaultTargetPlatform == TargetPlatform.iOS
          ? iosClientId
          : null,
      serverClientId: serverClientId,
    );
    _initialization = initialization;
    unawaited(
      initialization.then<void>(
        (_) {},
        // Allow a later attempt to initialize again if this one fails.
        onError: (Object _) => _initialization = null,
      ),
    );
    return initialization;
  }
}
