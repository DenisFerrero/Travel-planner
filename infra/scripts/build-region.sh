#!/usr/bin/env bash
# Prepara i dati di percorso per una o più regioni descritte in infra/regions/<nome>.env
# (OSM_URL, GTFS_URLS separati da spazi, TRANSIT_ATTRIBUTION) e ricostruisce Valhalla e il grafo OTP.
#
# Uso: infra/scripts/build-region.sh [--download-only] [--compose <file>] <regione> [<regione>...]
#   es. infra/scripts/build-region.sh torino
#       infra/scripts/build-region.sh --compose infra/docker-compose.dev.yml torino
#
# Tutto si scarica e si costruisce in cartelle a parte (data/valhalla.new, data/otp.new): i dati in uso restano
# finché il nuovo grafo OTP e le nuove tile di Valhalla non sono pronti, e solo allora vengono sostituiti. Se un
# download o una costruzione non riesce, Valhalla e OTP continuano con i dati di prima. Serve spazio su disco per
# due copie.
#
# Più regioni finiscono nello stesso grafo: la RAM di OTP cresce con l'area coperta.
# Estratti OSM: https://download.geofabrik.de (regioni), https://download.bbbike.org (città).
# Feed GTFS: https://mobilitydatabase.org o i siti delle aziende di trasporto.
set -euo pipefail

INFRA="$(cd "$(dirname "$0")/.." && pwd)"
DATA="$INFRA/data"
compose_file="$INFRA/docker-compose.yml"
env_file="${ENV_FILE:-$INFRA/.env.production}"
download_only=false
regions=()

while (( $# > 0 )); do
  case "$1" in
    --download-only) download_only=true ;;
    --compose) compose_file="$2"; shift ;;
    -*) echo "Opzione sconosciuta: $1" >&2; exit 2 ;;
    *) regions+=("$1") ;;
  esac
  shift
done
(( ${#regions[@]} > 0 )) || { echo "Indica almeno una regione tra: $(ls "$INFRA/regions" | sed 's/\.env$//' | tr '\n' ' ')" >&2; exit 2; }
[[ "$compose_file" == *dev* ]] && env_file="$INFRA/.env"

# Cartelle nuove, relative a infra/ come nel compose (VALHALLA_DATA_DIR e OTP_DATA_DIR).
valhalla_new="$DATA/valhalla.new"
otp_new="$DATA/otp.new"

# Toglie una cartella dei dati. Tile e grafo li scrivono i container come root: se l'utente non riesce a cancellarli,
# li cancella un container.
remove_data() {
  [[ -e "$DATA/$1" ]] || return 0
  rm -rf "${DATA:?}/$1" 2>/dev/null || docker run --rm -v "$DATA:/data" debian:bookworm-slim rm -rf "/data/$1"
}

remove_data valhalla.new
remove_data otp.new
mkdir -p "$valhalla_new" "$otp_new"
swapped=false
cleanup() {
  if [[ "$swapped" != true ]]; then
    remove_data valhalla.new || true
    remove_data otp.new || true
    echo "Non riuscito: Valhalla e OTP restano con i dati di prima." >&2
  fi
}
trap cleanup EXIT

attributions=()
for region in "${regions[@]}"; do
  config="$INFRA/regions/$region.env"
  [[ -f "$config" ]] || { echo "Regione sconosciuta: $region (manca $config)" >&2; exit 1; }
  OSM_URL="" GTFS_URLS="" TRANSIT_ATTRIBUTION=""
  # shellcheck disable=SC1090
  source "$config"

  echo "[$region] Scarico l'estratto OSM..."
  curl -fL --retry 3 -o "$valhalla_new/$region.osm.pbf" "$OSM_URL"
  cp "$valhalla_new/$region.osm.pbf" "$otp_new/$region.osm.pbf"

  i=0
  for url in $GTFS_URLS; do
    i=$((i + 1))
    echo "[$region] Scarico il feed GTFS $i..."
    curl -fL --retry 3 -A "TravelPlanner/1.0" -o "$otp_new/$region-$i.gtfs.zip" "$url"
  done
  [[ -n "$TRANSIT_ATTRIBUTION" ]] && attributions+=("$TRANSIT_ATTRIBUTION")
done

# Mette le cartelle nuove al posto di quelle in uso (rinomina: un attimo, sullo stesso disco).
swap() {
  local name
  for name in valhalla otp; do
    remove_data "$name.old"
    if [[ -d "$DATA/$name" ]]; then mv "$DATA/$name" "$DATA/$name.old"; fi
    mv "$DATA/$name.new" "$DATA/$name"
  done
  swapped=true
}

if [[ "$download_only" == true ]]; then
  swap
  remove_data valhalla.old
  remove_data otp.old
  echo "Dati scaricati in $DATA."
else
  COMPOSE=(docker compose -f "$compose_file" --env-file "$env_file")
  echo "Costruisco il grafo OTP (alcuni minuti)..."
  OTP_DATA_DIR=./data/otp.new "${COMPOSE[@]}" --profile routing-build run --rm otp-build
  [[ -s "$otp_new/graph.obj" ]] || { echo "OTP non ha scritto graph.obj." >&2; exit 1; }

  echo "Costruisco le tile di Valhalla (alcuni minuti)..."
  # Stesso servizio del compose, ma senza servire: costruisce le tile ed esce.
  VALHALLA_DATA_DIR=./data/valhalla.new "${COMPOSE[@]}" --profile routing run --rm --no-deps -e serve_tiles=False valhalla
  if [[ ! -s "$valhalla_new/valhalla_tiles.tar" ]] && [[ -z "$(find "$valhalla_new/valhalla_tiles" -name '*.gph' -print -quit 2>/dev/null)" ]]; then
    echo "Valhalla non ha scritto le tile." >&2
    exit 1
  fi

  swap
  echo "Riavvio Valhalla e OTP con i dati nuovi..."
  "${COMPOSE[@]}" --profile routing up -d --force-recreate valhalla otp
  remove_data valhalla.old
  remove_data otp.old
fi

if (( ${#attributions[@]} > 0 )); then
  joined="$(IFS='; '; echo "${attributions[*]}")"
  echo
  echo "Attribuzione da mostrare per gli orari (TRANSIT_ATTRIBUTION in $(basename "$env_file")):"
  echo "  $joined"
fi
[[ "$download_only" == true ]] || echo "Fatto. Ricorda di attivarli nell'API: VALHALLA_ENABLED=true, TRANSIT_ENABLED=true (poi deploy.sh)."
