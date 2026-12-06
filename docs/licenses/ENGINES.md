# Bundled engines

MediaBrah does not commit its download engines. They are fetched at build time
into `windows/runner/resources/engine/` by `tool/fetch_engine.ps1` and copied
next to `mediabrah.exe` by the CMake install step. The folder is gitignored.

## yt-dlp

- Project: <https://github.com/yt-dlp/yt-dlp>
- Licence: Unlicense (public domain)
- Fetched from the official GitHub releases (`yt-dlp.exe`, Windows build).

## FFmpeg

- Project: <https://ffmpeg.org/>
- Windows build: <https://www.gyan.dev/ffmpeg/builds/> (`ffmpeg-release-essentials`)
- Licence: GPL v3 for this build, because it includes GPL components.

If you distribute MediaBrah binaries you must ship the corresponding FFmpeg
licence and source offer alongside the app, or swap in an LGPL build that fits
your distribution model. MediaBrah itself is not affiliated with yt-dlp or
FFmpeg.

## Android

The Android engine uses `youtube_explode_dart` for YouTube extraction and
`ffmpeg_kit_flutter_new_audio` for local audio conversion and stream-copy
trimming. FFmpeg Kit includes native libraries in the APK. Consult the exact
resolved package versions in `pubspec.lock` and their upstream notices when
preparing an Android distribution.
