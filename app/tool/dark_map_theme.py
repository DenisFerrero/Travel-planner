"""Stile scuro della mappa vettoriale, ricavato da quello chiaro di Protomaps (assets/map/protomaps-light.json).

Le superfici chiare (terra, strade, acqua, parchi) diventano scure mantenendo l'ordine di luminosità, così le strade
restano più chiare della terra e l'acqua più scura; i colori scuri (etichette, confini) diventano chiari. I grigi
prendono una leggera tinta verde-petrolio, come i fondi dell'app.

Uso: python app/tool/dark_map_theme.py  (rigenera assets/map/protomaps-dark.json)
"""
import colorsys
import json
import re
from pathlib import Path

ASSETS = Path(__file__).resolve().parent.parent / "assets" / "map"
HEX = re.compile(r"^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6})$")
TEAL_HUE = 190 / 360


def darken(hex_color: str, text: bool = False) -> str:
    h = hex_color[1:]
    if len(h) == 3:
        h = "".join(c * 2 for c in h)
    r, g, b = (int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))
    hue, light, sat = colorsys.rgb_to_hls(r, g, b)
    if text and light < 0.85:
        # Etichette: sempre chiare sul fondo scuro, le più scure del chiaro restano le più evidenti. Quelle quasi
        # bianche (colore della terra, cioè nascoste) restano nascoste.
        light = 0.95 - light * 0.5
    elif light >= 0.6:
        # Superfici: da [0.6, 1] a [0.06, 0.30], nello stesso ordine.
        light = 0.06 + (light - 0.6) / 0.4 * 0.24
    else:
        # Testi e linee scure: diventano chiari.
        light = 0.95 - light * 0.75
    if sat < 0.08:
        hue, sat = TEAL_HUE, 0.12
    else:
        sat *= 0.7
    r, g, b = colorsys.hls_to_rgb(hue, light, sat)
    return "#{:02x}{:02x}{:02x}".format(*(round(c * 255) for c in (r, g, b)))


def convert(value, text=False):
    if isinstance(value, str) and HEX.match(value):
        return darken(value, text)
    if isinstance(value, list):
        return [convert(v, text) for v in value]
    if isinstance(value, dict):
        return {k: convert(v, k == "text-color") for k, v in value.items()}
    return value


def main():
    layers = json.loads((ASSETS / "protomaps-light.json").read_text(encoding="utf-8"))
    dark = [{**layer, "paint": convert(layer["paint"])} if "paint" in layer else layer for layer in layers]
    (ASSETS / "protomaps-dark.json").write_text(json.dumps(dark, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")


if __name__ == "__main__":
    main()
