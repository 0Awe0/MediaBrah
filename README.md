# MediaBrah

> Grab it. Watch it. Jam to it.

MediaBrah is a local-first media grabber, converter and library for **Android** and
**Windows**, built from a single Flutter codebase.

Paste a link, pick a format, and MediaBrah records it like a tape. Windows uses
yt-dlp and FFmpeg; Android supports YouTube and direct media links. Downloads go
into a built-in library of videos, music and mixtape-style playlists.

![MediaBrah on Windows, showing the Home screen with sample downloads and quality presets](docs/screenshots/mediabrah-windows.png)

## Get MediaBrah

Open the repository’s **Releases** tab for downloads. On Windows, extract the
portable ZIP or run the installer, then follow the
[one-time engine setup](docs/portable-windows.md#package-without-redistributing-the-engines)
to enable downloads and conversion. On Android, install the signed release APK
when available. An unsigned APK cannot be installed.

## Highlights

- **Downloader** — video (MP4, MKV, WEBM, MOV) and audio (MP3, M4A, AAC, OPUS, WAV,
  FLAC) with resolution/bitrate pickers, best-quality and smallest-size presets,
  playlist picking, batch queue, trimming, subtitles and metadata embedding.
- **Download manager** — queue, pause, resume, cancel, retry, configurable parallel
  downloads, speed/ETA, Wi-Fi-only mode, Android foreground service and Windows tray.
- **Library** — YouTube-style home with Videos, Music, Playlists, Downloads and
  History; search, sort, filter, favourites, channels/artists and resume progress.
- **Players** — Android video playback with speed, subtitles, aspect ratio and
  picture-in-picture. Music playback on both platforms includes media controls
  and a sleep timer; Android also has a device-provided equaliser. Windows video
  playback requires a backend that is not included in this release.
- **Playlists** — manual and smart playlists, cassette-label covers, M3U/JSON
  import and export, and search by title, artist or album when adding tracks.
- **Extras** — local file conversion, storage manager, custom download folder,
  dark/AMOLED themes, lyrics, PIN/biometric vault and automatic yt-dlp updates.
- **Local only** — no account, no ads, no tracking.

## Design

The visual language is "retro cassette meets cute mascot": beige paper, cream cards,
2px brown outlines, coral actions, mustard labels and teal video accents, with a
round headphone-wearing mascot who lives in empty states and whose reels double as
the player's eyes.

Reference material lives in [`docs/design/`](docs/design):

- `mediabrah_logo.svg` — the brand mark
- `mediabrah_cassette_mascot_style.html` — the cassette/mascot screen mockups

## Legal

MediaBrah is for personal use with content you own, have permission to download, or
that is Creative Commons / public domain. You are responsible for complying with
each site's terms and your local copyright law. MediaBrah does not circumvent DRM.

## Development

```powershell
flutter pub get
powershell -ExecutionPolicy Bypass -File tool/fetch_engine.ps1
flutter run -d windows
flutter run -d emulator-5554
```

Bundled engines (yt-dlp, FFmpeg) are fetched into
`windows/runner/resources/engine/` by `tool/fetch_engine.ps1`, copied next to
the executable at build time and never committed. See
[`docs/licenses/ENGINES.md`](docs/licenses/ENGINES.md) for their licences.

## Windows portable package

```powershell
powershell -ExecutionPolicy Bypass -File tool/package_windows.ps1
```

Builds a Release ZIP, runtime manifest and SHA-256 checksum in `dist/`.
See [portable Windows instructions](docs/portable-windows.md) or
[Android APK signing](docs/android-release.md#sign-the-existing-apk-for-github).

## License

MediaBrah’s source code is licensed under the [MIT License](LICENSE). Third-party
components retain their own licenses; see the [engine notices](docs/licenses/ENGINES.md).
