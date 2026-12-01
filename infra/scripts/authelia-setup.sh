#!/usr/bin/env bash
# Prepara o aggiorna l'accesso di produzione in modalità standalone (Traefik, Authelia e lldap del kit di
# homelab-edge, infra/edge): segreti e configurazione in infra/edge/data/prod, gruppi in lldap, primo amministratore
# (FIRST_ADMIN_* in .env.production). Si può rilanciare: segreti, utenti, passkey e gruppi esistenti restano.
# Dietro homelab-edge (EDGE_EXTERNAL=true) non serve: Travel Planner si aggiunge lì (docs/accesso.md).
#
# Installazioni fino alla M42 (Authelia e lldap in infra/data/authelia, Caddy sulle porte 80 e 443): la prima volta
# lo script ferma i vecchi servizi e sposta i dati nel kit, così utenti, password, passkey e segreti restano.
# Poi: infra/scripts/deploy.sh. Vedi docs/accesso.md.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
export EDGE_ENV_FILE="${ENV_FILE:-$ROOT/infra/.env.production}"
export EDGE_COMPOSE_FILE="$ROOT/infra/docker-compose.yml"
OLD="$ROOT/infra/data/authelia"
NEW="$ROOT/infra/edge/data/prod"

if [[ ! -f "$EDGE_ENV_FILE" ]]; then
  echo "Manca $EDGE_ENV_FILE: copia infra/.env.production.example e compilalo." >&2
  exit 1
fi

PY="$(command -v python3 || command -v python)"
external="$("$PY" "$ROOT/infra/edge/edge.py" get EDGE_EXTERNAL false)"

if [[ "$external" != "true" && -d "$OLD/secrets" && ! -d "$NEW/secrets" ]]; then
  echo "Sposto l'accesso di prima ($OLD) nel kit ($NEW)..."
  # Database SQLite fermi durante la copia; Caddy libera le porte 80 e 443 per Traefik.
  docker compose -f "$EDGE_COMPOSE_FILE" --env-file "$EDGE_ENV_FILE" --profile standalone stop caddy authelia lldap || true
  mkdir -p "$NEW/authelia"
  cp -a "$OLD/secrets" "$NEW/secrets"
  if [[ -d "$OLD/lldap" ]]; then cp -a "$OLD/lldap" "$NEW/lldap"; fi
  if [[ -f "$OLD/config/db.sqlite3" ]]; then cp -a "$OLD/config/db.sqlite3" "$NEW/authelia/db.sqlite3"; fi
  echo "Fatto. I dati di prima restano in $OLD: cancellarli dopo aver verificato l'accesso."
fi

exec "$ROOT/infra/edge/setup.sh"
