#!/usr/bin/env bash
# Pubblica o aggiorna l'installazione di produzione: scarica le immagini di app web e API da GitHub Container
# Registry e avvia i servizi, Authelia e lldap compresi (le migrazioni del database partono da sole). Dopo, gli
# aggiornamenti li fa Watchtower. La prima volta serve infra/scripts/authelia-setup.sh.
# Uso: infra/scripts/deploy.sh [--build] [--routing] [--geocoding]
#   --build      compila le immagini in locale dai sorgenti invece di scaricarle (es. modifiche non pubblicate)
#   --routing    avvia anche Valhalla e OpenTripPlanner
#   --geocoding  avvia anche Photon, la ricerca dei luoghi self-hosted
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
ENV_FILE="${ENV_FILE:-$ROOT/infra/.env.production}"
COMPOSE=(docker compose -f "$ROOT/infra/docker-compose.yml" --env-file "$ENV_FILE")

build=false
profiles=()
images=(api caddy)
for arg in "$@"; do
  case "$arg" in
    --build) build=true ;;
    --routing) profiles+=(--profile routing) ;;
    --geocoding) profiles+=(--profile geocoding); images+=(photon) ;;
    *) echo "Opzione sconosciuta: $arg" >&2; exit 2 ;;
  esac
done

if [[ ! -f "$ENV_FILE" ]]; then
  echo "Manca $ENV_FILE: copia infra/.env.production.example e compilalo." >&2
  exit 1
fi
set -a
# shellcheck disable=SC1090
source "$ENV_FILE"
set +a

if [[ ! -f "$ROOT/infra/data/authelia/config/configuration.yml" ]]; then
  echo "Manca la configurazione dell'accesso: esegui prima infra/scripts/authelia-setup.sh." >&2
  exit 1
fi

case "${BACKUP_DIR:-./backups}" in
  /*) mkdir -p "$BACKUP_DIR" ;;
  *) mkdir -p "$ROOT/infra/${BACKUP_DIR:-./backups}" ;;
esac

if [[ "$build" == true ]]; then
  echo "Compilo le immagini dai sorgenti..."
  "${COMPOSE[@]}" "${profiles[@]}" build "${images[@]}"
else
  echo "Scarico le immagini..."
  "${COMPOSE[@]}" "${profiles[@]}" pull
fi
echo "Avvio i servizi..."
"${COMPOSE[@]}" "${profiles[@]}" up -d --no-build --remove-orphans

echo "Attendo che l'API sia pronta..."
for _ in $(seq 1 30); do
  if curl -fsS "https://$DOMAIN/health/ready" >/dev/null 2>&1; then
    echo "Pronto: https://$DOMAIN"
    exit 0
  fi
  sleep 5
done
echo "L'API non risponde ancora su https://$DOMAIN/health/ready. Controlla: ${COMPOSE[*]} logs api caddy" >&2
exit 1
