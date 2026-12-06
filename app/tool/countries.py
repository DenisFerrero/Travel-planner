"""Paesi per i documenti di viaggio (M51c), da dati pubblici che non cambiano spesso.

- Server: `ZoneCountries.cs`, il paese (ISO 3166) di ogni fuso IANA, da `zone.tab` del database dei fusi (pacchetto
  Python `tzdata`). Il server ricava il fuso dalla posizione (GeoTimeZone) e da lì il paese, senza servizi esterni.
- App: `lib/core/countries.dart`, i nomi dei paesi in italiano, inglese e spagnolo (CLDR, pacchetto Python `babel`).

Uso: pip install tzdata babel && python app/tool/countries.py
"""
from pathlib import Path

import tzdata
from babel import Locale

ROOT = Path(__file__).resolve().parents[2]
TAB = Path(tzdata.__file__).parent / 'zoneinfo'


def rows(name):
    for line in (TAB / name).read_text(encoding='utf-8').splitlines():
        if line and not line.startswith('#'):
            yield line.split('\t')


zones = sorted((r[2], r[0]) for r in rows('zone.tab'))
codes = sorted(r[0] for r in rows('iso3166.tab'))

cs = ROOT / 'backend/src/TravelPlanner.Application/Trips/ZoneCountries.cs'
lines = [
    '// Generato da app/tool/countries.py (zone.tab del database dei fusi IANA): non modificare a mano.',
    'namespace TravelPlanner.Application.Trips;',
    '',
    '/// <summary>Paese (ISO 3166-1 alpha-2) di ogni fuso IANA.</summary>',
    'public static class ZoneCountries',
    '{',
    '    private static readonly Dictionary<string, string> Map = new()',
    '    {',
]
lines += [f'        ["{zone}"] = "{code}",' for zone, code in zones]
lines += [
    '    };',
    '',
    '    /// <summary>Paese del fuso; null se non si conosce (es. "Etc/UTC").</summary>',
    '    public static string? Of(string zone) => Map.GetValueOrDefault(zone);',
    '}',
    '',
]
cs.write_text('\n'.join(lines), encoding='utf-8', newline='\n')


def dart(text):
    return "'" + text.replace('\\', '\\\\').replace("'", "\\'") + "'"


names = {lang: Locale(lang).territories for lang in ('it', 'en', 'es')}
out = [
    '// Generato da app/tool/countries.py (nomi CLDR): non modificare a mano.',
    "import 'l10n.dart';",
    '',
    '/// Codici ISO 3166-1 alpha-2 dei paesi.',
    'const countryCodes = [' + ', '.join(f"'{c}'" for c in codes) + '];',
    '',
    '/// Nome del paese nella lingua dell\'app; il codice se non si conosce.',
    'String countryName(String code) => (_names[currentLanguage] ?? _names[\'it\']!)[code] ?? code;',
    '',
    'const _names = <String, Map<String, String>>{',
]
for lang, territories in names.items():
    out.append(f"  '{lang}': {{")
    for c in codes:
        out.append(f"    '{c}': {dart(territories.get(c, c))},")
    out.append('  },')
out += ['};', '']
(ROOT / 'app/lib/core/countries.dart').write_text('\n'.join(out), encoding='utf-8', newline='\n')
print(len(zones), 'fusi,', len(codes), 'paesi')
