import 'package:flutter_appauth/flutter_appauth.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Cognito authentication for the dedicated ORB Drive Municipal user pool.
///
/// The mobile app is a public OAuth client: no client secret is used.
/// Authorization Code + PKCE is handled by AppAuth.
class CognitoAuthService {
  CognitoAuthService({
    FlutterAppAuth? appAuth,
    FlutterSecureStorage? storage,
  })  : _appAuth = appAuth ?? const FlutterAppAuth(),
        _storage = storage ?? const FlutterSecureStorage();

  static const String region = 'ap-south-1';
  static const String userPoolId = 'ap-south-1_xz3xPN03D';
  static const String clientId = '3lqnhvsidm5q0l7isrgo5fk7di';
  static const String issuer =
      'https://cognito-idp.ap-south-1.amazonaws.com/ap-south-1_xz3xPN03D';
  static const String redirectUrl =
      'in.orbdrive.municipal.operator://callback';
  static const String logoutRedirectUrl =
      'in.orbdrive.municipal.operator://signout';
  static const List<String> scopes = <String>['openid', 'email'];

  static const String _accessTokenKey = 'orb_muni_access_token';
  static const String _refreshTokenKey = 'orb_muni_refresh_token';
  static const String _idTokenKey = 'orb_muni_id_token';
  static const String _expiryKey = 'orb_muni_access_token_expiry';

  final FlutterAppAuth _appAuth;
  final FlutterSecureStorage _storage;

  Future<String?> get accessToken =>
      _storage.read(key: _accessTokenKey);

  Future<bool> get isSignedIn async {
    final token = await accessToken;
    return token != null && token.isNotEmpty;
  }

  Future<void> signIn() async {
    final result = await _appAuth.authorizeAndExchangeCode(
      AuthorizationTokenRequest(
        clientId,
        redirectUrl,
        issuer: issuer,
        scopes: scopes,
        promptValues: const <String>['login'],
      ),
    );

    final access = result?.accessToken;
    if (access == null || access.isEmpty) {
      throw const CognitoAuthException(
        'Cognito did not return an access token.',
      );
    }

    await _storage.write(key: _accessTokenKey, value: access);
    await _storage.write(
      key: _refreshTokenKey,
      value: result?.refreshToken,
    );
    await _storage.write(key: _idTokenKey, value: result?.idToken);
    final expiry = result?.accessTokenExpirationDateTime;
    if (expiry != null) {
      await _storage.write(
        key: _expiryKey,
        value: expiry.toUtc().toIso8601String(),
      );
    } else {
      await _storage.delete(key: _expiryKey);
    }
  }

  Future<String> requireAccessToken() async {
    final current = await _storage.read(key: _accessTokenKey);
    if (current == null || current.isEmpty) {
      throw const CognitoAuthException('Please sign in.');
    }

    final expiryText = await _storage.read(key: _expiryKey);
    final expiry = expiryText == null ? null : DateTime.tryParse(expiryText);
    if (expiry != null &&
        DateTime.now().toUtc().isAfter(
          expiry.toUtc().subtract(const Duration(minutes: 1)),
        )) {
      return _refreshAccessToken();
    }
    return current;
  }

  Future<String> _refreshAccessToken() async {
    final refresh = await _storage.read(key: _refreshTokenKey);
    if (refresh == null || refresh.isEmpty) {
      await signOut();
      throw const CognitoAuthException(
        'Your session expired. Please sign in again.',
      );
    }

    try {
      final result = await _appAuth.token(
        TokenRequest(
          clientId,
          redirectUrl,
          issuer: issuer,
          refreshToken: refresh,
          scopes: scopes,
        ),
      );
      final access = result?.accessToken;
      if (access == null || access.isEmpty) {
        throw const CognitoAuthException(
          'Cognito did not return a refreshed access token.',
        );
      }
      await _storage.write(key: _accessTokenKey, value: access);
      if (result?.refreshToken != null) {
        await _storage.write(
          key: _refreshTokenKey,
          value: result!.refreshToken,
        );
      }
      if (result?.idToken != null) {
        await _storage.write(key: _idTokenKey, value: result!.idToken);
      }
      final expiry = result?.accessTokenExpirationDateTime;
      if (expiry != null) {
        await _storage.write(
          key: _expiryKey,
          value: expiry.toUtc().toIso8601String(),
        );
      }
      return access;
    } catch (_) {
      await signOut();
      throw const CognitoAuthException(
        'Your session expired. Please sign in again.',
      );
    }
  }

  Future<void> signOut() async {
    // Revoke the local session first. The app does not rely on a browser
    // logout redirect for local token removal.
    await _storage.delete(key: _accessTokenKey);
    await _storage.delete(key: _refreshTokenKey);
    await _storage.delete(key: _idTokenKey);
    await _storage.delete(key: _expiryKey);
  }
}

class CognitoAuthException implements Exception {
  const CognitoAuthException(this.message);
  final String message;

  @override
  String toString() => message;
}
