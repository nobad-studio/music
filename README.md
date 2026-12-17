# NOBAD Music

## Get started

- Open **Home** for quick plays and recommendations. Use **Search** for local tracks and an optional Apple Music catalog lookup. Select a provider from the track menu to listen in its official client.
- Open **Your Library** to create, edit, import and export local playlists. Playing from a playlist currently starts its first available local track; it does not replace the playback queue.
- Add your files in **Studio** for local playback, EQ, speed control, queue planning, crossfades and lyrics. Tap the persistent track title to open Now Playing or use the queue control to see what plays next. NOBAD Music displays embedded or folder art and a waveform when track analysis provides peak data.
- Use **Import history** for Spotify, YouTube Takeout or browser exports. Like tracks and use **Smart dig** to find more based on your activity.
- Open **Connections** for optional providers. See [the complete connection guide](docs/Connections.md) for sign-in, API keys and setup instructions.

NOBAD Music saves credentials with Windows DPAPI or Android Keystore. Local history, library metadata and feedback live in the device database. Lookups, model requests and gateway sync use the services you choose. Read the [project structure](docs/Project-structure.md) and [player UX contract](docs/Player-UX-contract.md) for the source layout and interface plan.

Official wordmarks, icons and their original sources are in the [NOBAD brand folder](assets/brand/).

## Install on your devices

Use [`dist/`](dist/) for local test builds. Git tracks the source and setup guide only; the builds are generated separately.

- **Windows** — Extract the Windows ZIP and open **NOBAD Music.exe** from the extracted folder.
- **Android** — Open the ARM64 debug APK on the phone and follow its installer, or use `adb install -r NOBAD-Music-Android-ARM64-debug.apk` with an authorized device. In **Studio → Files**, choose an audio file and start playback. Check the notification, lock-screen controls and headset controls while audio plays. To add the Now Playing widget, open the phone launcher's widget picker and look for **NOBAD Music**.

The Android package is a personal debug build. The [connection guide](docs/Connections.md) covers provider access for each device.

## Optional Windows gateway

Python 3.11, Flask and NumPy are required. Install with python -m pip install -r gateway/requirements.txt if absent. FFmpeg and ffprobe on PATH are needed for audio analysis. The core app runs without Python.

1. In gateway, run Pair Windows.cmd once. Copy the resulting random token into the key dialog. Generating another token with the same device name revokes its predecessor.
2. Run Start Gateway.cmd. The default endpoint is http://127.0.0.1:8781 and the media root is your Windows Music folder. Set AURA_MEDIA before starting to use a different folder. The server stores token digests and its event database under ~/.aura. It does not start on boot.
3. **Sync** sends listening events, ratings and named-playlist edits. Choose **Sync library** to also copy owned audio files and cached lyrics. API keys stay on their original device. **Send queue** and **Resume** transfer song identities and position. Sync the library first so matching local files are available.
4. For a second device use python server.py pair phone and a trusted authenticated HTTPS tunnel to loopback. Configure its origin in Sources. Never expose Flask directly to the internet. Revoke with python server.py revoke phone.
5. For a job, start the song in Studio then select Analyze, Transcribe or Stems in Sources. The gateway requires the same filename directly inside its media root. Stay on the page for progress. Jobs run one at a time. Analysis produces a .aura.json sidecar with an estimated BPM, Camelot key, energy, grid and normalized 76-value acoustic vector. Estimates need listening checks. The optional transcription job requires faster-whisper with its base weights already cached locally and writes an enhanced LRC if absent. Stems needs Demucs with compatible PyTorch and model weights. These tools may require extra downloads and several GB of storage. Stem outputs stay on the gateway.
6. Extra jobs are optional. CLAP requires torch, transformers and an already cached compatible CLAP model. Set AURA_CLAP to a local model path or use the default laion/clap-htsat-unfused. Align looks for a matching plain .txt file beside the audio. It maps transcript timestamps to those words and rejects low coverage. Translate uses the English translation task of the local multilingual Whisper model. Set AURA_WHISPER to an existing local faster-whisper model directory if needed. Romanize requires text-unidecode and an existing .lrc. Its generic transliteration can misread language-specific pronunciations. Preview results before replacing the cached lyrics. Text and analysis results are returned to the requesting device via the personal gateway.
7. Standalone CPU tools run with python gateway/audio.py analyze "song.wav" or python gateway/audio.py mix "first.wav" "second.wav" "new.wav". The experimental offline mix renders stereo WAV using estimated beat grid, pitch-preserving tempo adjustment, crossfade and bass exchange. It can shift pitch. Each input is limited to its first 15 minutes. The output must be a new file. Test on copies.

## Learning and limits

Immediate scores combine artist and tag affinity, recency, diversity, feedback and exploration. Two negative ratings suppress an artist. The adaptive layer fits two logistic scorers with different learning and forgetting rates. It trains on the first 80% of up to 5,000 chronological outcomes. It compares mean squared probability error on the remaining 20%. A switch needs ten held-out observations and an improvement above 0.005. Evaluation runs at launch when due and approximately daily while open, or manually. Rollback restores a prior saved scorer. Weekly playback success is plays reaching 30 measured seconds divided by those plays plus early switches. Unresolved starts are excluded. This is separate from the model error metric. External players cannot report outcomes.

The [feature audit](docs/Feature-audit.md) tracks implemented behavior and gaps. The Windows build provides system media controls, a tray action and optional global shortcuts. Flutter uses translucent surfaces and refraction on real album artwork where supported. Android includes a foreground audio service, media browsing and a Now Playing widget. System behavior still needs device testing. Optional provider accounts and model files are configured by the user.

## Developer checks

Use the Flutter stable SDK with Dart 3.14 or newer. Run flutter pub get, flutter analyze lib test, flutter test and python gateway/test_gateway.py. Windows needs the C++ desktop toolchain, a Windows SDK and plugin link support. Build with flutter build windows --release -t lib/main.dart. Android needs a compatible JDK, base Android SDKs 35 and 36, build tools 36.0.0, NDK 28.2.13676358, CMake 3.10.2.4988404 and 3.22.1, and accepted SDK licenses. Use `flutter build apk --debug --target-platform android-arm64` for the ARM64 debug build. On Windows, if Flutter packages are cached on a separate drive and Kotlin reports different roots, set `kotlin.incremental=false` in your local Gradle properties. The source uses development identifiers. A release for distribution needs signing and license review. The Windows package is an unsigned personal build. Android hardware behavior requires an authorized device.

## Current feature status

See [the feature audit](docs/Feature-audit.md) for scope, remaining work, and verification steps. In Studio, start a local track with another track queued, then choose Render mix from Sources to create a stereo WAV on the personal gateway. Sources also supports local account evidence imports. Use Check local library in Library to identify missing files and possible duplicates.
