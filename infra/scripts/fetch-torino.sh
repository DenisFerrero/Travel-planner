#!/usr/bin/env bash
# Scarica i dati della regione di prova (Torino) per Valhalla e OpenTripPlanner.
#  - OSM: estratto BBBike della città (aggiornato settimanalmente, ODbL)
#  - GTFS: feed GTT (licenza GTT: uso non commerciale, attribuzione a gtt.to.it)
# Uso: infra/scripts/fetch-torino.sh   (poi vedi infra/README.md per build e avvio)
set -euo pipefail

DATA_DIR="$(cd "$(dirname "$0")/.." && pwd)/data"
OSM_URL="https://download.bbbike.org/osm/bbbike/Turin/Turin.osm.pbf"
GTFS_URL="https://www.gtt.to.it/open_data/gtt_gtfs.zip"

mkdir -p "$DATA_DIR/otp" "$DATA_DIR/valhalla"

echo "Scarico l'estratto OSM di Torino..."
curl -fL --retry 3 -o "$DATA_DIR/valhalla/torino.osm.pbf" "$OSM_URL"
cp "$DATA_DIR/valhalla/torino.osm.pbf" "$DATA_DIR/otp/torino.osm.pbf"

echo "Scarico il feed GTFS GTT..."
curl -fL --retry 3 -A "TravelPlanner/1.0" -o "$DATA_DIR/otp/gtt-gtfs.zip" "$GTFS_URL"

# Il grafo OTP va ricostruito quando cambiano i dati.
rm -f "$DATA_DIR/otp/graph.obj"
echo "Dati pronti in $DATA_DIR"
