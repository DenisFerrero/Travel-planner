"""Copia nel sito i riferimenti grafici dei test dell'app (app/test/goldens → docs/screens) e il suo font
(app/assets/fonts → docs/assets/fonts): gli screenshot sono quelli verificati dai test, quindi restano allineati
all'app senza doverli rifare a mano."""
import shutil
from pathlib import Path


def _sync(source: Path, target: Path, pattern: str):
    target.mkdir(parents=True, exist_ok=True)
    for file in source.glob(pattern):
        copy = target / file.name
        # Solo i file cambiati: riscriverli tutti farebbe ripartire all'infinito `mkdocs serve`.
        if not copy.exists() or copy.stat().st_size != file.stat().st_size or copy.stat().st_mtime < file.stat().st_mtime:
            shutil.copy2(file, copy)


def on_pre_build(config, **kwargs):
    root = Path(config['config_file_path']).parent
    docs = Path(config['docs_dir'])
    _sync(root / 'app' / 'test' / 'goldens', docs / 'screens', '*.png')
    _sync(root / 'app' / 'assets' / 'fonts', docs / 'assets' / 'fonts', 'Overpass-*.ttf')
