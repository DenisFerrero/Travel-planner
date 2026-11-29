#!/usr/bin/env bash
# Prepara i dati di percorso per una o più regioni descritte in infra/regions/<nome>.env
# (OSM_URL, GTFS_URLS separati da spazi, TRANSIT_ATTRIBUTION) e ricostruisce Valhalla e il grafo OTP.
#
# Uso: infra/scripts/build-region.sh [--download-only] [--compose <file>] <regione> [<regione>...]
#   es. infra/scripts/build-region.sh torino
#       infra/scripts/build-region.sh --compose infra/docker-compose.dev.yml torino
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

# I dati precedenti si sostituiscono: le tile Valhalla e il grafo OTP vanno ricostruiti da zero.
rm -rf "$DATA/valhalla" "$DATA/otp"
mkdir -p "$DATA/valhalla" "$DATA/otp"

attributions=()
for region in "${regions[@]}"; do
  config="$INFRA/regions/$region.env"
  [[ -f "$config" ]] || { echo "Regione sconosciuta: $region (manca $config)" >&2; exit 1; }
  OSM_URL="" GTFS_URLS="" TRANSIT_ATTRIBUTION=""
  # shellcheck disable=SC1090
  source "$config"

  echo "[$region] Scarico l'estratto OSM..."
  curl -fL --retry 3 -o "$DATA/valhalla/$region.osm.pbf" "$OSM_URL"
  cp "$DATA/valhalla/$region.osm.pbf" "$DATA/otp/$region.osm.pbf"

  i=0
  for url in $GTFS_URLS; do
    i=$((i + 1))
    echo "[$region] Scarico il feed GTFS $i..."
    curl -fL --retry 3 -A "TravelPlanner/1.0" -o "$DATA/otp/$region-$i.gtfs.zip" "$url"
  done
  [[ -n "$TRANSIT_ATTRIBUTION" ]] && attributions+=("$TRANSIT_ATTRIBUTION")
done

if (( ${#attributions[@]} > 0 )); then
  joined="$(IFS='; '; echo "${attributions[*]}")"
  echo
  echo "Attribuzione da mostrare per gli orari (TRANSIT_ATTRIBUTION in $(basename "$env_file")):"
  echo "  $joined"
fi

if [[ "$download_only" == true ]]; then
  echo "Dati scaricati in $DATA."
  exit 0
fi

COMPOSE=(docker compose -f "$compose_file" --env-file "$env_file")
echo "Costruisco il grafo OTP (alcuni minuti)..."
"${COMPOSE[@]}" --profile routing-build run --rm otp-build
echo "Riavvio Valhalla (ricostruisce le tile al primo avvio) e OTP..."
"${COMPOSE[@]}" --profile routing up -d --force-recreate valhalla otp
echo "Fatto. Ricorda di attivarli nell'API: VALHALLA_ENABLED=true, TRANSIT_ENABLED=true (poi deploy.sh)."
