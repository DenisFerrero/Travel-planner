#!/usr/bin/env bash
# Pubblica o aggiorna l'installazione di produzione: scarica le immagini di app web e API da GitHub Container
# Registry e avvia i servizi (le migrazioni del database partono da sole). Ingresso, accesso, database e
# aggiornamenti sono di homelab-edge, che deve essere già avviato con Travel Planner dichiarato (docs/produzione.md).
# Uso: infra/scripts/deploy.sh [--build] [--routing] [--skip-db-backup]
#   --build           compila le immagini in locale dai sorgenti invece di scaricarle (es. modifiche non pubblicate)
#   --routing         avvia anche Valhalla e OpenTripPlanner
#   --skip-db-backup  aggiorna l'API senza il backup del database fatto subito prima (sconsigliato)
# Se l'API cambia immagine (e quindi può applicare migrazioni), prima di riavviarla chiede al servizio
# database-backup di homelab-edge un dump fresco del database: senza, l'aggiornamento si ferma.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
ENV_FILE="${ENV_FILE:-$ROOT/infra/.env.production}"
COMPOSE=(docker compose -f "$ROOT/infra/docker-compose.yml" --env-file "$ENV_FILE")

build=false
db_backup=true
profiles=()
images=(api caddy)
for arg in "$@"; do
  case "$arg" in
    --build) build=true ;;
    --skip-db-backup) db_backup=false ;;
    --routing) profiles+=(--profile routing) ;;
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
# L'indirizzo dei client vale solo se lo dice Traefik, riconosciuto dal suo indirizzo fisso sulla rete edge. Con un
# altro indirizzo tutti risulterebbero lo stesso client, e il limite sugli accessi varrebbe per tutti insieme.
proxy="${TRAEFIK_ADDRESS:-10.213.0.2}"
if ! docker network inspect --format '{{range .Containers}}{{println .IPv4Address}}{{end}}' edge | grep -qF "$proxy/"; then
  echo "Sulla rete edge nessuno ha l'indirizzo di Traefik, $proxy: aggiorna e avvia homelab-edge (docker compose up -d;" >&2
  echo "la sua guida, \"Indirizzo fisso di Traefik\"). Con un altro indirizzo: TRAEFIK_ADDRESS nel .env.production." >&2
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

backup_dir="${BACKUP_DIR:-./backups}"
[[ "$backup_dir" == /* ]] || backup_dir="$ROOT/infra/$backup_dir"
if [[ ! -d "$backup_dir" ]]; then
  mkdir -p "$backup_dir"
  # L'API, senza privilegi, ne elenca i file per Stato del sistema: aperta anche con un umask stretto (gli archivi no).
  chmod 755 "$backup_dir"
fi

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

# Un'API nuova applica le migrazioni all'avvio: prima un dump fresco del database, dal servizio database-backup di
# homelab-edge (lo stesso dei backup notturni, con la stessa conservazione e il ripristino con database.py restore).
# Con l'immagine invariata non serve, e nemmeno alla prima installazione: la si riconosce dal volume degli allegati,
# che resta anche dopo "docker compose down", non dal container.
if ! api_container="$("${COMPOSE[@]}" ps -a -q api)"; then
  echo "Docker non risponde: non so se c'è già un'installazione, mi fermo prima di toccare il database." >&2
  exit 1
fi
if ! volumes="$(docker volume ls -q --filter label=com.docker.compose.project=travelplanner --filter label=com.docker.compose.volume=attachments)"; then
  echo "Docker non elenca i volumi: non so se c'è già un'installazione, mi fermo prima di toccare il database." >&2
  exit 1
fi
if [[ -n "$api_container" || -n "$volumes" ]]; then
  running_id=""
  new_id=""
  if [[ -n "$api_container" ]]; then
    api_image="$("${COMPOSE[@]}" config --images api | head -n 1)"
    running_id="$(docker inspect --format '{{.Image}}' "$api_container" 2>/dev/null || true)"
    new_id="$(docker image inspect --format '{{.Id}}' "$api_image" 2>/dev/null || true)"
  fi
  if [[ -n "$running_id" && "$running_id" == "$new_id" ]]; then
    echo "API invariata: nessun backup del database prima dell'avvio."
  elif [[ "$db_backup" == false ]]; then
    echo "ATTENZIONE: aggiorno l'API (con le eventuali migrazioni) senza un backup fresco del database (--skip-db-backup)." >&2
  else
    db_name="${POSTGRES_DB:-travelplanner}"
    backup_container="$(docker ps -q --filter label=com.docker.compose.project=homelab-edge \
      --filter label=com.docker.compose.service=database-backup | head -n 1)"
    if [[ -z "$backup_container" ]]; then
      echo "Il servizio database-backup di homelab-edge non è avviato: senza un backup fresco non aggiorno l'API" >&2
      echo "(le migrazioni cambiano il database). Avvialo (docker compose up -d in homelab-edge) o rilancia con" >&2
      echo "--skip-db-backup se hai già un backup recente." >&2
      exit 1
    fi
    echo "L'API cambia versione: backup del database $db_name prima dell'avvio (database-backup di homelab-edge)..."
    if ! docker exec "$backup_container" sh /scripts/backup.sh now "$db_name"; then
      echo "Backup del database non riuscito (docker logs $backup_container): l'API resta quella di prima." >&2
      echo "Risolvi e rilancia, oppure usa --skip-db-backup se hai un altro backup recente." >&2
      exit 1
    fi
  fi
fi

echo "Avvio i servizi..."
"${COMPOSE[@]}" "${profiles[@]}" up -d --no-build --remove-orphans

# Docker non guarda dentro i file montati: un segreto cambiato (chiave di Immich, Firebase, firma dei token) non fa
# ricreare il container, e l'API continuerebbe con quello letto all'avvio. Se l'impronta non è quella dell'ultimo
# avvio l'API si ricrea.
fingerprint_file="$secrets_dir/.applied"
fingerprint="$(for file in "$secrets_dir"/{jwt_signing_key,hash_pepper,photos_api_key,fcm_service_account.json,google-services.json} "$secret" "$db_secret"; do
  if [[ -r "$file" ]]; then sha256sum < "$file"; else echo "-"; fi
done | sha256sum | cut -d' ' -f1)"
if [[ "$(cat "$fingerprint_file" 2>/dev/null || true)" != "$fingerprint" ]]; then
  if [[ -n "$api_container" ]]; then
    echo "I segreti sono cambiati dall'ultimo avvio: ricreo l'API."
    "${COMPOSE[@]}" "${profiles[@]}" up -d --no-build --no-deps --force-recreate api
  fi
  (umask 077; echo "$fingerprint" > "$fingerprint_file")
fi

# Prontezza in due passi, tutti dal server stesso: prima l'API dal suo container, poi l'intera strada (Traefik, Caddy,
# API) chiamando il Traefik locale con il nome del sito. Così non serve che il router rimandi verso l'interno le
# richieste al proprio indirizzo pubblico (hairpin NAT), che molti router di casa non fanno.
echo "Attendo che l'API sia pronta..."
api_ready() {
  "${COMPOSE[@]}" exec -T api bash -c "exec 3<>/dev/tcp/127.0.0.1/8080 && printf 'GET /health/ready HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n' >&3 && head -n 1 <&3 | grep -q ' 200 '" \
    >/dev/null 2>&1
}
ready=false
for _ in $(seq 1 30); do
  if api_ready; then ready=true; break; fi
  sleep 5
done
if [[ "$ready" == false ]]; then
  echo "L'API non è pronta (/health/ready dal suo container). Controlla: ${COMPOSE[*]} logs api" >&2
  exit 1
fi
# Il certificato di Let's Encrypt alla prima installazione può arrivare dopo qualche decina di secondi.
for _ in $(seq 1 12); do
  if curl -fsS --resolve "$DOMAIN:443:127.0.0.1" "https://$DOMAIN/health/ready" >/dev/null 2>&1; then
    echo "Pronto: https://$DOMAIN"
    exit 0
  fi
  sleep 5
done
echo "L'API è pronta, ma https://$DOMAIN/health/ready non risponde passando dal Traefik locale (127.0.0.1:443)." >&2
echo "Controlla: ${COMPOSE[*]} logs caddy e i log di Traefik in homelab-edge (certificato, etichette, rete edge)." >&2
exit 1
