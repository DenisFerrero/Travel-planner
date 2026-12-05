#!/usr/bin/env bash
# Pubblica o aggiorna l'installazione di produzione: scarica le immagini di app web e API da GitHub Container
# Registry e avvia i servizi (le migrazioni del database partono da sole). Ingresso, accesso, database e
# aggiornamenti sono di homelab-edge, che deve essere già avviato con Travel Planner dichiarato (docs/produzione.md).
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
# shellcheck source=lib/env.sh
source "$ROOT/infra/scripts/lib/env.sh"
load_env "$ENV_FILE"
# I profili scritti con --profile sostituirebbero COMPOSE_PROFILES del .env (es. "routing"): si sommano.
IFS=',' read -ra env_profiles <<< "${COMPOSE_PROFILES:-}"
for profile in "${env_profiles[@]}"; do
  [[ -n "$profile" ]] && profiles+=(--profile "$profile")
done

# homelab-edge: reti di Traefik e del database condiviso, segreto del client per Travel Planner.
if ! docker network inspect edge >/dev/null 2>&1; then
  echo "La rete edge non c'è: installa e avvia prima homelab-edge (kit/setup.sh, docs/produzione.md)." >&2
  exit 1
fi
db_network="${DATABASE_NETWORK:-homelab-db}"
if ! docker network inspect "$db_network" >/dev/null 2>&1; then
  echo "La rete $db_network non c'è: avvia prima il database di homelab-edge (python3 database/database.py setup)." >&2
  exit 1
fi
edge_dir="${HOMELAB_EDGE_DIR:-../../homelab-edge}"
[[ "$edge_dir" == /* ]] || edge_dir="$ROOT/infra/$edge_dir"
secret="${OIDC_CLIENT_SECRET_FILE:-$edge_dir/kit/data/prod/secrets/oidc_client_travel_planner}"
[[ "$secret" == /* ]] || secret="$ROOT/infra/$secret"
secret_dir="$(dirname "$secret")"
# Cartella dei segreti di root (kit/setup.sh con sudo) e deploy.sh da un altro utente: il file non si vede da qui,
# lo monta Docker.
if [[ -d "$secret_dir" && ! -x "$secret_dir" ]]; then
  :
elif [[ ! -f "$secret" ]]; then
  echo "Manca il segreto del client $secret: dichiara Travel Planner in homelab-edge (include di" >&2
  echo "infra/edge/service.toml in services.toml) e lancia il suo kit/setup.sh. Altra cartella: HOMELAB_EDGE_DIR." >&2
  exit 1
fi

# Password dell'account dedicato: il file generato da homelab-edge (database.py setup), montato così com'è.
db_secret="${POSTGRES_PASSWORD_FILE:-$edge_dir/database/data/secrets/db_${POSTGRES_DB:-travelplanner}}"
[[ "$db_secret" == /* ]] || db_secret="$ROOT/infra/$db_secret"
db_secret_dir="$(dirname "$db_secret")"
if [[ -d "$db_secret_dir" && ! -x "$db_secret_dir" ]]; then
  :
elif [[ ! -f "$db_secret" ]]; then
  echo "Manca la password del database $db_secret: lancia python3 database/database.py setup in homelab-edge." >&2
  exit 1
fi

# Segreti dell'API come file (mai nelle variabili d'ambiente dei container, che si leggono dall'API di Docker): la
# cartella è chiusa agli altri utenti, i file li apre Docker e l'API (non root) li legge. Si generano una volta sola:
# cambiarli chiuderebbe tutte le sessioni (JWT) e invaliderebbe i link firmati e quelli del calendario (pepe).
secrets_dir="${SECRETS_DIR:-./secrets}"
[[ "$secrets_dir" == /* ]] || secrets_dir="$ROOT/infra/$secrets_dir"
mkdir -p "$secrets_dir"
chmod 700 "$secrets_dir"
write_secret() {
  local name="$1" generate="$2" path="$secrets_dir/$1"
  if [[ ! -f "$path" ]]; then
    if [[ "$generate" == true ]]; then
      openssl rand -base64 48 | tr -d '\n' > "$path"
    else
      : > "$path"
    fi
  fi
  chmod 644 "$path"
}
write_secret jwt_signing_key true
write_secret hash_pepper true
write_secret photos_api_key false
# Progetto Firebase delle notifiche push su Android (docs/notifiche-push.md): vuoti finché non li copi qui.
write_secret fcm_service_account.json false
write_secret google-services.json false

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
# OpenTripPlanner non carica un grafo costruito con un'altra versione (si riavvierebbe di continuo e i mezzi pubblici
# tornerebbero stimati): con il profilo routing si confronta la versione del grafo con quella dell'immagine.
if printf '%s\n' "${profiles[@]}" | grep -qx routing; then
  otp_dir="${OTP_DATA_DIR:-./data/otp}"
  [[ "$otp_dir" == /* ]] || otp_dir="$ROOT/infra/$otp_dir"
  if [[ -f "$otp_dir/graph.obj" ]]; then
    # Il file inizia con "OpenTripPlannerGraph;0000277;": il numero è la versione del formato.
    graph_version="$(head -c 64 "$otp_dir/graph.obj" | tr -c 'A-Za-z0-9;' '\n' | head -n 1 | cut -d';' -f2 | sed 's/^0*//' || true)"
    otp_version="$("${COMPOSE[@]}" "${profiles[@]}" run --rm --no-deps -T otp --version 2>/dev/null \
      | sed -n 's/.*ser\.ver\.id: *\([0-9]*\).*/\1/p' | tail -n 1 || true)"
    if [[ -n "$graph_version" && -n "$otp_version" && "$graph_version" != "$otp_version" ]]; then
      echo "Il grafo di OpenTripPlanner ($otp_dir/graph.obj) è di un'altra versione di OTP (formato $graph_version," >&2
      echo "l'immagine vuole il $otp_version): ricostruiscilo e poi rilancia deploy.sh." >&2
      echo "  infra/scripts/build-region.sh ${REGIONS:-<regione>}" >&2
      exit 1
    fi
  fi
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
echo "L'API non risponde ancora su https://$DOMAIN/health/ready. Controlla: ${COMPOSE[*]} logs api caddy traefik" >&2
exit 1
