# MediaBrah portable Windows build

Extract the entire ZIP, then run `mediabrah.exe`. Keep the DLLs, `data` and
`engine` folders alongside it. Requires Windows x64 and the Microsoft Visual
C++ 2015–2022 x64 runtime.

This is an unsigned portable Release build, not an installer. Settings and
library data still use the app's normal storage locations; they are not stored
inside the ZIP. Downloaded media is not included.

`manifest.json` records the app version, Git revision, dirty-working-tree flag,
build time and SHA-256 hashes of the runtime files. The separate `.zip.sha256`
file verifies the archive. Flutter's dependency notices are included in its
assets.

## Build from source

From the repository root, with Flutter and Visual Studio C++ tools installed:

```powershell
powershell -ExecutionPolicy Bypass -File tool/fetch_engine.ps1
powershell -ExecutionPolicy Bypass -File tool/package_windows.ps1
```

The packaging script builds Windows Release, checks required runtime/engine
files, and creates a timestamped ZIP and checksum in ignored `dist/`.
It copies only runtime build output and documentation. Temporary staging is
removed even on failure. The app version comes from `pubspec.yaml`; milestone
Git tags do not change that version automatically.

## Package without redistributing the engines

Use `-ExternalEngines` with the packaging script to omit the yt-dlp, FFmpeg and
QuickJS binaries. The ZIP (and optional installer) include the engine download
script.
After extracting the ZIP or installing the app, open PowerShell in the folder
containing `mediabrah.exe` and run:

```powershell
powershell -ExecutionPolicy Bypass -File .\fetch_engine.ps1 -EngineDir .\engine
```

This downloads pinned releases from the upstream distributors and verifies
their SHA-256 checksums before replacing or running any engine binaries.
Downloads and conversions need this one-time setup.

## Build and use the Windows installer

To also produce a Windows 10/11 x64 installer from the same Release build, pass
the path to [Inno Setup 6](https://jrsoftware.org/isinfo.php)'s compiler. Use an
Inno Setup license appropriate for your build:

```powershell
powershell -ExecutionPolicy Bypass -File tool/package_windows.ps1 `
  -InstallerCompiler 'C:\Program Files (x86)\Inno Setup 6\ISCC.exe'
```

Run the resulting `dist\*-setup.exe`. It installs for the current user under
`%LOCALAPPDATA%\Programs\MediaBrah` by default and adds a Start menu shortcut.
The Microsoft Visual C++ 2015–2022 x64 runtime is required. Quit MediaBrah from
the tray before upgrading. Uninstall through Windows Settings; settings,
library metadata and downloaded tapes in their normal storage locations are
retained.

Both packages are unsigned local testing builds. The installer has its own
`.exe.sha256` checksum and includes the same manifest as the ZIP. Redistribution
requirements for the bundled engines are recorded in `licenses/ENGINES.md`.
See `known-limitations.md` for feature verification status.
