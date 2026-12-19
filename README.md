<p align="center">
  <img src="assets/icons/mediabrah.png" width="112" alt="MediaBrah mascot logo">
</p>

# MediaBrah

> Grab it. Watch it. Jam to it.

MediaBrah is a local-first media grabber, converter and library for **Android** and
**Windows**, built from a single Flutter codebase.

Paste a link, pick a format, and MediaBrah records it like a tape. Android and
Windows use yt-dlp and FFmpeg for public videos on YouTube, X/Twitter, Facebook
and other supported sites. You can also paste direct media links. Downloads go
into a built-in library of videos, music and mixtape-style playlists.

![MediaBrah on Windows, showing the Home screen with sample downloads and quality presets](docs/screenshots/mediabrah-windows.png)

## Download and install

On this GitHub repository, open **Releases**, select the latest release, and
expand **Assets**. The auto-generated **Source code** archives are for building
the app yourself.

### Android

1. Download the signed Android release APK from the latest release.
2. Open it from your downloads. If Android asks, allow your browser or file
   manager to install the APK, then tap **Install**.
3. Open MediaBrah and accept the first-launch notice. If you have an older
   debug or profile build and Android rejects the update, back up your media
   and library data before uninstalling that build.

### Windows 10/11 (x64)

1. Download the `-setup.exe` asset and run it, or download the Windows `.zip`
   and extract the entire archive.
2. If the filename includes `external-engines`, open PowerShell in the folder
   containing `mediabrah.exe` and run this once to enable downloads and conversion:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\fetch_engine.ps1 -EngineDir .\engine
   ```

3. Launch **MediaBrah** from the Start menu or run `mediabrah.exe` from the
   extracted folder. See [Windows setup](docs/portable-windows.md) for the
   Visual C++ runtime requirement.

## Using MediaBrah

1. **Download your first tape.** On **Home**, paste a supported link and select
   **Get**. Choose **Audio** for a song or **Video** for a clip, then pick an
   available quality or format. Select **Start recording**. For a playlist link,
   choose which entries to record. Trimming and subtitles are available for
   supported sources and formats.
2. **Manage downloads.** Open **Downloads** to see progress, pause or resume a
   transfer, or retry a failed download.
3. **Browse and play.** Open **Library → Music** to search or sort songs, switch
   between grid and list view, and mark favorites. To add media you already
   have, select **Import media files**. Open a song to use the queue, shuffle
   (a fresh order is drawn every pass), repeat, sleep timer, or **Lyrics**. On
   Android, **Library → Videos** opens the built-in video player with subtitles
   and picture-in-picture. On Windows, play saved video files in an external
   player.
4. **Make a mixtape.** In **Playlists**, select **Create playlist**. Open the
   playlist, select **Add tapes**, and use **Search library** to filter by
   title, artist, or album. Select multiple items and press **Add**. The
   playlist menu also exports M3U or JSON.
5. **Set up your storage and preferences.** In **Settings**, change the download
   folder, convert a local file, pick a theme, accent colour, text size or layout
   density, or enable **Reduce motion**. **App lock (PIN)** lets you hide tapes in
   the private vault; it does not encrypt files.

No account is required. See [known limitations](docs/known-limitations.md) for
platform differences.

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

Bundled engines (yt-dlp, FFmpeg, QuickJS) are fetched into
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
