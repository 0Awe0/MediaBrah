# Feature status

Build success does not imply native runtime verification.

## Implemented in this batch

- The original MediaBrah mascot logo now appears on the home header, Android
  launcher (legacy and adaptive), Windows executable and Windows tray.
- Brand assets are generated from the design SVG with
  `tool/generate_brand_icons.py`; the original design stays untouched.
- Accessibility pass: every primary surface now has automated guards for
  control labels, 48 dp tap targets and WCAG AA text contrast in light, dark
  and AMOLED themes, including 2x text scaling. Accent fills choose a readable
  ink colour and quietly deepen only when needed; the muted brown used for
  small labels was darkened to clear 4.5:1 on the beige canvas.

## Missing or partial

| Area | Status and follow-up |
| --- | --- |
| Download qualities | Both platforms show reported resolutions, including 240p and 8K where available. Fixed choices cap the download. An Android emulator reported up to 4K for a live YouTube source and combined a 1080p fixture with AAC audio. End-to-end high-resolution downloads and playback still need device testing. |
| Song lyrics | The music player shows timestamped or plain lyrics from sidecars, embedded MP3 tags, or an optional LRCLIB lookup. Full audio downloads can save matching lyrics alongside the track for offline use. |
| Playlists from links | Playlist-only and video-plus-playlist links support entry selection and individual tasks. Empty/failed lookups expose retry; entries without usable links are rejected instead of silently queuing a whole playlist. |
| Audio downloads | Android fallback downloads video then extracts audio, using extra data. Native conversion still needs device testing. |
| Subtitles and trim | Windows supports embedding/SRT sidecars; Android fetches YouTube SRT sidecars and trims downloaded files with FFmpeg Kit. Android embedding is not implemented. Android cuts re-encode the selected section for accurate boundaries but consume the full stream first; caption timing is shifted to the clip. Playlist entries are not trimmed. Native fetching/trimming still needs device testing. |
| Wi-Fi-only | Uses platform connectivity reports and rechecks on resume. Active tasks stop and requeue on transport loss; manual pauses/cancellations are preserved. New sessions wait for old ones to stop. Transport availability does not guarantee Internet access; native network switching still needs device testing. |
| Background downloads | Foreground-service/tray support exists. Unfinished tasks persist and restore paused after restart with original URLs/options; resume is explicit. Partial-byte reuse depends on the engine (Android may restart the transfer). Downloads do not execute while the process is terminated. |
| Desktop layout | Wide shelf, cassette preview and an embedded Windows now-playing deck are implemented. Audio plays in the pane and hands off to the full player without restarting or double-playing. Video still opens the full player; the deck is not shown on Android tablets. |
| Music | A Now Playing bar on Android and Windows shows the current song, offers play/pause, and reopens the existing session. Android uses a native playback queue for background playback, auto-advance, shuffle, repeat and media skips. Windows System Media Transport Controls publish metadata and route media keys and seeks. The full player offers persistent 0.5x-2.0x speed presets and resumes audio from saved positions. Gapless transitions have not been verified, and crossfade is missing. Android EQ settings persist by band frequency; EQ and background playback still need device testing. |
| Playlists | Automatic first-four-item covers and custom PNG/JPEG/WebP covers are implemented. Custom images are copied into app storage; replacement/reset/delete clean up owned copies. Private tapes are omitted from playlist covers and views while the vault is locked. Native picker behavior still needs runtime verification. |
| Private vault | App-lock protected. Private tapes are hidden from shelves, search, downloads, history and playlist views, and relock when the app is backgrounded. Requires App lock to be enabled. Hiding is a UI/index feature: files and thumbnails remain unencrypted on disk. PIN/biometric unlock still needs interactive device testing. |
| Storage | Android can target app-specific folders on mounted SD cards or other removable storage. The folder choice persists and the library can rescan mounted cards. Android's system document picker for arbitrary download folders still needs integration, and removable storage needs a real-device check. |
| Local import | Library supports native multi-file selection on Android/Windows and copies external media into the configured download folder. MP3 imports, completed downloads and library rescans read embedded song tags and cover art. Now Playing shows artist and album and offers a Track details view. Android cover extraction and native picker behavior still need device testing. |
| Local conversion | Android audio uses FFmpeg Kit; Windows uses bundled FFmpeg. Both offer MP3/M4A/AAC/OPUS/WAV/FLAC. Android video conversion remains unavailable. Outputs are staged and use fresh filenames; native conversion still needs runtime verification. |
| Engine updates | Windows yt-dlp updates work; Android uses the bundled Dart YouTube library. |
| Accessibility | Automated widget checks cover labelled tap targets, 48 dp Android targets and WCAG AA text contrast on all five tabs in light/dark/AMOLED, at 2x text, plus the library (grid/list), mixtape shelf/detail and accent presets. Player focus is stable and seeking uses a keyboard/screen-reader slider. Reduce motion stops reel tickers and is also honored when requested by the OS. Native TalkBack/Narrator announcements and OS-level text scaling still need interactive verification. |
| Release | Android debug APK and [release signing for AAB/APK](android-release.md) are supported. Production signing requires the upload key. Windows Release builds produce an unsigned [portable ZIP or per-user installer](portable-windows.md) with runtime hashes and build provenance. Windows code signing and engine redistribution materials remain. |

## Runtime verification pending

- Android: real share intents, lock-screen/Bluetooth audio, conversion formats,
  subtitle fetching, trimming, notification lifecycle and transport changes. No
  device is connected; the available emulator cannot boot in this environment.
- Android/Windows: TalkBack/Narrator announcements and OS text-size overrides
  on real devices. Automated widget checks cover the in-app guidelines only.
- Windows: live clipboard/focus behavior, downloader integration and player
  flows remain pending. The media-control channel was verified against a real
  SMTC session (metadata, timeline, pause/play and seek); physical media keys
  and the visual flyout still need a manual check. Private-vault PIN and
  biometric unlock paths still need an interactive check; the filtering and
  relock behavior is covered by widget tests.
