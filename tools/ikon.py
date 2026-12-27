#!/usr/bin/env python3
"""Membuat semua ikon dan gambar pembuka dari assets/logo/ (logo resmi NANDUR).

Jalankan dari akar repo di macOS:  python3 tools/ikon.py
Sumber tidak digambar ulang: PNG diperkecil dari ikon-aplikasi-1024.png dengan
`sips`, dan vector drawable Android disalin dari path SVG apa adanya.
"""
import json, os, re, shutil, subprocess

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LOGO = os.path.join(ROOT, 'assets', 'logo')
RES = os.path.join(ROOT, 'android', 'app', 'src', 'main', 'res')
SRC_PNG = os.path.join(LOGO, 'ikon-aplikasi-1024.png')


def png(size, out):
    os.makedirs(os.path.dirname(out), exist_ok=True)
    subprocess.run(['sips', '-z', str(size), str(size), SRC_PNG, '--out', out], check=True, capture_output=True)


def vector(svg_name, out_name, dp):
    """SVG sederhana (path + satu group transform) -> vector drawable."""
    svg = open(os.path.join(LOGO, svg_name)).read()
    g = re.search(r'translate\(([\d.]+) ([\d.]+)\) scale\(([\d.]+)\)', svg)
    tx, ty, sc = (round(float(g.group(1)), 3), round(float(g.group(2)), 3), float(g.group(3))) if g else (0, 0, 1)
    paths = []
    for tag in re.findall(r'<path [^>]*/>', svg):
        a = dict(re.findall(r'([\w-]+)="([^"]*)"', tag))
        if a.get('fill', 'none') != 'none':
            paths.append(f'        <path android:pathData="{a["d"]}" android:fillColor="{a["fill"]}"/>')
        else:
            paths.append(f'        <path android:pathData="{a["d"]}" android:strokeColor="{a["stroke"]}" '
                         f'android:strokeWidth="{a["stroke-width"]}" android:strokeLineCap="round"/>')
    xml = ('<?xml version="1.0" encoding="utf-8"?>\n<!-- Dibuat oleh tools/ikon.py dari assets/logo/%s -->\n'
           '<vector xmlns:android="http://schemas.android.com/apk/res/android"\n'
           '    android:width="%ddp" android:height="%ddp" android:viewportWidth="100" android:viewportHeight="100">\n'
           '    <group android:translateX="%s" android:translateY="%s" android:scaleX="%s" android:scaleY="%s">\n%s\n'
           '    </group>\n</vector>\n') % (svg_name, dp, dp, tx, ty, sc, sc, '\n'.join(paths))
    os.makedirs(os.path.join(RES, 'drawable'), exist_ok=True)
    open(os.path.join(RES, 'drawable', out_name), 'w').write(xml)


# Android: ikon adaptif (vektor) + mipmap lama (PNG)
vector('android-foreground.svg', 'ic_launcher_foreground.xml', 108)
vector('android-monochrome.svg', 'ic_launcher_monochrome.xml', 108)
vector('mark-terbalik.svg', 'splash_mark.xml', 160)
for name, size in {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192}.items():
    png(size, os.path.join(RES, f'mipmap-{name}', 'ic_launcher.png'))

# iOS: ikon tanpa alfa (syarat App Store) dan gambar layar pembuka
IOS = os.path.join(ROOT, 'ios', 'Runner', 'Assets.xcassets')
opaque = os.path.join(ROOT, 'build', 'ikon-opaque.png')
os.makedirs(os.path.dirname(opaque), exist_ok=True)
jpg = opaque.replace('.png', '.jpg')
subprocess.run(['sips', '-s', 'format', 'jpeg', '-s', 'formatOptions', '100', SRC_PNG, '--out', jpg], check=True, capture_output=True)
subprocess.run(['sips', '-s', 'format', 'png', jpg, '--out', opaque], check=True, capture_output=True)
for img in json.load(open(os.path.join(IOS, 'AppIcon.appiconset', 'Contents.json')))['images']:
    px = round(float(img['size'].split('x')[0]) * int(img['scale'][0]))
    out = os.path.join(IOS, 'AppIcon.appiconset', img['filename'])
    subprocess.run(['sips', '-z', str(px), str(px), opaque, '--out', out], check=True, capture_output=True)

CHROME = '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'
if os.path.exists(CHROME):
    # Logo di atas daun-900, dirender dari SVG resmi lewat Chrome tanpa kepala.
    html = os.path.join(ROOT, 'build', 'pembuka.html')
    mark = open(os.path.join(LOGO, 'mark-terbalik.svg')).read().replace('<svg ', '<svg width="168" height="168" ')
    open(html, 'w').write('<html><body style="margin:0;background:#12372A">' + mark + '</body></html>')
    for scale, name in ((1, 'LaunchImage.png'), (2, 'LaunchImage@2x.png'), (3, 'LaunchImage@3x.png')):
        out = os.path.join(IOS, 'LaunchImage.imageset', name)
        subprocess.run([CHROME, '--headless=new', '--disable-gpu', '--hide-scrollbars', f'--force-device-scale-factor={scale}',
                        '--window-size=168,168', f'--screenshot={out}', 'file://' + html], check=True, capture_output=True)
else:
    print('Chrome tidak ditemukan: LaunchImage iOS tidak dibuat ulang.')

# Web
WEB = os.path.join(ROOT, 'web')
shutil.copy(os.path.join(LOGO, 'favicon.svg'), os.path.join(WEB, 'favicon.svg'))
png(48, os.path.join(WEB, 'favicon.png'))
for size in (192, 512):
    png(size, os.path.join(WEB, 'icons', f'Icon-{size}.png'))
    png(size, os.path.join(WEB, 'icons', f'Icon-maskable-{size}.png'))
print('Ikon selesai dibuat.')
