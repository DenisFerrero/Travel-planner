#!/usr/bin/env bash
# Ripristina un backup creato dal servizio "backup": SOSTITUISCE i dati attuali.
# Uso: infra/scripts/restore.sh <db-AAAAMMGG-HHMMSS.dump> [attachments-AAAAMMGG-HHMMSS.tar.gz] [authelia-AAAAMMGG-HHMMSS.tar.gz]
# L'archivio authelia-* contiene utenti e gruppi (lldap), sessioni e segreti di Authelia: serve per ripartire su
# una VPS nuova; i file si riconoscono dal nome, l'ordine dei due archivi non conta.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
ENV_FILE="${ENV_FILE:-$ROOT/infra/.env.production}"
COMPOSE=(docker compose -f "$ROOT/infra/docker-compose.yml" --env-file "$ENV_FILE")

dump="${1:?Indica il file .dump da ripristinare}"
[[ -f "$dump" ]] || { echo "File non trovato: $dump" >&2; exit 1; }
archive=""
auth_archive=""
for file in "${@:2}"; do
  [[ -f "$file" ]] || { echo "File non trovato: $file" >&2; exit 1; }
  case "$(basename "$file")" in
    authelia-*) auth_archive="$file" ;;
    *) archive="$file" ;;
  esac
done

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

if [[ -n "$auth_archive" ]]; then
  echo "Ripristino Authelia e lldap..."
  "${COMPOSE[@]}" stop authelia lldap
  # Come per gli allegati: si sostituisce la cartella solo se l'archivio si estrae per intero. Da root, perché
  # i dati di lldap appartengono all'utente del suo container.
  mkdir -p "$ROOT/infra/data"
  "${COMPOSE[@]}" run --rm --no-deps -T --entrypoint sh -v "$ROOT/infra/data:/target" backup -c '
    set -e
    mkdir -p /tmp/restore
    tar -xzf - -C /tmp/restore
    test -f /tmp/restore/authelia/config/configuration.yml
    rm -rf /target/authelia
    cp -a /tmp/restore/authelia /target/authelia' < "$auth_archive"
  "${COMPOSE[@]}" up -d authelia lldap
fi

echo "Riavvio l'API..."
"${COMPOSE[@]}" start api
echo "Ripristino completato."
