"""Tabella degli aeroporti per leggere le carte d'imbarco: codice IATA, nome, città, posizione e fuso.

Fonte: OurAirports (pubblico dominio), https://davidmegginson.github.io/ourairports-data/airports.csv
Solo gli aeroporti con voli di linea. Il fuso si ricava dalla posizione con timezonefinder.

    pip install timezonefinder
    python app/tool/airports.py airports.csv
"""
import csv
import json
import sys
from pathlib import Path

from timezonefinder import TimezoneFinder

OUT = Path(__file__).resolve().parent.parent / "assets" / "airports.json"


def main(source: str) -> None:
    finder = TimezoneFinder()
    airports = {}
    with open(source, encoding="utf-8", newline="") as f:
        for row in csv.DictReader(f):
            code = row["iata_code"].strip()
            if row["scheduled_service"] != "yes" or row["type"] == "closed" or not (len(code) == 3 and code.isascii() and code.isalpha() and code.isupper()):
                continue
            lat, lon = round(float(row["latitude_deg"]), 5), round(float(row["longitude_deg"]), 5)
            zone = finder.timezone_at(lat=lat, lng=lon)
            airports[code] = [row["name"].strip(), row["municipality"].strip(), lat, lon, zone]
    lines = ",\n".join(f"{json.dumps(k)}:{json.dumps(v, ensure_ascii=False, separators=(',', ':'))}" for k, v in sorted(airports.items()))
    OUT.write_text("{\n" + lines + "\n}\n", encoding="utf-8", newline="\n")
    print(f"{len(airports)} aeroporti, {OUT.stat().st_size // 1024} kB")


if __name__ == "__main__":
    main(sys.argv[1])
