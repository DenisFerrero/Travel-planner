#!/usr/bin/env bash
# Ripristina gli allegati da un backup del servizio "backup": SOSTITUISCE i file attuali.
# Uso: infra/scripts/restore.sh <attachments-AAAAMMGG-HHMMSS.tar.gz>
# Il database si ripristina con homelab-edge, che ne fa il backup (docs/backup.md):
#   python3 database/database.py restore travelplanner <dump>
# Authelia e lldap (utenti, gruppi, passkey, segreti) con il kit/restore.sh di homelab-edge.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
ENV_FILE="${ENV_FILE:-$ROOT/infra/.env.production}"
COMPOSE=(docker compose -f "$ROOT/infra/docker-compose.yml" --env-file "$ENV_FILE")

archive="${1:?Indica il file attachments-....tar.gz da ripristinare}"
[[ -f "$archive" ]] || { echo "File non trovato: $archive" >&2; exit 1; }
case "$(basename "$archive")" in
  authelia-*|edge-*) echo "$archive è un backup dell'accesso: usa kit/restore.sh di homelab-edge (docs/backup.md)." >&2; exit 1 ;;
  *.dump) echo "$archive è un dump del database: si ripristina con homelab-edge, python3 database/database.py restore (docs/backup.md)." >&2; exit 1 ;;
esac

# shellcheck source=lib/env.sh
source "$ROOT/infra/scripts/lib/env.sh"
load_env "$ENV_FILE"

read -r -p "Gli allegati attuali di ${DOMAIN} verranno sostituiti. Scrivi RIPRISTINA per continuare: " answer
[[ "$answer" == "RIPRISTINA" ]] || { echo "Annullato."; exit 1; }

echo "Fermo l'API..."
"${COMPOSE[@]}" stop api

echo "Ripristino gli allegati..."
# L'archivio (cartella "attachments") arriva da stdin e si estrae a parte; solo se l'estrazione riesce il contenuto del
# volume viene sostituito.
"${COMPOSE[@]}" run --rm --no-deps -T --user root --entrypoint sh api -c '
  set -e
  mkdir -p /tmp/restore
  tar -xzf - -C /tmp/restore
  test -d /tmp/restore/attachments
  find /data/attachments -mindepth 1 -delete
  cp -a /tmp/restore/attachments/. /data/attachments/
  chown -R "$APP_UID" /data/attachments' < "$archive"

echo "Riavvio l'API..."
"${COMPOSE[@]}" start api
echo "Ripristino completato."
