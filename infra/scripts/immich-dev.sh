#!/usr/bin/env bash
# Prepara Immich di sviluppo (profilo "photos" di infra/docker-compose.dev.yml) per le foto dei viaggi:
#   1. crea l'amministratore di Immich, che fa da utente di servizio (viaggi@travelplanner.local);
#   2. crea in Immich gli utenti con le email del database di sviluppo, così gli album si condividono anche lì;
#   3. crea una chiave API e la salva nei segreti utente dell'API (dotnet user-secrets, fuori dal repository)
#      insieme a Photos:Enabled e Photos:BaseUrl;
#   4. se c'è l'Authelia di sviluppo (infra/scripts/auth-dev.sh), attiva in Immich l'accesso con OpenID Connect:
#      pulsante "Accedi con Authelia", stessi utenti di Travel Planner, collegati per email;
#   5. attiva il modello di archiviazione con la cartella dell'album (vedi docs/foto.md).
# Si può rilanciare: utenti già presenti restano, la chiave API viene sostituita.
#
#   docker compose -f infra/docker-compose.dev.yml --env-file infra/.env --profile photos up -d
#   infra/scripts/immich-dev.sh                 # utenti presi dal database di sviluppo
#   infra/scripts/immich-dev.sh a@x.it b@y.it   # oppure queste email
#
# Password di tutti gli utenti Immich creati: travelplanner-dev (solo sviluppo).
set -euo pipefail

URL="${IMMICH_URL:-http://localhost:2283}"
SERVICE_EMAIL="viaggi@travelplanner.local"
PASSWORD="travelplanner-dev"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
API_PROJECT="$ROOT/backend/src/TravelPlanner.Api"

json() { python -c "import json,sys; print(json.load(sys.stdin)$1)"; }

echo "Attendo Immich su $URL..."
curl -sf --retry 40 --retry-delay 3 --retry-connrefused --retry-all-errors "$URL/api/server/ping" >/dev/null

# 1. Amministratore = utente di servizio (la prima registrazione riesce solo su un Immich vuoto).
curl -s -o /dev/null -X POST "$URL/api/auth/admin-sign-up" -H 'Content-Type: application/json' \
  -d "{\"email\":\"$SERVICE_EMAIL\",\"password\":\"$PASSWORD\",\"name\":\"Travel Planner\"}" || true
TOKEN=$(curl -sf -X POST "$URL/api/auth/login" -H 'Content-Type: application/json' \
  -d "{\"email\":\"$SERVICE_EMAIL\",\"password\":\"$PASSWORD\"}" | json "['accessToken']")
AUTH=(-H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json')

# 2. Utenti dei partecipanti.
if [ $# -gt 0 ]; then
  EMAILS="$*"
else
  EMAILS=$(docker exec travelplanner-dev-postgres-1 psql -U "${POSTGRES_USER:-travelplanner}" -d "${POSTGRES_DB:-travelplanner}" \
    -At -c "select email from users where is_active" 2>/dev/null || true)
fi
EXISTING=$(curl -sf "${AUTH[@]}" "$URL/api/admin/users" | python -c "import json,sys; print('\n'.join(u['email'] for u in json.load(sys.stdin)))")
for email in $EMAILS; do
  if grep -qix "$email" <<<"$EXISTING"; then
    echo "Utente Immich già presente: $email"
  else
    curl -sf -o /dev/null "${AUTH[@]}" -X POST "$URL/api/admin/users" \
      -d "{\"email\":\"$email\",\"password\":\"$PASSWORD\",\"name\":\"${email%%@*}\"}"
    echo "Utente Immich creato: $email"
  fi
done

# 3. Chiave API (sostituisce quella creata da un'esecuzione precedente).
for id in $(curl -sf "${AUTH[@]}" "$URL/api/api-keys" | python -c "import json,sys; print(' '.join(k['id'] for k in json.load(sys.stdin) if k['name']=='travel-planner-dev'))"); do
  curl -sf -o /dev/null "${AUTH[@]}" -X DELETE "$URL/api/api-keys/$id"
done
KEY=$(curl -sf "${AUTH[@]}" -X POST "$URL/api/api-keys" -d '{"name":"travel-planner-dev","permissions":["all"]}' | json "['secret']")

dotnet user-secrets set "Photos:Enabled" "true" --project "$API_PROJECT" >/dev/null
dotnet user-secrets set "Photos:BaseUrl" "$URL" --project "$API_PROJECT" >/dev/null
dotnet user-secrets set "Photos:ApiKey" "$KEY" --project "$API_PROJECT" >/dev/null

# 4. Accesso con Authelia. Immich (nel container) e il browser raggiungono Authelia allo stesso indirizzo,
#    host.docker.internal:9091, che è anche l'issuer dei token.
AUTHELIA_SECRET="${HOMELAB_EDGE_DIR:-$ROOT/../homelab-edge}/kit/data/dev/secrets/oidc_client_immich"
if [ -f "$AUTHELIA_SECRET" ]; then
  ISSUER="${IMMICH_OAUTH_ISSUER:-https://host.docker.internal:9091}"
  curl -sf "${AUTH[@]}" "$URL/api/system-config" | python -c "
import json, sys
config = json.load(sys.stdin)
oauth = config['oauth']
oauth.update({
    'enabled': True,
    'issuerUrl': sys.argv[1],
    'clientId': 'immich',
    'clientSecret': open(sys.argv[2], encoding='utf-8').read().strip(),
    # Scope "immich": ruolo in Immich (immich_role) dal gruppo immich-admin di lldap.
    'scope': 'openid email profile immich',
    'buttonText': 'Accedi con Authelia',
    'autoRegister': True,
    'autoLaunch': False,
    'mobileOverrideEnabled': False,
})
if 'roleClaim' in oauth:
    oauth['roleClaim'] = 'immich_role'
# Authelia vuole il segreto nel corpo della richiesta (client_secret_post), se questa versione di Immich lo chiede.
if 'tokenEndpointAuthMethod' in oauth:
    oauth['tokenEndpointAuthMethod'] = 'client_secret_post'
print(json.dumps(config))
" "$ISSUER" "$AUTHELIA_SECRET" | curl -sf -o /dev/null "${AUTH[@]}" -X PUT "$URL/api/system-config" -d @-
  echo "Accesso con Authelia attivo in Immich (issuer $ISSUER)."
fi

# 5. Modello di archiviazione: le foto di un album nella cartella dell'album ("12 - Roma in primavera"), le altre per
#    data, come consigliato in docs/foto.md.
curl -sf "${AUTH[@]}" "$URL/api/system-config" | python -c "
import json, sys
config = json.load(sys.stdin)
config['storageTemplate'].update({
    'enabled': True,
    'template': '{{#if album}}{{album}}{{else}}{{y}}/{{y}}-{{MM}}-{{dd}}{{/if}}/{{filename}}',
})
print(json.dumps(config))
" | curl -sf -o /dev/null "${AUTH[@]}" -X PUT "$URL/api/system-config" -d @-
echo "Modello di archiviazione attivo: cartella dell'album, altrimenti per data."

echo "Foto attive nell'API di sviluppo (segreti utente di TravelPlanner.Api): riavviare l'API."
echo "Immich: $URL, accesso come $SERVICE_EMAIL o con le email dei partecipanti, password $PASSWORD."
