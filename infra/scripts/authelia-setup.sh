#!/usr/bin/env bash
# Prepara l'accesso di produzione (Authelia + lldap) in infra/data/authelia:
#   1. genera segreti, chiavi e la configurazione di Authelia (dominio, SMTP e gruppi da .env.production);
#   2. avvia lldap e crea i gruppi di Travel Planner;
#   3. se in .env.production ci sono FIRST_ADMIN_USER e FIRST_ADMIN_EMAIL, crea il primo amministratore e chiede la
#      sua password (vuota = la imposterà da sé con "Password dimenticata?" sulla pagina di accesso).
# Si può rilanciare (es. dopo aver cambiato dominio o SMTP): segreti, utenti e gruppi esistenti restano.
# Poi: infra/scripts/deploy.sh. Vedi docs/accesso.md.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
ENV_FILE="${ENV_FILE:-$ROOT/infra/.env.production}"
DATA="$ROOT/infra/data/authelia"
COMPOSE=(docker compose -f "$ROOT/infra/docker-compose.yml" --env-file "$ENV_FILE")
PY="$(command -v python3 || command -v python)"

if [[ ! -f "$ENV_FILE" ]]; then
  echo "Manca $ENV_FILE: copia infra/.env.production.example e compilalo." >&2
  exit 1
fi
set -a
# shellcheck disable=SC1090
source "$ENV_FILE"
set +a

ACCESS_GROUP="${OIDC_ACCESS_GROUP:-travel-planner}"
ADMIN_GROUP="${OIDC_ADMIN_GROUP:-travel-planner-admin}"

"$PY" "$ROOT/infra/scripts/authelia_config.py" --data-dir "$DATA"
mkdir -p "$DATA/lldap"

echo "Avvio lldap..."
"${COMPOSE[@]}" up -d lldap
container="$("${COMPOSE[@]}" ps -q lldap)"

users=()
if [[ -n "${FIRST_ADMIN_USER:-}" && -n "${FIRST_ADMIN_EMAIL:-}" ]]; then
  users+=(--user "$FIRST_ADMIN_USER:$FIRST_ADMIN_EMAIL:${FIRST_ADMIN_NAME:-$FIRST_ADMIN_USER}:$ACCESS_GROUP,$ADMIN_GROUP")
fi
password_args=()
if [[ ${#users[@]} -gt 0 && -t 0 ]]; then
  read -r -s -p "Password per $FIRST_ADMIN_USER (invio per impostarla dopo via email): " password
  echo
  if [[ -n "$password" ]]; then
    password_args=(--password "$password" --container "$container")
  fi
fi

# lldap è pubblicato solo su 127.0.0.1:17170 della VPS.
"$PY" "$ROOT/infra/scripts/lldap_users.py" --url http://127.0.0.1:17170 \
  --admin-password-file "$DATA/secrets/lldap_admin_password" \
  --group "$ACCESS_GROUP" --group "$ADMIN_GROUP" "${users[@]}" "${password_args[@]}"

# Authelia già avviata: rilegge la configurazione.
if [[ -n "$("${COMPOSE[@]}" ps -q authelia 2>/dev/null)" ]]; then
  "${COMPOSE[@]}" restart authelia >/dev/null
fi

echo
echo "Accesso pronto. Dopo deploy.sh:"
echo "  pagina di accesso:  https://${AUTH_DOMAIN:-auth.$DOMAIN}"
echo "  utenti e gruppi:    https://${USERS_DOMAIN:-utenti.$DOMAIN} (amministratori; poi utente lldap \"admin\","
echo "                      password in $DATA/secrets/lldap_admin_password)"
echo "  segreto del client Immich (docs/foto.md): $DATA/secrets/oidc_client_immich"
