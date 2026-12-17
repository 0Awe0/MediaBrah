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

## QuickJS-NG

- Project: <https://github.com/quickjs-ng/quickjs>
- Windows build: `qjs-windows-x86_64.exe` from the official GitHub releases.
- Licence: MIT.

yt-dlp uses this JavaScript runtime to solve YouTube's player challenges. It is
enabled with `--js-runtimes quickjs` and looked up next to `yt-dlp.exe`. When a
compatible Node.js (22 or newer) is installed, MediaBrah prefers Node instead.

## Android

YouTube downloads on Android run a standalone [yt-dlp 2026.12.06](https://github.com/yt-dlp/yt-dlp/releases/tag/2026.12.06)
process with [yt-dlp-ejs 0.9.0](https://pypi.org/project/yt-dlp-ejs/0.9.0/).
The CPython, QuickJS and FFmpeg Android executables and runtime archives come
from the pinned [youtubedl-android 0.18.1](https://github.com/yausername/youtubedl-android/tree/0.18.1)
artifacts. The Gradle build extracts the standalone tools and does not link
the wrapper's application code. The standalone FFmpeg build includes GPL
components; its [build instructions](https://github.com/yausername/youtubedl-android/blob/0.18.1/BUILD_FFMPEG.md)
identify the upstream distribution. Include the corresponding sources and
license notices when distributing those binaries.

Direct downloads and local conversion use
`ffmpeg_kit_flutter_new_audio` 2.0.0 for audio conversion and trimming.
The APK pins [FFmpeg Kit Audio 2.3.0](https://central.sonatype.com/artifact/com.antonkarpenko/ffmpeg-kit-audio/2.3.0)
strictly in `android/app/build.gradle.kts`; it ships native FFmpeg 8.1.3.
Consult the [FFmpeg Kit upstream project](https://github.com/sk3llo/ffmpeg_kit_flutter)
and the exact versions in `pubspec.lock` and `android/app/build.gradle.kts`
when preparing the corresponding source and license notices for an Android
distribution.
