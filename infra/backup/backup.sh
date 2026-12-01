#!/usr/bin/env bash
# Backup notturno di database, allegati e dati di Authelia e lldap in /backups, con cancellazione dei più vecchi di BACKUP_KEEP_DAYS giorni.
#   backup.sh       resta in attesa e fa il backup ogni giorno alle BACKUP_HOUR
#   backup.sh now   fa subito un backup ed esce
# L'esito dell'ultimo backup va in /backups/last-backup.json: lo legge la pagina Stato del sistema dell'API.
set -euo pipefail

BACKUP_HOUR="${BACKUP_HOUR:-3}"
BACKUP_KEEP_DAYS="${BACKUP_KEEP_DAYS:-14}"

log() { echo "$(date -Is) $*"; }

# Stringa JSON: senza caratteri di controllo, con \ e " protetti.
json_string() { printf '"%s"' "$(printf '%s' "$1" | tr -d '\000-\037' | sed 's/\\/\\\\/g; s/"/\\"/g')"; }

write_status() {
  local ok="$1" error="${2:-}"
  printf '{"time":"%s","ok":%s,"error":%s}\n' "$(date -Is)" "$ok" "$( [[ -n "$error" ]] && json_string "$error" || echo null )" \
    > /backups/last-backup.json.tmp
  mv /backups/last-backup.json.tmp /backups/last-backup.json
}

# Ogni passo controlla il proprio esito: chiamata dentro un "if", la funzione non si fermerebbe da sola con set -e.
backup() {
  local stamp
  stamp="$(date +%Y%m%d-%H%M%S)"
  # Formato custom di pg_dump: compresso, si ripristina con pg_restore (anche solo in parte).
  pg_dump --format=custom --file="/backups/db-$stamp.dump.part" || return 1
  mv "/backups/db-$stamp.dump.part" "/backups/db-$stamp.dump" || return 1
  # tar esce con 1 se un file cambia mentre lo legge (es. una foto caricata in quel momento): il backup vale lo stesso.
  tar -czf "/backups/attachments-$stamp.tar.gz.part" -C /data attachments || [[ $? -eq 1 ]] || return 1
  mv "/backups/attachments-$stamp.tar.gz.part" "/backups/attachments-$stamp.tar.gz" || return 1
  # Utenti e gruppi (lldap), sessioni e chiavi di Authelia e i segreti con cui sono cifrati: senza la chiave di
  # cifratura il database di Authelia non si può più leggere. Database SQLite piccoli e scritti di rado.
  if [[ -d /data/authelia ]]; then
    tar -czf "/backups/authelia-$stamp.tar.gz.part" -C /data authelia || [[ $? -eq 1 ]] || return 1
    mv "/backups/authelia-$stamp.tar.gz.part" "/backups/authelia-$stamp.tar.gz" || return 1
  fi
  find /backups -maxdepth 1 \( -name 'db-*.dump' -o -name 'attachments-*.tar.gz' -o -name 'authelia-*.tar.gz' \) -mtime +"$BACKUP_KEEP_DAYS" -delete
  rm -f /backups/*.part
  log "Backup completato: db-$stamp.dump, attachments-$stamp.tar.gz, authelia-$stamp.tar.gz"
}

run_backup() {
  local errors
  errors="$(mktemp)"
  if backup 2>"$errors"; then
    cat "$errors" >&2
    write_status true
  else
    cat "$errors" >&2
    rm -f /backups/*.part
    write_status false "$(grep -v '^\s*$' "$errors" | tail -n 1)"
    log "Backup non riuscito. Controllare con: docker compose logs backup"
    rm -f "$errors"
    return 1
  fi
  rm -f "$errors"
}

if [[ "${1:-}" == "now" ]]; then
  run_backup
  exit $?
fi

log "Backup programmati ogni giorno alle $BACKUP_HOUR:00, conservati $BACKUP_KEEP_DAYS giorni."
while true; do
  now="$(date +%s)"
  next="$(date -d "today $BACKUP_HOUR:00" +%s)"
  if (( next <= now )); then next="$(date -d "tomorrow $BACKUP_HOUR:00" +%s)"; fi
  sleep $(( next - now ))
  # Un errore (es. database momentaneamente giù) non ferma i backup dei giorni successivi.
  run_backup || log "Si riprova domani."
done
