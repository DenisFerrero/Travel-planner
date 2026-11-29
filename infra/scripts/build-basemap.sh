#!/usr/bin/env bash
# Estrae dal basemap mondiale di Protomaps (aggiornato ogni giorno da OpenStreetMap) la zona di una o più regioni
# (BBOX in infra/regions/<nome>.env) e la salva in infra/data/tiles/basemap.pmtiles, servito da Caddy.
# L'app lo usa per disegnare la mappa e, su Android, per scaricare le zone dei viaggi da usare senza rete.
#
# Uso: infra/scripts/build-basemap.sh <regione> [<regione>...]
#   BASEMAP_SOURCE=https://build.protomaps.com/AAAAMMGG.pmtiles   archivio di partenza (predefinito: quello di ieri)
#   BASEMAP_MAXZOOM=15                                           dettaglio massimo (15 = singoli edifici)
#
# Una città con i dintorni occupa qualche decina di MB, una regione italiana qualche centinaio.
# Poi in .env.production: MAP_BASEMAP_URL=/tiles/basemap.pmtiles e deploy.sh.
set -euo pipefail

INFRA="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$INFRA/data/tiles"
source_url="${BASEMAP_SOURCE:-https://build.protomaps.com/$(date -u -d yesterday +%Y%m%d).pmtiles}"
maxzoom="${BASEMAP_MAXZOOM:-15}"

(( $# > 0 )) || { echo "Indica almeno una regione tra: $(ls "$INFRA/regions" | sed 's/\.env$//' | tr '\n' ' ')" >&2; exit 2; }

# Un rettangolo per regione, tutti nello stesso file GeoJSON.
features=()
for region in "$@"; do
  config="$INFRA/regions/$region.env"
  [[ -f "$config" ]] || { echo "Regione sconosciuta: $region (manca $config)" >&2; exit 1; }
  BBOX=""
  # shellcheck disable=SC1090
  source "$config"
  [[ -n "$BBOX" ]] || { echo "Manca BBOX in $config" >&2; exit 1; }
  IFS=, read -r w s e n <<< "$BBOX"
  features+=("{\"type\":\"Feature\",\"properties\":{\"name\":\"$region\"},\"geometry\":{\"type\":\"Polygon\",\"coordinates\":[[[$w,$s],[$e,$s],[$e,$n],[$w,$n],[$w,$s]]]}}")
done

mkdir -p "$OUT"
(IFS=,; echo "{\"type\":\"FeatureCollection\",\"features\":[${features[*]}]}") > "$OUT/regions.geojson"

echo "Estraggo $* da $source_url (fino al livello $maxzoom)..."
docker run --rm -v "$OUT:/out" protomaps/go-pmtiles:v1.31.2 \
  extract "$source_url" /out/basemap.pmtiles.part --region=/out/regions.geojson --maxzoom="$maxzoom"
# Si sostituisce il file solo a estrazione riuscita: Caddy continua a servire quello vecchio fino a qui.
mv "$OUT/basemap.pmtiles.part" "$OUT/basemap.pmtiles"
rm "$OUT/regions.geojson"
echo "Fatto: $(du -h "$OUT/basemap.pmtiles" | cut -f1) in $OUT/basemap.pmtiles."
echo "Se non l'hai già fatto: MAP_BASEMAP_URL=/tiles/basemap.pmtiles in .env.production, poi infra/scripts/deploy.sh."
