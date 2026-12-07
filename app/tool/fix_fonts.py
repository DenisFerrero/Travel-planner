"""Corregge Overpass 4.000: nella tabella GDEF alcuni caratteri con spaziatura ("·", "`", "´", "¨", "¯", "¸", "ˆ",
"˚", "˜") sono segnati come segni diacritici, e HarfBuzz (Flutter, QuestPDF, i browser) toglie loro la larghezza:
"Tu · guidi tu" diventa "Tu ·guidi tu". Qui tornano caratteri base, con le loro varianti (es. il "·" catalano). Il
resto del font non cambia; la licenza OFL permette di modificarlo.

Uso: python app/tool/fix_fonts.py  (corregge app/assets/fonts e la copia del PDF nel backend; si può rilanciare)
"""
import unicodedata
from pathlib import Path

from fontTools.ttLib import TTFont

ROOT = Path(__file__).resolve().parent.parent.parent
FOLDERS = [ROOT / "app" / "assets" / "fonts", ROOT / "backend" / "src" / "TravelPlanner.Infrastructure" / "Exports" / "Fonts"]
BASE, MARK = 1, 3


def fix(path: Path) -> list[str]:
    font = TTFont(path)
    classes = font["GDEF"].table.GlyphClassDef.classDefs
    # Caratteri con spaziatura (non Mn) segnati come segni, e le loro varianti ("periodcentered.loclCAT").
    spacing = {g for cp, g in font.getBestCmap().items() if classes.get(g) == MARK and unicodedata.category(chr(cp)) != "Mn"}
    wrong = sorted(g for g, c in classes.items() if c == MARK and (g in spacing or g.split(".")[0] in spacing))
    for glyph in wrong:
        classes[glyph] = BASE
    if wrong:
        font.save(path)
    return wrong


for folder in FOLDERS:
    for path in sorted(folder.glob("Overpass-*.ttf")):
        changed = fix(path)
        print(f"{path.relative_to(ROOT)}: {', '.join(changed) if changed else 'già corretto'}")
