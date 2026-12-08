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
trimming. The APK includes [FFmpeg Kit Audio 2.3.0](https://central.sonatype.com/artifact/com.antonkarpenko/ffmpeg-kit-audio/2.3.0),
which ships native FFmpeg 8.1.3. Consult the [FFmpeg Kit upstream project](https://github.com/sk3llo/ffmpeg_kit_flutter)
and the exact versions in `pubspec.lock` and `android/app/build.gradle.kts`
when preparing the corresponding source and license notices for an Android
distribution.
