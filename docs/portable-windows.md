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

This package does not provide MSIX installation, signing, automatic updates or
an uninstaller. It is a local testing package; redistribution requirements for
the engine binaries are recorded in `licenses/ENGINES.md`.
See `known-limitations.md` for feature verification status.
