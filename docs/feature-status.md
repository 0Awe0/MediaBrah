# Feature status

Against `docs/design/Prompt.txt`, after the link-intake implementation.
Build success does not imply native runtime verification.

## Implemented in this batch

- Windows checks text on the clipboard at launch and when the app regains
  focus. New URLs appear in a dismissible banner with an Inspect link action.
- Android accepts `ACTION_SEND` / `text/plain` links, including cold launches
  and shares delivered to a running activity. Pending shares wait for the
  Flutter shell (after onboarding/unlock), then enter the same inspection flow.
- Multiple pending links are queued for inspection; duplicate pending URLs
  are collapsed. Sharing does not start a download automatically.

## Missing or partial

| Area | Status and follow-up |
| --- | --- |
| Download qualities | Presets exist; choices are not fully source-aware. Android video remains muxed MP4, usually around 360p. |
| Playlists from links | Playlist-only and video-plus-playlist links support entry selection and individual tasks. Empty/failed lookups expose retry; entries without usable links are rejected instead of silently queuing a whole playlist. |
| Audio downloads | Android fallback downloads video then extracts audio, using extra data. Native conversion still needs device testing. |
| Subtitles and trim | Windows embedding/SRT sidecars and trim flags exist. Android needs native implementations. |
| Wi-Fi-only | Uses platform connectivity reports and rechecks on resume. Active tasks stop and requeue on transport loss; manual pauses/cancellations are preserved. New sessions wait for old ones to stop. Transport availability does not guarantee Internet access; native network switching still needs device testing. |
| Background downloads | Foreground-service/tray support exists. Unfinished tasks persist and restore paused after restart with original URLs/options; resume is explicit. Partial-byte reuse depends on the engine (Android may restart the transfer). Downloads do not execute while the process is terminated. |
| Desktop layout | Wide shelf, cassette preview and an embedded Windows now-playing deck are implemented. Audio plays in the pane and hands off to the full player without restarting or double-playing. Video still opens the full player; the deck is not shown on Android tablets. |
| Music | Waveform-style seek bar is implemented (decorative, not sampled audio). Gapless/crossfade and Windows SMTC remain missing. Android EQ presets/custom gains persist by band frequency and restore within device limits. Native EQ behavior still needs device testing; band count depends on the Android device. |
| Playlists | Automatic first-four-item covers and custom PNG/JPEG/WebP covers are implemented. Custom images are copied into app storage; replacement/reset/delete clean up owned copies. Native picker behavior still needs runtime verification. |
| Storage | Download folder selection exists; Android SD-card/document-provider support remains incomplete. |
| Local import | Library supports native multi-file selection on Android/Windows and copies external media into the configured download folder. Original files are retained. Native picker integration still needs interactive testing. |
| Local conversion | Android audio uses FFmpeg Kit; Windows uses bundled FFmpeg. Both offer MP3/M4A/AAC/OPUS/WAV/FLAC. Android video conversion remains unavailable. Outputs are staged and use fresh filenames; native conversion still needs runtime verification. |
| Engine updates | Windows yt-dlp updates work; Android uses the bundled Dart YouTube library. |
| Accessibility | Some controls have labels/tooltips; a complete keyboard, screen-reader, contrast and text-scaling review remains. |
| Release | Debug APK/EXE build; signing/AAB and Windows MSIX/installer remain. |

## Runtime verification pending

- Android: real share intents, lock-screen/Bluetooth audio, conversion formats,
  notification lifecycle and transport changes. No device is connected; the
  available emulator cannot boot in this environment.
- Windows: live clipboard/focus behavior, downloader integration and player
  flows. Widget tests cover intake behavior with platform channels mocked.
