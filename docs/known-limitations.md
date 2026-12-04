# Known limitations and follow-up work

## Android YouTube audio fallback

Audio-only streams are tried first. If both bounded attempts fail, MediaBrah
downloads the smallest available muxed MP4 stream and extracts audio locally.
MP3 is encoded; compatible M4A audio is copied; Original preserves the source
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
