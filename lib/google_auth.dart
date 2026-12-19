import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:url_launcher/url_launcher.dart';

import 'agent.dart';
import 'brand.dart';

/// Read-only access to your YouTube likes, playlists and subscriptions.
const googleScope = 'https://www.googleapis.com/auth/youtube.readonly';

/// Google Desktop app clients accept any loopback port, so nothing has to
/// be registered as a redirect URI.
const googleLoopback = 'http://127.0.0.1';

String _random() {
  final rng = Random.secure();
  return base64Url
      .encode(List.generate(48, (_) => rng.nextInt(256)))
      .replaceAll('=', '');
}

/// Whether [id] looks like a Google OAuth client ID.
bool googleClientIdValid(String id) =>
    RegExp(r'^[\w-]+\.apps\.googleusercontent\.com$').hasMatch(id.trim());

Future<Data> _token(Map<String, String> fields) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final request = await client.postUrl(
      Uri.https('oauth2.googleapis.com', '/token'),
    );
    request.followRedirects = false;
    request.headers.contentType = ContentType(
      'application',
      'x-www-form-urlencoded',
    );
    request.write(Uri(queryParameters: fields).query);
    final response = await request.close().timeout(const Duration(seconds: 20));
    final body = await response
        .transform(utf8.decoder)
        .join()
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      String? reason;
      try {
        reason = (jsonDecode(body) as Map)['error']?.toString();
      } catch (_) {}
      throw StateError(
        'Google token request failed (HTTP ${response.statusCode}${reason == null ? '' : ', $reason'}).',
      );
    }
    return jsonDecode(body);
  } finally {
    client.close(force: true);
  }
}

/// Signs in with Google in the browser (PKCE, loopback redirect) and
/// returns the token response, including a refresh token.
Future<Data> authorizeGoogle(String clientId, String secret) async {
  if (!googleClientIdValid(clientId)) {
    throw const FormatException('Enter the Google OAuth Client ID.');
  }
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final redirect = '$googleLoopback:${server.port}/google/callback';
  final verifier = _random(), state = _random(), result = Completer<String>();
  final challenge = base64Url
      .encode(sha256.convert(ascii.encode(verifier)).bytes)
      .replaceAll('=', '');
  server.listen((request) async {
    final query = request.uri.queryParameters;
    final valid =
        request.method == 'GET' &&
        request.uri.path == '/google/callback' &&
        query['state'] == state &&
        !result.isCompleted;
    request.response.statusCode = valid ? 200 : 404;
    request.response.headers.contentType = ContentType.text;
    request.response.write(
      valid
          ? 'Return to $musicName to finish connecting YouTube.'
          : 'Callback unavailable.',
    );
    await request.response.close();
    if (valid && !result.isCompleted) result.complete(query['code'] ?? '');
  });
  try {
    final uri = Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
      'client_id': clientId.trim(),
      'response_type': 'code',
      'redirect_uri': redirect,
      'scope': googleScope,
      'state': state,
      'code_challenge_method': 'S256',
      'code_challenge': challenge,
      'access_type': 'offline',
      'prompt': 'consent',
    });
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      throw StateError('Could not open Google sign-in in the browser.');
    }
    final code = await result.future.timeout(const Duration(minutes: 3));
    if (code.isEmpty) {
      throw StateError('Google sign-in was canceled or denied.');
    }
    return await _token({
      'grant_type': 'authorization_code',
      'client_id': clientId.trim(),
      if (secret.trim().isNotEmpty) 'client_secret': secret.trim(),
      'redirect_uri': redirect,
      'code_verifier': verifier,
      'code': code,
    });
  } finally {
    await server.close(force: true);
  }
}

Future<Data> refreshGoogle(String clientId, String secret, String refresh) =>
    _token({
      'grant_type': 'refresh_token',
      'client_id': clientId,
      if (secret.isNotEmpty) 'client_secret': secret,
      'refresh_token': refresh,
    });

/// Revokes the sign-in at Google, so the app loses access everywhere.
Future<void> revokeGoogle(String token) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final request = await client.postUrl(
      Uri.https('oauth2.googleapis.com', '/revoke', {'token': token}),
    );
    request.headers.contentType = ContentType(
      'application',
      'x-www-form-urlencoded',
    );
    await (await request.close().timeout(const Duration(seconds: 15)))
        .drain<void>();
  } finally {
    client.close(force: true);
  }
}
