#!/usr/bin/env bash
# Accesso di sviluppo: genera la configurazione di Authelia (infra/data/authelia-dev), avvia lldap, Authelia e
# Mailpit e crea gli utenti di prova. Si può rilanciare: segreti e utenti esistenti restano.
#
# Utenti (password "travelplanner-dev"):
#   amministratore  admin@travelplanner.local   gruppi travel-planner e travel-planner-admin
#   bea    bea-42499@example.com       gruppo travel-planner
#   ospite ospite@travelplanner.local  nessun gruppo: Authelia lo fa entrare, Travel Planner no
# Authelia: https://127.0.0.1:9091 (certificato autofirmato da accettare nel browser); lldap: http://localhost:17170.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
DATA="$ROOT/infra/data/authelia-dev"
COMPOSE=(docker compose -f "$ROOT/infra/docker-compose.dev.yml" --env-file "$ROOT/infra/.env")
PY="$(command -v python3 || command -v python)"

"$PY" "$ROOT/infra/scripts/authelia_config.py" --dev --data-dir "$DATA"
mkdir -p "$DATA/lldap"
"${COMPOSE[@]}" up -d mailpit lldap authelia

"$PY" "$ROOT/infra/scripts/lldap_users.py" --url http://localhost:17170 \
  --admin-password-file "$DATA/secrets/lldap_admin_password" \
  --group travel-planner --group travel-planner-admin \
  --user "amministratore:admin@travelplanner.local:Admin Viaggi:travel-planner,travel-planner-admin" \
  --user "bea:bea-42499@example.com:Bea Bianchi:travel-planner" \
  --user "ospite:ospite@travelplanner.local:Ospite Senzagruppo:" \
  --password travelplanner-dev --container travelplanner-dev-lldap-1

# Authelia si riavvia per rileggere la configurazione (cambia solo se è cambiato il modello).
"${COMPOSE[@]}" restart authelia >/dev/null
for _ in $(seq 1 30); do
  if curl -fsSk https://127.0.0.1:9091/api/health >/dev/null 2>&1; then
    echo "Authelia pronta: https://127.0.0.1:9091 (lldap: http://localhost:17170, admin / $(cat "$DATA/secrets/lldap_admin_password"))"
    echo "Segreto del client per l'API: $DATA/secrets/oidc_client_travel_planner"
    exit 0
  fi
  sleep 2
done
echo "Authelia non risponde: ${COMPOSE[*]} logs authelia" >&2
exit 1
