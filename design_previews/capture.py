"""Genera las capturas de design_previews/ con Chrome sin interfaz.

Uso: python design_previews/capture.py
Requiere Google Chrome y Pillow (solo para recortar al tamaño exacto).
"""
import os, subprocess, pathlib, tempfile
from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parent
URL = (ROOT / 'prototype' / 'index.html').as_uri()
CHROME = r'C:\Program Files\Google\Chrome\Application\chrome.exe'
PROFILE = tempfile.mkdtemp(prefix='zz-chrome-')
THEMES = 'ABCDE'
SCREENS = ['home', 'movies', 'series', 'movie', 'show', 'seasons', 'episodes', 'quality',
           'continue', 'favorites', 'search', 'settings', 'library', 'player', 'states']
EXTRA = 140  # margen de ventana sobre el área visible en Chrome headless


def shot(query, out, w, h, tall=False):
    out.parent.mkdir(parents=True, exist_ok=True)
    height = 6000 if tall else h + EXTRA
    subprocess.run([CHROME, '--headless=new', f'--user-data-dir={PROFILE}', '--disable-gpu',
                    '--hide-scrollbars', '--force-device-scale-factor=1',
                    f'--window-size={w},{height}', '--virtual-time-budget=2500',
                    f'--screenshot={out}', f'{URL}?{query}&capture=1'],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
    img = Image.open(out).convert('RGB')
    if tall:
        # recorta el fondo negro sobrante bajo el contenido
        px = img.load(); bottom = img.height - 1
        while bottom > h and all(px[x, bottom] == (0, 0, 0) for x in range(0, w, 37)):
            bottom -= 4
        img = img.crop((0, 0, w, min(img.height, bottom + 4)))
    else:
        img = img.crop((0, 0, w, h))
    img.save(out, optimize=True)


def main():
    for t in THEMES:
        for i, s in enumerate(SCREENS, 1):
            land = s == 'player'
            w, h = (956, 440) if land else (440, 956)
            shot(f'theme={t}&screen={s}&device=iphone', ROOT / t / f'{i:02d}-{s}.png', w, h)
        for s in ('home', 'show'):
            shot(f'theme={t}&screen={s}&device=iphone&tall=1', ROOT / t / f'full-{s}.png', 440, 956, tall=True)
        shot(f'theme={t}&screen=home&device=ipad', ROOT / t / 'ipad-home.png', 820, 1180)
        shot(f'theme={t}&screen=movies&device=desktop', ROOT / t / 'desktop-movies.png', 1280, 800)
        shot(f'theme={t}&screen=home&device=tv', ROOT / t / 'tv-home.png', 1920, 1080)
    for i, s in enumerate(SCREENS, 1):
        land = s == 'player'
        w = int(((956 if land else 440) * 0.62 + 18) * 5 + 40)
        h = int((440 if land else 956) * 0.62 + 80)
        shot(f'theme=A&screen={s}&device=iphone&compare=1', ROOT / 'compare' / f'{i:02d}-{s}.png', w, h)
    print('ok')


if __name__ == '__main__':
    main()
