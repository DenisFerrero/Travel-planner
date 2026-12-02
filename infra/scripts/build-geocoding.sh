#!/usr/bin/env bash
# Prepara il database di Photon, la ricerca dei luoghi self-hosted, per una o più regioni di infra/regions
# (PHOTON_DUMP_URL e PHOTON_COUNTRIES nei file .env), poi riavvia il servizio "photon".
#
# Uso: infra/scripts/build-geocoding.sh [--compose <file>] [<regione>...]
#   senza regioni: quelle di REGIONS nel file di configurazione
#   es. infra/scripts/build-geocoding.sh torino
#       infra/scripts/build-geocoding.sh --compose infra/docker-compose.dev.yml torino
#
# I dump per paese (Italia: circa 600 MB, aggiornati ogni settimana) sono su https://download1.graphhopper.com/public/.
# Photon importa un dump alla volta: regioni dello stesso paese lo condividono; per più paesi serve un dump che li
# contenga tutti (es. un continente) indicato nella prima regione. L'importazione dell'Italia richiede qualche decina
# di minuti; nel frattempo il servizio continua a rispondere con i dati precedenti.
# Per tenere i dati aggiornati basta rilanciarlo (anche da cron): il dump si riscarica solo se è cambiato.
set -euo pipefail

INFRA="$(cd "$(dirname "$0")/.." && pwd)"
# I dump stanno accanto al database, nella cartella montata in /photon.
DUMPS="$INFRA/data/photon/dumps"
compose_file="$INFRA/docker-compose.yml"
env_file="${ENV_FILE:-$INFRA/.env.production}"
regions=()

while (( $# > 0 )); do
  case "$1" in
    --compose) compose_file="$2"; shift ;;
    -*) echo "Opzione sconosciuta: $1" >&2; exit 2 ;;
    *) regions+=("$1") ;;
  esac
  shift
done
[[ "$compose_file" == *dev* && -z "${ENV_FILE:-}" ]] && env_file="$INFRA/.env"

if (( ${#regions[@]} == 0 )) && [[ -f "$env_file" ]]; then
  # shellcheck source=lib/env.sh
  read -r -a regions <<< "$(source "$INFRA/scripts/lib/env.sh"; load_env "$env_file"; echo "${REGIONS:-}")"
fi
(( ${#regions[@]} > 0 )) || { echo "Indica almeno una regione tra: $(ls "$INFRA/regions" | sed 's/\.env$//' | tr '\n' ' ')" >&2; exit 2; }

dump_url=""
countries=()
for region in "${regions[@]}"; do
  config="$INFRA/regions/$region.env"
  [[ -f "$config" ]] || { echo "Regione sconosciuta: $region (manca $config)" >&2; exit 1; }
  PHOTON_DUMP_URL="" PHOTON_COUNTRIES=""
  # shellcheck disable=SC1090
  source "$config"
  [[ -n "$PHOTON_DUMP_URL" ]] || { echo "Manca PHOTON_DUMP_URL in $config" >&2; exit 1; }
  if [[ -z "$dump_url" ]]; then
    dump_url="$PHOTON_DUMP_URL"
  elif [[ "$PHOTON_DUMP_URL" != "$dump_url" ]]; then
    echo "Le regioni usano dump diversi ($dump_url, $PHOTON_DUMP_URL): Photon ne importa uno solo." >&2
    echo "Indica nella prima regione un dump che copra tutti i paesi (es. quello del continente)." >&2
    exit 1
  fi
  IFS=, read -r -a codes <<< "$PHOTON_COUNTRIES"
  countries+=("${codes[@]}")
done
country_list="$(printf '%s\n' "${countries[@]}" | sed '/^$/d' | sort -u | paste -sd, -)"

mkdir -p "$DUMPS"
dump="$DUMPS/$(basename "$dump_url")"
echo "Scarico il dump $(basename "$dump_url") (solo se è cambiato)..."
if [[ -f "$dump" ]]; then
  curl -fL --retry 3 -z "$dump" -o "$dump.part" "$dump_url"
  # Con -z e il file invariato curl non scarica nulla.
  [[ -s "$dump.part" ]] && mv "$dump.part" "$dump" || rm -f "$dump.part"
else
  curl -fL --retry 3 -o "$dump.part" "$dump_url"
  mv "$dump.part" "$dump"
fi

COMPOSE=(docker compose -f "$compose_file" --env-file "$env_file" --profile geocoding)
echo "Importo ${country_list:-tutti i paesi del dump} (può richiedere qualche decina di minuti)..."
"${COMPOSE[@]}" run --rm --no-deps photon import "/photon/dumps/$(basename "$dump")" "$country_list"

echo "Sostituisco il database e riavvio Photon..."
"${COMPOSE[@]}" stop photon >/dev/null 2>&1 || true
"${COMPOSE[@]}" run --rm --no-deps photon swap
"${COMPOSE[@]}" up -d photon
echo "Fatto. Se non l'hai già fatto: GEOCODING_URL=http://photon:2322 in $(basename "$env_file"), poi deploy.sh --geocoding."
