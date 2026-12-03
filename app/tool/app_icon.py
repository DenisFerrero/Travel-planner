"""Disegna l'icona di Travel Planner e ne scrive tutte le misure: launcher Android (anche adattiva e monocromatica
per le icone a tema), icone e favicon del web, badge delle notifiche nel browser, logo e favicon del sito della
documentazione.

Il disegno usa la palette cartografica dell'app (`AppPalette.light` in lib/core/theme/app_theme.dart): fondo
inchiostro con due curve di livello, un segnaposto color carta e il sentiero tratteggiato color evidenziatore che
arriva alla sua punta. Si rilancia dalla radice del repository dopo aver cambiato il disegno:

    python app/tool/app_icon.py
"""
import math
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw

INK = (0x12, 0x34, 0x3B)
CONTOUR = (0x1B, 0x44, 0x4C)
PAPER = (0xEE, 0xF2, 0xEF)
TRAIL = (0xFB, 0xE3, 0xB0)
WHITE = (0xFF, 0xFF, 0xFF)

# Disegno in coordinate da 0 a 1: tutto il contenuto sta nel cerchio di raggio 0,5 attorno al centro, così le
# misure "a tutto campo" (adattiva, maskable) lo rimpiccioliscono nella zona sicura senza tagli.
PIN_CENTER = (0.62, 0.33)
PIN_RADIUS = 0.175
PIN_TIP = (0.62, 0.71)
PIN_HOLE = 0.070
TRAIL_CURVE = [(0.18, 0.50), (0.46, 0.52), (0.18, 0.90), (0.60, 0.745)]
TRAIL_WIDTH = 0.042
TRAIL_DASH = 0.075
TRAIL_GAP = 0.050
START_RADIUS = 0.052

SUPERSAMPLE = 4
ROOT = Path(__file__).resolve().parents[2]


def bezier(points, t):
    (x0, y0), (x1, y1), (x2, y2), (x3, y3) = points
    u = 1 - t
    return (
        u**3 * x0 + 3 * u * u * t * x1 + 3 * u * t * t * x2 + t**3 * x3,
        u**3 * y0 + 3 * u * u * t * y1 + 3 * u * t * t * y2 + t**3 * y3,
    )


def pin_outline(steps=180):
    """Goccia del segnaposto: arco della testa e le due tangenti verso la punta."""
    cx, cy = PIN_CENTER
    tx, ty = PIN_TIP
    phi = math.acos(PIN_RADIUS / (ty - cy))
    # Angoli misurati dal basso (verso la punta) in senso orario: l'arco va da +phi a 2π - phi passando per l'alto.
    points = [(tx, ty)]
    for i in range(steps + 1):
        a = phi + (2 * math.pi - 2 * phi) * i / steps
        points.append((cx - PIN_RADIUS * math.sin(a), cy + PIN_RADIUS * math.cos(a)))
    return points


def trail_dashes():
    samples = [bezier(TRAIL_CURVE, i / 2000) for i in range(2001)]
    lengths = [0.0]
    for a, b in zip(samples, samples[1:]):
        lengths.append(lengths[-1] + math.dist(a, b))
    total = lengths[-1]
    # Il sentiero parte dal punto di partenza (fuori dal cerchio) e finisce sotto la punta del segnaposto.
    start, end = START_RADIUS + TRAIL_GAP * 0.6, total - TRAIL_GAP * 0.4
    dashes, position = [], start
    while position < end:
        stop = min(position + TRAIL_DASH, end)
        dashes.append([p for p, length in zip(samples, lengths) if position <= length <= stop])
        position = stop + TRAIL_GAP
    return [d for d in dashes if len(d) > 1]


def glyph_masks(size, scale):
    """Maschere (testa del segnaposto, sentiero) per un'immagine size×size con il disegno ridotto di `scale`."""
    big = size * SUPERSAMPLE

    def at(point):
        x, y = point
        return ((0.5 + (x - 0.5) * scale) * big, (0.5 + (y - 0.5) * scale) * big)

    def length(value):
        return value * scale * big

    pin = Image.new('L', (big, big), 0)
    draw = ImageDraw.Draw(pin)
    draw.polygon([at(p) for p in pin_outline()], fill=255)
    hx, hy = at(PIN_CENTER)
    r = length(PIN_HOLE)
    draw.ellipse((hx - r, hy - r, hx + r, hy + r), fill=0)

    trail = Image.new('L', (big, big), 0)
    draw = ImageDraw.Draw(trail)
    width = length(TRAIL_WIDTH)
    for dash in trail_dashes():
        points = [at(p) for p in dash]
        draw.line(points, fill=255, width=round(width), joint='curve')
        for x, y in (points[0], points[-1]):
            draw.ellipse((x - width / 2, y - width / 2, x + width / 2, y + width / 2), fill=255)
    sx, sy = at(TRAIL_CURVE[0])
    r = length(START_RADIUS)
    draw.ellipse((sx - r, sy - r, sx + r, sy + r), fill=255)
    return pin, trail


def background(size, scale, shape):
    """Fondo inchiostro con due curve di livello attorno alla testa del segnaposto; shape: 'full', 'rounded'."""
    big = size * SUPERSAMPLE
    image = Image.new('RGBA', (big, big), INK + (255,))
    draw = ImageDraw.Draw(image)
    cx, cy = ((0.5 + (c - 0.5) * scale) * big for c in PIN_CENTER)
    for radius in (0.34, 0.50):
        r = radius * scale * big
        draw.ellipse((cx - r, cy - r * 0.86, cx + r, cy + r * 0.86), outline=CONTOUR + (255,), width=round(0.022 * scale * big))
    if shape == 'rounded':
        mask = Image.new('L', (big, big), 0)
        ImageDraw.Draw(mask).rounded_rectangle((0, 0, big - 1, big - 1), radius=round(big * 0.22), fill=255)
        image.putalpha(mask)
    return image


def icon(size, scale, shape):
    """shape: 'full' (fondo pieno), 'rounded' (quadrato arrotondato), 'foreground' (solo disegno, fondo
    trasparente), 'mono' (disegno bianco su trasparente)."""
    big = size * SUPERSAMPLE
    pin, trail = glyph_masks(size, scale)
    if shape in ('foreground', 'mono'):
        image = Image.new('RGBA', (big, big), (0, 0, 0, 0))
        if shape == 'mono':
            glyph = ImageChops.lighter(pin, trail)
            image = Image.new('RGBA', (big, big), WHITE + (0,))
            image.putalpha(glyph)
        else:
            for mask, color in ((trail, TRAIL), (pin, PAPER)):
                layer = Image.new('RGBA', (big, big), color + (0,))
                layer.putalpha(mask)
                image = Image.alpha_composite(image, layer)
    else:
        image = background(size, scale, shape)
        alpha = image.getchannel('A')
        for mask, color in ((trail, TRAIL), (pin, PAPER)):
            layer = Image.new('RGBA', (big, big), color + (0,))
            layer.putalpha(ImageChops.multiply(mask, alpha))
            image = Image.alpha_composite(image, layer)
    return image.resize((size, size), Image.Resampling.LANCZOS)


def save(image, path):
    target = ROOT / path
    target.parent.mkdir(parents=True, exist_ok=True)
    image.save(target, optimize=True)
    print(path)


def svg(scale=0.9):
    """Versione vettoriale (logo del sito della documentazione), stesso disegno di icon(..., 'rounded')."""

    def at(point):
        x, y = point
        return f'{(0.5 + (x - 0.5) * scale) * 512:.1f},{(0.5 + (y - 0.5) * scale) * 512:.1f}'

    def hex_of(color):
        return '#%02X%02X%02X' % color

    s = scale * 512
    cx, cy = ((0.5 + (c - 0.5) * scale) * 512 for c in PIN_CENTER)
    contours = ''.join(
        f'<ellipse cx="{cx:.1f}" cy="{cy:.1f}" rx="{r * s:.1f}" ry="{r * s * 0.86:.1f}" fill="none" '
        f'stroke="{hex_of(CONTOUR)}" stroke-width="{0.022 * s:.1f}"/>'
        for r in (0.34, 0.50)
    )
    pin = 'M' + ' L'.join(at(p) for p in pin_outline(90)) + ' Z'
    hx, hy = ((0.5 + (c - 0.5) * scale) * 512 for c in PIN_CENTER)
    dashes = ''.join('M' + ' L'.join(at(p) for p in dash[::8] + [dash[-1]]) for dash in trail_dashes())
    sx, sy = ((0.5 + (c - 0.5) * scale) * 512 for c in TRAIL_CURVE[0])
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512">'
        '<clipPath id="tile"><rect width="512" height="512" rx="113"/></clipPath>'
        f'<g clip-path="url(#tile)"><rect width="512" height="512" fill="{hex_of(INK)}"/>{contours}</g>'
        f'<path d="{dashes}" fill="none" stroke="{hex_of(TRAIL)}" stroke-width="{TRAIL_WIDTH * s:.1f}" '
        'stroke-linecap="round" stroke-linejoin="round"/>'
        f'<circle cx="{sx:.1f}" cy="{sy:.1f}" r="{START_RADIUS * s:.1f}" fill="{hex_of(TRAIL)}"/>'
        f'<path d="{pin} M{hx + PIN_HOLE * s:.1f},{hy:.1f} a{PIN_HOLE * s:.1f},{PIN_HOLE * s:.1f} 0 1,0 '
        f'{-2 * PIN_HOLE * s:.1f},0 a{PIN_HOLE * s:.1f},{PIN_HOLE * s:.1f} 0 1,0 {2 * PIN_HOLE * s:.1f},0 Z" '
        f'fill="{hex_of(PAPER)}" fill-rule="evenodd"/>'
        '</svg>\n'
    )


if __name__ == '__main__':
    res = 'app/android/app/src/main/res'
    # Launcher classico (fino ad Android 7) e livelli dell'icona adattiva (108 dp, zona sicura di 66 dp).
    for density, factor in (('mdpi', 1), ('hdpi', 1.5), ('xhdpi', 2), ('xxhdpi', 3), ('xxxhdpi', 4)):
        save(icon(round(48 * factor), 0.86, 'rounded'), f'{res}/mipmap-{density}/ic_launcher.png')
        save(icon(round(108 * factor), 0.60, 'foreground'), f'{res}/mipmap-{density}/ic_launcher_foreground.png')
        save(icon(round(108 * factor), 0.60, 'mono'), f'{res}/mipmap-{density}/ic_launcher_monochrome.png')
    # Web: icone "any" con gli angoli arrotondati, "maskable" a tutto campo (zona sicura: cerchio di raggio 0,4).
    for size in (192, 512):
        save(icon(size, 0.86, 'rounded'), f'app/web/icons/Icon-{size}.png')
        save(icon(size, 0.76, 'full'), f'app/web/icons/Icon-maskable-{size}.png')
    save(icon(64, 0.92, 'rounded'), 'app/web/favicon.png')
    save(icon(96, 1.0, 'mono'), 'app/web/icons/badge-96.png')
    # Sito della documentazione.
    (ROOT / 'docs/assets/images').mkdir(parents=True, exist_ok=True)
    (ROOT / 'docs/assets/images/logo.svg').write_text(svg(), encoding='utf-8')
    print('docs/assets/images/logo.svg')
    save(icon(64, 0.92, 'rounded'), 'docs/assets/images/favicon.png')
