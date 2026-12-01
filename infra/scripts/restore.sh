#!/usr/bin/env bash
# Ripristina un backup creato dal servizio "backup": SOSTITUISCE i dati attuali.
# Uso: infra/scripts/restore.sh <db-AAAAMMGG-HHMMSS.dump> [attachments-AAAAMMGG-HHMMSS.tar.gz]
# Authelia e lldap (utenti, gruppi, passkey, segreti) hanno il loro backup: in standalone si ripristinano con
# infra/edge/restore.sh <edge-AAAAMMGG-HHMMSS.tar.gz>, dietro homelab-edge con il suo kit/restore.sh. Un archivio
# authelia-* delle versioni fino alla M42 si estrae a mano (docs/backup.md).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
ENV_FILE="${ENV_FILE:-$ROOT/infra/.env.production}"
COMPOSE=(docker compose -f "$ROOT/infra/docker-compose.yml" --env-file "$ENV_FILE")

dump="${1:?Indica il file .dump da ripristinare}"
[[ -f "$dump" ]] || { echo "File non trovato: $dump" >&2; exit 1; }
archive="${2:-}"
if [[ -n "$archive" && ! -f "$archive" ]]; then echo "File non trovato: $archive" >&2; exit 1; fi
case "$(basename "${archive:-x}")" in
  authelia-*|edge-*) echo "$archive è un backup dell'accesso: usa infra/edge/restore.sh (docs/backup.md)." >&2; exit 1 ;;
esac

set -a
# shellcheck disable=SC1090
source "$ENV_FILE"
set +a

read -r -p "I dati attuali di ${DOMAIN} verranno sostituiti. Scrivi RIPRISTINA per continuare: " answer
[[ "$answer" == "RIPRISTINA" ]] || { echo "Annullato."; exit 1; }

echo "Fermo l'API..."
"${COMPOSE[@]}" stop api

echo "Ripristino il database..."
"${COMPOSE[@]}" exec -T postgres pg_restore --clean --if-exists --no-owner -U "$POSTGRES_USER" -d "$POSTGRES_DB" < "$dump"

if [[ -n "$archive" ]]; then
  echo "Ripristino gli allegati..."
  # L'archivio (cartella "attachments") arriva da stdin e si estrae a parte; solo se l'estrazione riesce
  # il contenuto del volume viene sostituito.
  "${COMPOSE[@]}" run --rm --no-deps -T --user root --entrypoint sh api -c '
    set -e
    mkdir -p /tmp/restore
    tar -xzf - -C /tmp/restore
    test -d /tmp/restore/attachments
    find /data/attachments -mindepth 1 -delete
    cp -a /tmp/restore/attachments/. /data/attachments/
    chown -R "$APP_UID" /data/attachments' < "$archive"
fi

echo "Riavvio l'API..."
"${COMPOSE[@]}" start api
echo "Ripristino completato."
