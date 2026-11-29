"""Copia nel sito i riferimenti grafici dei test dell'app (app/test/goldens → docs/screens) e il suo font
(app/assets/fonts → docs/assets/fonts): gli screenshot sono quelli verificati dai test, quindi restano allineati
all'app senza doverli rifare a mano. Va lanciato prima di `zensical build` o `zensical serve`
(Zensical non esegue gli hook di MkDocs)."""
import shutil
from pathlib import Path


def sync(source: Path, target: Path, pattern: str):
    target.mkdir(parents=True, exist_ok=True)
    for file in source.glob(pattern):
        copy = target / file.name
        # Solo i file cambiati: riscriverli tutti farebbe ricostruire il sito a `zensical serve`.
        if not copy.exists() or copy.stat().st_size != file.stat().st_size or copy.stat().st_mtime < file.stat().st_mtime:
            shutil.copy2(file, copy)


if __name__ == '__main__':
    docs = Path(__file__).resolve().parent
    root = docs.parent
    sync(root / 'app' / 'test' / 'goldens', docs / 'screens', '*.png')
    sync(root / 'app' / 'assets' / 'fonts', docs / 'assets' / 'fonts', 'Overpass-*.ttf')
