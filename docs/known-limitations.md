# Known limitations and follow-up work

## Android YouTube audio fallback

Audio-only streams are tried first. If both bounded attempts fail, MediaBrah
downloads the smallest available muxed MP4 stream and extracts audio locally.
MP3 is encoded; compatible M4A audio is copied only when no bitrate is requested;
Original preserves the source
audio codec in a compatible audio container.

**Cost:** this fallback transfers video bytes that are discarded afterward.
The actual overhead depends on the selected stream size, plus bytes already
transferred by failed attempts. The temporary video also needs disk space
during extraction. Progress labels identify when this fallback is active.

### Follow-up: reduce fallback data usage

- Investigate a maintained Android yt-dlp integration with current YouTube
  challenge support, to restore reliable audio-only downloads.
- Surface the actual muxed stream size and expected additional data before
  fallback; consider a configurable fallback/data-budget preference.
- Measure audio-only versus muxed transfer sizes on real Android devices.
- Keep fallback optional if a reliable low-data alternative becomes available.

No fixed download-size estimate is guaranteed. Private, unavailable, or
restricted videos may still fail with either approach.

## Android video resolution and container

The Windows engine (yt-dlp + FFmpeg) honours every resolution and container
preset. Android uses `youtube_explode_dart`, which exposes muxed MP4 streams
only (~360p). Higher-resolution and non-MP4 choices remain visible for parity,
but Android stores the best muxed MP4 the source offers. Audio presets are
converted locally with FFmpeg Kit, including MP3, M4A, AAC, OPUS, WAV and FLAC.

## Android playlist downloads

Playlist entries are queued as individual jobs so each tape gets independent
progress, retry handling and a reliable library import. This also avoids the
Android engine's single-video limitation.

## Desktop library deck and subtitles

Wide library views show a selectable cassette preview beside the shelf. On
Windows, an embedded now-playing deck plays audio in the right-hand pane and
shares one player with the full-screen music player, so opening or closing the
full player does not restart or double the audio. Video still opens the full
player, and Android tablets keep the preview-only deck. The selected tape is
restored across restarts.

Windows downloads can save English subtitles as SRT sidecars (when the source
provides them). Android subtitle download controls are disabled because its
download engine does not implement subtitle fetching.

## Verification

The embedded desktop deck batch passes static analysis, 124 tests, and
Windows/Android debug builds. Android runtime verification remains pending: no
device is connected and the available emulator cannot boot in this environment.
Windows deck playback also still needs an interactive check.

Android audio conversion now stages and verifies output before replacing the
source, including same-format bitrate changes. Explicit M4A bitrate choices
re-encode compatible AAC rather than silently copying it. Failed conversions
retain the source and report failure instead of claiming format conversion
succeeded. These native FFmpeg paths still need device testing.

