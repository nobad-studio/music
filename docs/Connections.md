# Connect NOBAD Music to your music

Open **Connections** in the sidebar on Windows or choose **More → Connections** on a phone. Each credential has a setup button. Windows DPAPI or Android Keystore protects saved credentials on that device. Add keys directly in NOBAD Music.

| Connection | What NOBAD Music uses it for | Credential |
|---|---|---|
| Apple Music catalog | Search songs and artists, display catalog art, open tracks in Apple Music | None |
| Spotify | Verify your account and open music in Spotify | Windows browser sign-in with a Client ID, or a Spotify user access token |
| YouTube Data API v3 | Search public music videos from Sources | API key |
| Last.fm | Look up similar artists from a track's menu | API key |
| OpenAI | Interpret typed commands when Agent is set to Cloud | Project API key |
| Ollama | Interpret commands locally | Local Ollama service and model |
| Personal gateway | Sync local audio, lyrics, listening events, ratings and playlists, hand off a queue, and run audio jobs | Individual device token |
| LRCLIB | Look up lyrics in Studio using track metadata | None |

## Spotify

1. Sign into the [Spotify Developer Dashboard](https://developer.spotify.com/dashboard) and create a Web API app. Spotify's personal access tier requires Premium. When using another permitted account, add that account in the app's User Management section.
2. Add the exact redirect URI `http://127.0.0.1:43892/spotify/callback` and save the app. Copy its Client ID.
3. On Windows, open **Connections → Sign in with Spotify**, enter the Client ID, and complete consent in your default browser. Return to NOBAD Music once the browser confirms the callback. Keep NOBAD Music open during sign-in.
4. **Sources → Check Spotify** verifies the current user profile. NOBAD Music stores the session on the device and refreshes it when you check again. Remove the saved connection with **Disconnect Spotify on this device**. Revoke provider consent separately in your Spotify account settings if desired.

On Android, or if you already have a user OAuth token, save it under **Spotify access token**. Use a token authorized for your own profile with the `user-read-private` scope. Replace it after it expires. Keep app secrets in your own OAuth client. Spotify browser authorization uses PKCE. [Spotify redirect URI requirements](https://developer.spotify.com/personal/documentation/web-api/concepts/redirect_uri) · [Spotify PKCE authorization guide](https://developer.spotify.com/personal/documentation/web-api/tutorials/user-authorization-with-pkce)

For playback, choose **Play on Spotify** from a track menu or paste an exact Spotify track link under **Sources → Play a streaming link**. Imported tracks with a Spotify ID open their exact track. Playback runs in Spotify's app or web player according to your device and account. Link playback does not require a Spotify developer login in NOBAD Music. [Spotify Developer Policy](https://developer.spotify.com/policy)

## YouTube

1. Create or select a project in [Google Cloud Console](https://console.cloud.google.com/).
2. Enable [YouTube Data API v3](https://console.cloud.google.com/apis/library/youtube.googleapis.com).
3. Open **APIs & Services → Credentials → Create credentials → API key**. Edit the key and restrict its API access to YouTube Data API v3. Use application restrictions compatible with your native client.
4. Save the key under **YouTube Data API key**. Open **Sources → Search YouTube** and enter a title or artist.

Public video search uses quota. For past viewing activity, download YouTube history as JSON through Google Takeout and import the exported file in NOBAD Music. [YouTube Data API setup](https://developers.google.com/youtube/data/getting-started)

Choose a video from results or paste a video link under **Sources → Play a streaming link**. Video playback opens YouTube. YouTube links work without an API key, and browser search opens when catalog search is unavailable.

## Last.fm

Sign into Last.fm and [create an API account](https://www.last.fm/api/account/create). Copy the API key into **Last.fm API key** in NOBAD Music. Open a catalog track's menu, select **Similar artists**, and approve the lookup. NOBAD Music uses the related artist names to search Apple's catalog. [Similar artists API](https://www.last.fm/api/show/artist.getSimilar)

## OpenAI and Ollama

- For OpenAI, set up API billing or credits in your own API project, create a [project API key](https://platform.openai.com/api-keys), save it under **Cloud model API key**, and select **Cloud** in Agent. Ask NOBAD Music sends the typed command to OpenAI. [OpenAI API quickstart](https://platform.openai.com/docs/quickstart)
- For Ollama on Windows, install Ollama, run `ollama pull qwen2.5:7b`, and keep Ollama running at `http://127.0.0.1:11434`. Select **Ollama** in Agent. Select **Rules** for offline commands on either platform. [Ollama API compatibility](https://docs.ollama.com/api/openai-compatibility)

## Personal gateway

On the machine hosting your files, open the bundled **gateway** directory. Install its Python dependencies using `python -m pip install -r requirements.txt`. Run `python server.py pair windows` and save the returned token under **Personal gateway token**. Start the gateway using **Start Gateway.cmd** and use `http://127.0.0.1:8781` in **Sources → Personal gateway** on the same PC. For Android, create a separate token using `python server.py pair phone` and enter the HTTPS origin of your own authenticated tunnel. Pairing again with the same name replaces that device token.

1. Add the audio you own on either device under **Studio → Files**. On **Sources → Personal gateway**, choose **Sync library**. It copies files up to 128 MiB each, cached lyrics, ratings, playlists and the listening event log. The gateway stores checksum-verified files under its private `library-audio` directory. The receiving device stores a local playable copy. Credentials stay on each device.
2. Run **Sync library** on the other device and open Studio to see the imported tracks. With both devices paired, **Send queue** and **Resume** send queue identities and the current position using matching local audio.
3. Offline listening stays in the local database. Run sync again after reconnecting. Completed transfers are reused. Audio removal and automatic background synchronization are pending, and the gateway retains uploaded copies.

To mix local stems, separate your two tracks with Demucs or prepare equivalent WAV files. Use **Studio → Files → Track actions** to attach the outgoing vocal and incoming backing WAV. In **Studio → Sound controls**, turn on **Live stem transitions**, **Auto DJ** and a nonzero crossfade. On Windows, the player also recognizes Demucs output beside the original. The standard crossfade is used if a stem is unavailable. Provider audio plays in its own client and never enters the local mixer.

## Local files and history

Use **Add audio** in Studio for owned files. Use **Import history** for Spotify streaming history or YouTube Takeout JSON, and use the Chrome or Edge SQLite import in Sources for a selected history copy. NOBAD Music uses those imports and feedback to plan discovery. The catalog and streaming-service links open in the provider's player. Spotify access in this version is for identity verification.


## ListenBrainz and MusicBrainz

Use **Sources → Import from ListenBrainz** for a public profile. To identify a local recording, open **Studio → Files → Track actions → Match with MusicBrainz**. Both features use public lookup endpoints and require no key. [ListenBrainz API](https://listenbrainz.readthedocs.io/en/latest/users/api/core.html) · [MusicBrainz API](https://musicbrainz.org/doc/MusicBrainz_API)
