import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:url_launcher/url_launcher.dart';

import 'agent.dart';
import 'brand.dart';

const callbackUri = 'http://127.0.0.1:43892/spotify/callback';
String _random() {
  final rng = Random.secure();
  return base64Url
      .encode(List.generate(48, (_) => rng.nextInt(256)))
      .replaceAll('=', '');
}

Future<Data> _token(Map<String, String> fields) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final request = await client.postUrl(
      Uri.https('accounts.spotify.com', '/api/token'),
    );
    request.followRedirects = false;
    request.headers.contentType = ContentType(
      'application',
      'x-www-form-urlencoded',
    );
    request.write(Uri(queryParameters: fields).query);
    final response = await request.close().timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw StateError(
        'Spotify token request failed (HTTP ${response.statusCode}).',
      );
    }
    return jsonDecode(
      await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 15)),
    );
  } finally {
    client.close(force: true);
  }
}

Future<Data> authorizeSpotify(String clientId) async {
  if (!RegExp(r'^[0-9a-fA-F]{32}$').hasMatch(clientId)) {
    throw FormatException('Enter the Spotify app Client ID.');
  }
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 43892);
  final verifier = _random(), state = _random(), result = Completer<String>();
  final challenge = base64Url
      .encode(sha256.convert(ascii.encode(verifier)).bytes)
      .replaceAll('=', '');
  server.listen((request) async {
    final query = request.uri.queryParameters;
    final valid =
        request.method == 'GET' &&
        request.uri.path == '/spotify/callback' &&
        query['state'] == state &&
        !result.isCompleted;
    request.response.statusCode = valid ? 200 : 404;
    request.response.headers.contentType = ContentType.text;
    request.response.write(
      valid
          ? 'Return to $musicName to finish connecting Spotify.'
          : 'Callback unavailable.',
    );
    await request.response.close();
    if (valid && !result.isCompleted) result.complete(query['code'] ?? '');
  });
  try {
    final uri = Uri.https('accounts.spotify.com', '/authorize', {
      'client_id': clientId,
      'response_type': 'code',
      'redirect_uri': callbackUri,
      'scope': 'user-read-private user-top-read user-read-recently-played user-library-read',
      'state': state,
      'code_challenge_method': 'S256',
      'code_challenge': challenge,
    });
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      throw StateError('Could not open Spotify in the browser.');
    }
    final code = await result.future.timeout(const Duration(minutes: 2));
    if (code.isEmpty) {
      throw StateError('Spotify authorization was canceled or denied.');
    }
    return await _token({
      'grant_type': 'authorization_code',
      'client_id': clientId,
      'redirect_uri': callbackUri,
      'code_verifier': verifier,
      'code': code,
    });
  } finally {
    await server.close(force: true);
  }
}

Future<Data> refreshSpotify(String clientId, String refresh) => _token({
  'grant_type': 'refresh_token',
  'client_id': clientId,
  'refresh_token': refresh,
});
