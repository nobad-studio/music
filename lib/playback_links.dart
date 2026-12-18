final _spotifyTrack = RegExp(r'^[a-zA-Z0-9]{22}$');
final _youtubeVideo = RegExp(r'^[a-zA-Z0-9_-]{11}$');

Uri? spotifyTrackUrl(String input) {
  final uri = Uri.tryParse(input.trim());
  if (uri == null) return null;
  String? id;
  if (uri.scheme == 'spotify' && uri.path.startsWith('track:')) {
    id = uri.path.substring(6);
  } else if (uri.scheme == 'https' &&
      uri.host == 'open.spotify.com' &&
      uri.userInfo.isEmpty &&
      uri.pathSegments.length >= 2 &&
      uri.pathSegments[uri.pathSegments.length - 2] == 'track') {
    id = uri.pathSegments.last;
  }
  return id != null && _spotifyTrack.hasMatch(id)
      ? Uri.https('open.spotify.com', '/track/$id')
      : null;
}

Uri? youtubeWatchUrl(String input) {
  final value = input.trim();
  if (_youtubeVideo.hasMatch(value)) {
    return Uri.https('www.youtube.com', '/watch', {'v': value});
  }
  final uri = Uri.tryParse(value);
  if (uri == null || uri.scheme != 'https' || uri.userInfo.isNotEmpty) {
    return null;
  }
  final parts = uri.pathSegments;
  String? id;
  if (uri.host == 'youtu.be' && parts.length == 1) {
    id = parts.first;
  } else if (const {
    'youtube.com',
    'www.youtube.com',
    'm.youtube.com',
    'music.youtube.com',
  }.contains(uri.host)) {
    if (uri.path == '/watch') id = uri.queryParameters['v'];
    if (parts.length == 2 &&
        ['shorts', 'live', 'embed'].contains(parts.first)) {
      id = parts.last;
    }
  }
  return id != null && _youtubeVideo.hasMatch(id)
      ? Uri.https('www.youtube.com', '/watch', {'v': id})
      : null;
}

/// Music services whose song pages may be opened from the app.
const musicLinkHosts = {
  'open.spotify.com',
  'youtube.com',
  'www.youtube.com',
  'm.youtube.com',
  'music.youtube.com',
  'youtu.be',
  'music.apple.com',
  'soundcloud.com',
  'bandcamp.com',
  'audius.co',
  'deezer.com',
  'www.deezer.com',
  'tidal.com',
  'jiosaavn.com',
  'www.jiosaavn.com',
  'music.amazon.com',
  'audiomack.com',
  'boomplay.com',
};

/// Music news publishers shown in the News shelf.
const newsLinkHosts = {
  'www.billboard.com',
  'www.nme.com',
  'pitchfork.com',
  'www.rollingstone.com',
  // Artist biographies.
  'en.wikipedia.org',
};

/// Pages needed to set up a connection (API keys and sign-in).
const setupLinkHosts = {
  'console.cloud.google.com',
  'developer.spotify.com',
  'www.last.fm',
  'platform.openai.com',
  'myaccount.google.com',
  'listenbrainz.org',
};

/// Whether the app may hand [uri] to the browser. Only music, music news and
/// connection setup pages pass; anything else is refused.
bool allowedLink(Uri uri) {
  if (uri.scheme != 'https' || uri.userInfo.isNotEmpty) return false;
  final host = uri.host.toLowerCase();
  bool sub(Set<String> set) =>
      set.contains(host) || set.any((d) => host.endsWith('.$d'));
  return sub(musicLinkHosts) || sub(newsLinkHosts) || sub(setupLinkHosts);
}
