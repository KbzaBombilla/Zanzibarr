#!/usr/bin/env python3
"""Generates every platform icon from the «Marea alta» master.

1. GENERATE_MAREA_ICONS=1 flutter test test/marea_icon_export_test.dart --update-goldens
   (draws design_previews/marea_icon/marea-icon-1024.png from lib/theme/marea_theme.dart)
2. python tools/generate_icons.py   (run from the repository root)

Only image files change: bundle ids, app titles and signing stay untouched.
"""

from PIL import Image, ImageFilter

MASTER = "design_previews/marea_icon/marea-icon-1024.png"

master = Image.open(MASTER).convert("RGBA")


def squircle_mask(size: int, n: float = 5.0, scale: int = 4) -> Image.Image:
    """Anti-aliased superellipse mask, the shape modern launchers use."""
    big = size * scale
    mask = Image.new("L", (big, big), 0)
    px = mask.load()
    r = big / 2
    for y in range(big):
        dy = abs((y + 0.5 - r) / r) ** n
        if dy > 1:
            continue
        half = r * (1 - dy) ** (1 / n)
        x0, x1 = int(r - half), int(r + half)
        for x in range(max(0, x0), min(big, x1)):
            px[x, y] = 255
    return mask.resize((size, size), Image.LANCZOS)


def square(size: int) -> Image.Image:
    return master.resize((size, size), Image.LANCZOS)


def rounded(size: int) -> Image.Image:
    img = square(size)
    img.putalpha(squircle_mask(size))
    return img


# Shapes are computed once at 1024 and scaled down (sharper small sizes).
ROUNDED_1024 = rounded(1024)


def rounded_at(size: int) -> Image.Image:
    return ROUNDED_1024.resize((size, size), Image.LANCZOS)


def macos_master() -> Image.Image:
    """macOS: the shape sits inside the canvas with a soft shadow (Big Sur grid)."""
    canvas = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    body = rounded(824)
    shadow = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    shadow_shape = Image.new("RGBA", (824, 824), (0, 0, 0, 110))
    shadow_shape.putalpha(squircle_mask(824).point(lambda a: a * 110 // 255))
    shadow.alpha_composite(shadow_shape, (100, 112))
    shadow = shadow.filter(ImageFilter.GaussianBlur(14))
    canvas.alpha_composite(shadow)
    canvas.alpha_composite(body, (100, 100))
    return canvas


# iOS: opaque, full bleed (the system draws the corners).
ios_files = {
    "Icon-App-20x20@1x.png": 20,
    "Icon-App-20x20@2x.png": 40,
    "Icon-App-20x20@3x.png": 60,
    "Icon-App-29x29@1x.png": 29,
    "Icon-App-29x29@2x.png": 58,
    "Icon-App-29x29@3x.png": 87,
    "Icon-App-40x40@1x.png": 40,
    "Icon-App-40x40@2x.png": 80,
    "Icon-App-40x40@3x.png": 120,
    "Icon-App-60x60@2x.png": 120,
    "Icon-App-60x60@3x.png": 180,
    "Icon-App-76x76@1x.png": 76,
    "Icon-App-76x76@2x.png": 152,
    "Icon-App-83.5x83.5@2x.png": 167,
    "Icon-App-1024x1024@1x.png": 1024,
}
for name, size in ios_files.items():
    square(size).convert("RGB").save(
        f"ios/Runner/Assets.xcassets/AppIcon.appiconset/{name}"
    )

# Android launcher: rounded, transparent corners.
for bucket, size in {
    "mdpi": 48,
    "hdpi": 72,
    "xhdpi": 96,
    "xxhdpi": 144,
    "xxxhdpi": 192,
}.items():
    rounded_at(size).save(f"android/app/src/main/res/mipmap-{bucket}/ic_launcher.png")

# macOS
mac = macos_master()
for size in (16, 32, 64, 128, 256, 512, 1024):
    mac.resize((size, size), Image.LANCZOS).save(
        f"macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_{size}.png"
    )

# Windows: multi-size ICO
ROUNDED_1024.resize((256, 256), Image.LANCZOS).save(
    "windows/runner/resources/app_icon.ico",
    format="ICO",
    sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)],
)

# TVs (LG webOS, Samsung Tizen) and the bundled logo asset: rounded 512.
for path in (
    "webos/meta/icon.png",
    "tizen/shared/res/ic_launcher.png",
    "assets/zanzibarr-logo.png",
):
    rounded_at(512).save(path)

# Android TV banner 640x360 (320x180 dp): drawn by the export test (Flutter
# renders the bundled Noto Sans correctly; PIL misreads its cmap).
Image.open("design_previews/marea_icon/tv-banner-640x360.png").convert("RGBA").save(
    "android/app/src/main/res/mipmap-xhdpi/tv_banner.png"
)

print("Marea alta: icons generated")
