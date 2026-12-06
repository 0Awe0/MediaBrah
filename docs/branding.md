# App branding

The app uses the mascot portion of `docs/design/mediabrah_logo.svg`. The design
sheet's wordmark and palette are excluded from square launcher assets.

Regenerate with:

```powershell
python -m pip install Pillow resvg-py
python tool/generate_brand_icons.py
```

Outputs:

- `assets/icons/mediabrah.png`: home header.
- `assets/icons/tray_icon.ico`: Windows tray.
- `windows/runner/resources/app_icon.ico`: Windows executable/window icon.
- Android density-specific `ic_launcher.png` files and adaptive foreground.

The adaptive icon uses a coral background and keeps the mascot within the
launcher safe zone. Android 8+ uses the adaptive resource; older versions use
the density-specific PNGs. The ICO contains 16–256 pixel variants.

Rebuild/reinstall to refresh native icons. Windows and Android launchers may
cache icons from an earlier installation.
