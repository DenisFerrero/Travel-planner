#!/usr/bin/env bash
# Pubblica o aggiorna l'installazione di produzione:
#  1. compila l'app web con l'API sullo stesso dominio (serve Flutter: altrimenti copiare app/build/web già pronta);
#  2. ricostruisce l'immagine dell'API e avvia i servizi (le migrazioni del database partono da sole).
# Uso: infra/scripts/deploy.sh [--skip-web] [--routing]
#   --skip-web  non ricompila l'app web (es. sulla VPS senza Flutter, con app/build/web copiata a mano)
#   --routing   avvia anche Valhalla e OpenTripPlanner
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
ENV_FILE="${ENV_FILE:-$ROOT/infra/.env.production}"
COMPOSE=(docker compose -f "$ROOT/infra/docker-compose.yml" --env-file "$ENV_FILE")

skip_web=false
profiles=()
for arg in "$@"; do
  case "$arg" in
    --skip-web) skip_web=true ;;
    --routing) profiles+=(--profile routing) ;;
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

if [[ "$skip_web" == false ]]; then
  echo "Compilo l'app web..."
  (cd "$ROOT/app" && flutter build web --release \
    --dart-define=API_BASE_URL= \
    --dart-define="MAP_TILE_URL=${MAP_TILE_URL:-}" \
    --dart-define="MAP_ATTRIBUTION=${MAP_ATTRIBUTION:-}")
fi
if [[ ! -f "$ROOT/app/build/web/index.html" ]]; then
  echo "Manca app/build/web: compilala con Flutter o copiala sulla VPS prima di avviare." >&2
  exit 1
fi

case "${BACKUP_DIR:-./backups}" in
  /*) mkdir -p "$BACKUP_DIR" ;;
  *) mkdir -p "$ROOT/infra/${BACKUP_DIR:-./backups}" ;;
esac
echo "Avvio i servizi..."
"${COMPOSE[@]}" "${profiles[@]}" up -d --build --remove-orphans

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
