import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis_auth/auth_io.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants.dart';

@immutable
class DriveAuthState {
  const DriveAuthState({
    this.isSignedIn = false,
    this.email,
    this.displayName,
    this.isConfigured = true,
    this.lastError,
  });

  final bool isSignedIn;
  final String? email;
  final String? displayName;
  final bool isConfigured;
  final String? lastError;

  DriveAuthState copyWith({
    bool? isSignedIn,
    String? email,
    bool clearEmail = false,
    String? displayName,
    bool clearDisplayName = false,
    bool? isConfigured,
    String? lastError,
    bool clearError = false,
  }) {
    return DriveAuthState(
      isSignedIn: isSignedIn ?? this.isSignedIn,
      email: clearEmail ? null : (email ?? this.email),
      displayName: clearDisplayName ? null : (displayName ?? this.displayName),
      isConfigured: isConfigured ?? this.isConfigured,
      lastError: clearError ? null : (lastError ?? this.lastError),
    );
  }
}

class _GoogleAuthHttpClient extends http.BaseClient {
  _GoogleAuthHttpClient(this._headers, [http.Client? inner])
      : _inner = inner ?? http.Client();

  final Map<String, String> _headers;
  final http.Client _inner;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers.addAll(_headers);
    return _inner.send(request);
  }

  @override
  void close() => _inner.close();
}

/// Platform-aware Google OAuth service strictly scoped to `drive.appdata`.
/// - Android: `google_sign_in`
/// - Windows/Desktop: custom PKCE loopback browser OAuth with timeout,
///   explicit cancellation, `/favicon.ico` filtering, and local app-support
///   token persistence (avoids requiring C++ ATL on Windows).
class DriveAuthService {
  DriveAuthService({
    String? windowsClientId,
    String? windowsClientSecret,
    Future<File> Function()? credentialsFileProvider,
  })  : _windowsClientId = windowsClientId ?? AppConstants.windowsClientId,
        _windowsClientSecret =
            windowsClientSecret ?? AppConstants.windowsClientSecret,
        _credentialsFileProvider = credentialsFileProvider;

  static const _windowsCredsFileName = 'google_drive_windows_token.json';
  static const _scopes = [AppConstants.driveAppDataScope];
  static const _signInTimeout = Duration(seconds: 90);
  static const _tokenExchangeTimeout = Duration(seconds: 20);
  static const _authEndpoint = 'https://accounts.google.com/o/oauth2/v2/auth';
  static const _tokenEndpoint = 'https://oauth2.googleapis.com/token';

  final String _windowsClientId;
  final String _windowsClientSecret;
  final Future<File> Function()? _credentialsFileProvider;

  GoogleSignIn? _googleSignIn;
  GoogleSignInAccount? _androidAccount;
  AutoRefreshingAuthClient? _desktopClient;
  DriveAuthState _state = const DriveAuthState();

  HttpServer? _activeLoopbackServer;
  Completer<Uri>? _activeCallbackCompleter;

  DriveAuthState get currentState => _state;

  bool get isDesktopPlatform =>
      !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

  bool get isWindowsConfigured =>
      _windowsClientId.trim().isNotEmpty && _windowsClientSecret.trim().isNotEmpty;

  GoogleSignIn _ensureGoogleSignIn() {
    return _googleSignIn ??= GoogleSignIn(scopes: _scopes);
  }

  ClientId get _desktopClientId =>
      ClientId(_windowsClientId.trim(), _windowsClientSecret.trim());

  Future<File> _getCredentialsFile() async {
    if (_credentialsFileProvider != null) {
      return _credentialsFileProvider();
    }
    final dir = await getApplicationSupportDirectory();
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return File(p.join(dir.path, _windowsCredsFileName));
  }

  /// Cancels an in-progress Windows loopback OAuth sign-in immediately.
  Future<void> cancelSignIn() async {
    final completer = _activeCallbackCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.completeError(StateError('Sign-in cancelled.'));
    }
    await _closeLoopbackServer();
  }

  Future<void> _closeLoopbackServer() async {
    final server = _activeLoopbackServer;
    _activeLoopbackServer = null;
    if (server != null) {
      try {
        await server.close(force: true);
      } catch (_) {
        // Ignore close errors.
      }
    }
  }

  Future<DriveAuthState> restoreSession() async {
    if (isDesktopPlatform) {
      if (!isWindowsConfigured) {
        _state = const DriveAuthState(
          isSignedIn: false,
          isConfigured: false,
          lastError:
              'Windows OAuth Client ID/Secret not configured. Rebuild with '
              '--dart-define-from-file=dart_defines.json.',
        );
        return _state;
      }
      try {
        final file = await _getCredentialsFile();
        if (!await file.exists()) {
          _state = const DriveAuthState(isSignedIn: false, isConfigured: true);
          return _state;
        }
        final raw = await file.readAsString();
        if (raw.trim().isEmpty) {
          _state = const DriveAuthState(isSignedIn: false, isConfigured: true);
          return _state;
        }
        final creds = _deserializeCredentials(raw);
        final baseClient = http.Client();
        final authClient = autoRefreshingClient(
          _desktopClientId,
          creds,
          baseClient,
        );
        authClient.credentialUpdates.listen((updated) {
          _persistDesktopCredentials(updated);
        });
        _desktopClient?.close();
        _desktopClient = authClient;
        _state = const DriveAuthState(
          isSignedIn: true,
          isConfigured: true,
          displayName: 'Google Drive Connected',
        );
        return _state;
      } catch (e) {
        _state = DriveAuthState(
          isSignedIn: false,
          isConfigured: true,
          lastError: 'Failed to restore Google session: $e',
        );
        return _state;
      }
    }

    // Android
    try {
      final signIn = _ensureGoogleSignIn();
      final account = await signIn.signInSilently().timeout(
            const Duration(seconds: 15),
            onTimeout: () => null,
          );
      _androidAccount = account;
      _state = DriveAuthState(
        isSignedIn: account != null,
        isConfigured: true,
        email: account?.email,
        displayName: account?.displayName ?? account?.email,
      );
      return _state;
    } catch (e) {
      _state = DriveAuthState(
        isSignedIn: false,
        isConfigured: true,
        lastError: 'Silent sign-in failed: $e',
      );
      return _state;
    }
  }

  Future<DriveAuthState> signIn() async {
    if (isDesktopPlatform) {
      return _signInWindowsLoopback();
    }

    // Android
    try {
      final signIn = _ensureGoogleSignIn();
      final account = await signIn.signIn();
      if (account == null) {
        _state = const DriveAuthState(
          isSignedIn: false,
          isConfigured: true,
          lastError: 'Sign-in cancelled.',
        );
        return _state;
      }
      _androidAccount = account;
      _state = DriveAuthState(
        isSignedIn: true,
        isConfigured: true,
        email: account.email,
        displayName: account.displayName ?? account.email,
      );
      return _state;
    } catch (e) {
      _state = DriveAuthState(
        isSignedIn: false,
        isConfigured: true,
        lastError: 'Android Google sign-in failed: $e',
      );
      return _state;
    }
  }

  Future<DriveAuthState> _signInWindowsLoopback() async {
    if (!isWindowsConfigured) {
      _state = const DriveAuthState(
        isSignedIn: false,
        isConfigured: false,
        lastError:
            'Missing Windows OAuth config. Rebuild with '
            '--dart-define-from-file=dart_defines.json.',
      );
      return _state;
    }

    // Clean up any stale previous attempt.
    await cancelSignIn();

    HttpServer? server;
    StreamSubscription<HttpRequest>? sub;
    try {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      _activeLoopbackServer = server;
      final redirectUri = 'http://127.0.0.1:${server.port}';

      final oauthState = _randomBase64Url(24);
      final codeVerifier = _randomBase64Url(48);
      final codeChallenge = base64UrlEncode(
        sha256.convert(ascii.encode(codeVerifier)).bytes,
      ).replaceAll('=', '');

      final authUri = Uri.parse(_authEndpoint).replace(
        queryParameters: {
          'client_id': _windowsClientId.trim(),
          'redirect_uri': redirectUri,
          'response_type': 'code',
          'scope': _scopes.join(' '),
          'access_type': 'offline',
          'prompt': 'consent',
          'state': oauthState,
          'code_challenge': codeChallenge,
          'code_challenge_method': 'S256',
        },
      );

      final callbackCompleter = Completer<Uri>();
      _activeCallbackCompleter = callbackCompleter;

      sub = server.listen((request) async {
        try {
          final path = request.uri.path;
          // Ignore browser favicon/preflight requests so they don't abort OAuth.
          if (path == '/favicon.ico') {
            request.response.statusCode = HttpStatus.notFound;
            await request.response.close();
            return;
          }

          final params = request.uri.queryParameters;
          if (!params.containsKey('code') && !params.containsKey('error')) {
            request.response
              ..statusCode = HttpStatus.ok
              ..headers.contentType = ContentType.html
              ..write(_htmlPage(
                'Waiting for Google Sign-In',
                'Please complete authorization in Google\'s window.',
                isError: false,
              ));
            await request.response.close();
            return;
          }

          final hasError = params.containsKey('error');
          final errorText = params['error_description'] ?? params['error'] ?? '';
          request.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.html
            ..write(
              hasError
                  ? _htmlPage(
                      'Sign-In Failed',
                      'Google returned: $errorText. You can close this tab and return to Wallet Local.',
                      isError: true,
                    )
                  : _htmlPage(
                      'Connected to Google Drive',
                      'Sign-in complete! You can close this tab and return to Wallet Local.',
                      isError: false,
                    ),
            );
          await request.response.close();

          if (!callbackCompleter.isCompleted) {
            callbackCompleter.complete(request.uri);
          }
        } catch (e) {
          if (!callbackCompleter.isCompleted) {
            callbackCompleter.completeError(e);
          }
        }
      });

      final launched = await launchUrl(
        authUri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        throw StateError('Could not open your web browser for Google sign-in.');
      }

      final callbackUri = await callbackCompleter.future.timeout(
        _signInTimeout,
        onTimeout: () => throw TimeoutException(
          'Sign-in timed out after ${_signInTimeout.inSeconds} seconds. '
          'If your browser showed "Error 403: access_denied", add your email '
          'under Google Cloud Console → Google Auth Platform → Audience → Test users.',
        ),
      );

      final params = callbackUri.queryParameters;
      final returnedError = params['error'];
      if (returnedError != null) {
        final detail = params['error_description'] ?? returnedError;
        if (returnedError == 'access_denied') {
          throw StateError(
            'Access denied ($detail). Make sure your Google email is added as a '
            'Test user in Google Cloud Console (Google Auth Platform → Audience → Test users).',
          );
        }
        throw StateError('Google sign-in error: $detail');
      }

      final returnedState = params['state'];
      if (returnedState != oauthState) {
        throw StateError('OAuth state mismatch. Please try signing in again.');
      }

      final code = params['code'];
      if (code == null || code.isEmpty) {
        throw StateError('Google did not return an authorization code.');
      }

      final tokenResponse = await http
          .post(
            Uri.parse(_tokenEndpoint),
            headers: {'Content-Type': 'application/x-www-form-urlencoded'},
            body: {
              'code': code,
              'client_id': _windowsClientId.trim(),
              'client_secret': _windowsClientSecret.trim(),
              'redirect_uri': redirectUri,
              'grant_type': 'authorization_code',
              'code_verifier': codeVerifier,
            },
          )
          .timeout(_tokenExchangeTimeout);

      if (tokenResponse.statusCode != 200) {
        throw StateError(
          'Token exchange failed (HTTP ${tokenResponse.statusCode}): ${tokenResponse.body}',
        );
      }

      final tokenJson = jsonDecode(tokenResponse.body) as Map<String, dynamic>;
      final accessTokenStr = tokenJson['access_token'] as String?;
      final expiresIn = (tokenJson['expires_in'] as num?)?.toInt() ?? 3600;
      final refreshToken = tokenJson['refresh_token'] as String?;
      final idToken = tokenJson['id_token'] as String?;
      final scopeStr = tokenJson['scope'] as String?;

      if (accessTokenStr == null || accessTokenStr.isEmpty) {
        throw StateError('Google token response was missing access_token.');
      }

      final accessToken = AccessToken(
        'Bearer',
        accessTokenStr,
        DateTime.now().toUtc().add(Duration(seconds: expiresIn)),
      );
      final grantedScopes = scopeStr != null && scopeStr.trim().isNotEmpty
          ? scopeStr.trim().split(RegExp(r'\s+'))
          : _scopes;

      final creds = AccessCredentials(
        accessToken,
        refreshToken,
        grantedScopes,
        idToken: idToken,
      );

      await _persistDesktopCredentials(creds);
      final authClient = autoRefreshingClient(
        _desktopClientId,
        creds,
        http.Client(),
      );
      authClient.credentialUpdates.listen((updated) {
        _persistDesktopCredentials(updated);
      });
      _desktopClient?.close();
      _desktopClient = authClient;

      _state = const DriveAuthState(
        isSignedIn: true,
        isConfigured: true,
        displayName: 'Google Drive Connected',
      );
      return _state;
    } on TimeoutException catch (e) {
      _state = DriveAuthState(
        isSignedIn: false,
        isConfigured: true,
        lastError: e.message ?? 'Sign-in timed out.',
      );
      return _state;
    } catch (e) {
      _state = DriveAuthState(
        isSignedIn: false,
        isConfigured: true,
        lastError: e.toString().replaceFirst('Bad state: ', ''),
      );
      return _state;
    } finally {
      _activeCallbackCompleter = null;
      await sub?.cancel();
      await _closeLoopbackServer();
    }
  }

  Future<DriveAuthState> signOut() async {
    await cancelSignIn();
    if (isDesktopPlatform) {
      _desktopClient?.close();
      _desktopClient = null;
      final file = await _getCredentialsFile();
      if (await file.exists()) {
        await file.delete();
      }
      _state = DriveAuthState(
        isSignedIn: false,
        isConfigured: isWindowsConfigured,
      );
      return _state;
    }

    try {
      await _ensureGoogleSignIn().signOut();
    } catch (_) {
      // Ignore sign-out errors and clear local session state.
    }
    _androidAccount = null;
    _state = const DriveAuthState(isSignedIn: false, isConfigured: true);
    return _state;
  }

  /// Returns an authenticated HTTP client for Drive API requests.
  /// Caller must close only when `shouldClose == true`.
  Future<({http.Client client, bool shouldClose})> getAuthenticatedClient() async {
    if (isDesktopPlatform) {
      final existing = _desktopClient;
      if (existing == null) {
        throw StateError('Not signed in to Google Drive.');
      }
      return (client: existing, shouldClose: false);
    }

    var account = _androidAccount;
    if (account == null) {
      account = await _ensureGoogleSignIn().signInSilently();
      _androidAccount = account;
    }
    if (account == null) {
      throw StateError('Not signed in to Google Drive.');
    }
    final headers = await account.authHeaders;
    return (client: _GoogleAuthHttpClient(headers), shouldClose: true);
  }

  Future<void> _persistDesktopCredentials(AccessCredentials creds) async {
    final map = <String, dynamic>{
      'accessToken': {
        'type': creds.accessToken.type,
        'data': creds.accessToken.data,
        'expiry': creds.accessToken.expiry.toUtc().toIso8601String(),
      },
      'refreshToken': creds.refreshToken,
      'scopes': creds.scopes,
      'idToken': creds.idToken,
    };
    final file = await _getCredentialsFile();
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(jsonEncode(map), flush: true);
    if (await file.exists()) {
      await file.delete();
    }
    await temp.rename(file.path);
  }

  AccessCredentials _deserializeCredentials(String raw) {
    final map = jsonDecode(raw) as Map<String, dynamic>;
    final tokenMap = map['accessToken'] as Map<String, dynamic>;
    final expiry = DateTime.parse(tokenMap['expiry'] as String).toUtc();
    final accessToken = AccessToken(
      tokenMap['type'] as String,
      tokenMap['data'] as String,
      expiry,
    );
    final scopes = (map['scopes'] as List<dynamic>).cast<String>();
    return AccessCredentials(
      accessToken,
      map['refreshToken'] as String?,
      scopes,
      idToken: map['idToken'] as String?,
    );
  }

  String _randomBase64Url(int byteLength) {
    final random = Random.secure();
    final bytes = List<int>.generate(byteLength, (_) => random.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  String _htmlPage(String title, String message, {required bool isError}) {
    final accent = isError ? '#DC2626' : '#0F766E';
    return '''
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <title>$title</title>
  <style>
    body { font-family: system-ui, -apple-system, sans-serif; display:flex; align-items:center; justify-content:center; min-height:100vh; margin:0; background:#f5f7f8; color:#111827; }
    .card { background:#fff; padding:32px 36px; border-radius:16px; max-width:460px; box-shadow:0 10px 30px rgba(0,0,0,0.08); text-align:center; border-top:4px solid $accent; }
    h1 { font-size:20px; margin:0 0 10px; color:$accent; }
    p { font-size:14px; line-height:1.5; margin:0; color:#4b5563; }
  </style>
</head>
<body>
  <div class="card">
    <h1>$title</h1>
    <p>$message</p>
  </div>
</body>
</html>
''';
  }

  void dispose() {
    _closeLoopbackServer();
    _desktopClient?.close();
    _desktopClient = null;
  }
}
