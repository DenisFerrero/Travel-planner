#!/usr/bin/env bash
# Backup notturno di database, allegati e dati di Authelia e lldap in /backups, con cancellazione dei più vecchi di BACKUP_KEEP_DAYS giorni.
#   backup.sh       resta in attesa e fa il backup ogni giorno alle BACKUP_HOUR
#   backup.sh now   fa subito un backup ed esce
set -euo pipefail

BACKUP_HOUR="${BACKUP_HOUR:-3}"
BACKUP_KEEP_DAYS="${BACKUP_KEEP_DAYS:-14}"

log() { echo "$(date -Is) $*"; }

backup() {
  local stamp
  stamp="$(date +%Y%m%d-%H%M%S)"
  # Formato custom di pg_dump: compresso, si ripristina con pg_restore (anche solo in parte).
  pg_dump --format=custom --file="/backups/db-$stamp.dump.part"
  mv "/backups/db-$stamp.dump.part" "/backups/db-$stamp.dump"
  tar -czf "/backups/attachments-$stamp.tar.gz.part" -C /data attachments
  mv "/backups/attachments-$stamp.tar.gz.part" "/backups/attachments-$stamp.tar.gz"
  # Utenti e gruppi (lldap), sessioni e chiavi di Authelia e i segreti con cui sono cifrati: senza la chiave di
  # cifratura il database di Authelia non si può più leggere. Database SQLite piccoli e scritti di rado.
  if [[ -d /data/authelia ]]; then
    tar -czf "/backups/authelia-$stamp.tar.gz.part" -C /data authelia
    mv "/backups/authelia-$stamp.tar.gz.part" "/backups/authelia-$stamp.tar.gz"
  fi
  find /backups -maxdepth 1 \( -name 'db-*.dump' -o -name 'attachments-*.tar.gz' -o -name 'authelia-*.tar.gz' \) -mtime +"$BACKUP_KEEP_DAYS" -delete
  rm -f /backups/*.part
  log "Backup completato: db-$stamp.dump, attachments-$stamp.tar.gz, authelia-$stamp.tar.gz"
}

if [[ "${1:-}" == "now" ]]; then
  backup
  exit 0
fi

log "Backup programmati ogni giorno alle $BACKUP_HOUR:00, conservati $BACKUP_KEEP_DAYS giorni."
while true; do
  now="$(date +%s)"
  next="$(date -d "today $BACKUP_HOUR:00" +%s)"
  if (( next <= now )); then next="$(date -d "tomorrow $BACKUP_HOUR:00" +%s)"; fi
  sleep $(( next - now ))
  # Un errore (es. database momentaneamente giù) non ferma i backup dei giorni successivi.
  backup || log "Backup non riuscito: si riprova domani. Controllare con: docker compose logs backup"
done
