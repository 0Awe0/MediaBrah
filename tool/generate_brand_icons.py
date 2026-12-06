"""Render the design SVG's mascot for Flutter, Android and Windows.

Run: python -m pip install Pillow resvg-py
     python tool/generate_brand_icons.py
The original design SVG remains untouched.
"""
from io import BytesIO
from pathlib import Path
import xml.etree.ElementTree as ET

from PIL import Image
from resvg_py import svg_to_bytes

ROOT = Path(__file__).resolve().parents[1]
NS = "http://www.w3.org/2000/svg"
ET.register_namespace("", NS)
source = ET.parse(ROOT / "docs/design/mediabrah_logo.svg").getroot()
icon = ET.Element(f"{{{NS}}}svg", {
    "viewBox": "40 20 280 280", "width": "512", "height": "512",
})
# The mascot precedes the wordmark and palette swatches in the design sheet.
for element in source:
    tag = element.tag.split("}")[-1]
    if tag == "text":
        break
    if tag in ("rect", "circle", "path", "ellipse"):
        icon.append(element)
png = svg_to_bytes(svg_string=ET.tostring(icon, encoding="unicode"))
image = Image.open(BytesIO(png)).convert("RGBA")
assets = ROOT / "assets/icons"
assets.mkdir(parents=True, exist_ok=True)
image.save(assets / "mediabrah.png")
sizes = [(n, n) for n in (16, 24, 32, 48, 64, 128, 256)]
image.save(ROOT / "windows/runner/resources/app_icon.ico", sizes=sizes)
image.save(assets / "tray_icon.ico", sizes=sizes)
res = ROOT / "android/app/src/main/res"
for density, size in (
    ("mdpi", 48), ("hdpi", 72), ("xhdpi", 96),
    ("xxhdpi", 144), ("xxxhdpi", 192),
):
    image.resize((size, size), Image.Resampling.LANCZOS).save(
        res / f"mipmap-{density}/ic_launcher.png"
    )
# Adaptive launchers mask the outer area. Keep the full mascot in the safe zone.
foreground = Image.new("RGBA", (432, 432))
mark = image.resize((264, 264), Image.Resampling.LANCZOS)
foreground.alpha_composite(mark, (84, 84))
drawable = res / "drawable-xxxhdpi"
drawable.mkdir(parents=True, exist_ok=True)
foreground.save(drawable / "ic_launcher_foreground.png")
