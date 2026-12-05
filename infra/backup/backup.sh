#!/usr/bin/env bash
# Backup notturno degli allegati in /backups, con la stessa conservazione dei dump del database di homelab-edge:
#   attachments-AAAAMMGG-HHMMSS.tar.gz           ultimi BACKUP_KEEP_DAYS giorni
#   weekly/attachments-...tar.gz                 copia del lunedì, ultime BACKUP_KEEP_WEEKLY
#   monthly/attachments-...tar.gz                copia del giorno 1, ultime BACKUP_KEEP_MONTHLY
# Le copie settimanali e mensili sono collegamenti fisici allo stesso archivio: non occupano spazio finché c'è anche
# quello giornaliero. Il database lo salva homelab-edge (database/backups, con il controllo di integrità) alle 03:30:
# gli allegati vengono dopo (BACKUP_TIME, 03:45), così ogni file del dump della stessa notte è nell'archivio
# (docs/backup.md#ripristino-coerente). Authelia e lldap li salva il kit di homelab-edge.
#   backup.sh       resta in attesa e fa il backup ogni giorno alle BACKUP_TIME (HH:MM, fuso TZ)
#   backup.sh now   fa subito un backup ed esce
# L'esito dell'ultimo backup va in /backups/last-backup.json: lo legge la pagina Stato del sistema dell'API.
set -euo pipefail

BACKUP_TIME="${BACKUP_TIME:-03:45}"
BACKUP_KEEP_DAYS="${BACKUP_KEEP_DAYS:-14}"
BACKUP_KEEP_WEEKLY="${BACKUP_KEEP_WEEKLY:-4}"
BACKUP_KEEP_MONTHLY="${BACKUP_KEEP_MONTHLY:-6}"

log() { echo "$(date -Is) $*"; }

[[ "$BACKUP_TIME" =~ ^([01][0-9]|2[0-3]):[0-5][0-9]$ ]] || { log "BACKUP_TIME=$BACKUP_TIME: serve un orario HH:MM"; exit 2; }
for n in BACKUP_KEEP_DAYS BACKUP_KEEP_WEEKLY BACKUP_KEEP_MONTHLY; do
  [[ "${!n}" =~ ^[0-9]+$ ]] || { log "$n=${!n}: serve un numero"; exit 2; }
done

# Stringa JSON: senza caratteri di controllo, con \ e " protetti.
json_string() { printf '"%s"' "$(printf '%s' "$1" | tr -d '\000-\037' | sed 's/\\/\\\\/g; s/"/\\"/g')"; }

write_status() {
  local ok="$1" error="${2:-}"
  printf '{"time":"%s","ok":%s,"error":%s}\n' "$(date -Is)" "$ok" "$( [[ -n "$error" ]] && json_string "$error" || echo null )" \
    > /backups/last-backup.json.tmp
  mv /backups/last-backup.json.tmp /backups/last-backup.json
}

# Copia (collegamento fisico) dell'archivio in una cartella, tenendo solo le ultime $3.
keep_copy() {
  local archive="$1" folder="$2" keep="$3"
  mkdir -p "$folder" || return 1
  ln -f "$archive" "$folder/$(basename "$archive")" || return 1
  find "$folder" -maxdepth 1 -name 'attachments-*.tar.gz' | sort -r | tail -n +"$((keep + 1))" | xargs -r rm -f --
}

# Ogni passo controlla il proprio esito: chiamata dentro un "if", la funzione non si fermerebbe da sola con set -e.
backup() {
  local stamp archive
  stamp="$(date +%Y%m%d-%H%M%S)"
  archive="/backups/attachments-$stamp.tar.gz"
  # File in ordine di nome e gzip --rsyncable: da una notte all'altra l'archivio cambia solo dove cambiano i file, e la
  # copia fuori dal server (restic di homelab-edge) carica solo quelle parti invece dell'archivio intero.
  # tar esce con 1 se un file cambia mentre lo legge (es. una foto caricata in quel momento): il backup vale lo stesso.
  tar --sort=name --use-compress-program='gzip --rsyncable' -cf "$archive.part" -C /data attachments || [[ $? -eq 1 ]] || return 1
  mv "$archive.part" "$archive" || return 1
  if [[ "$(date +%u)" == 1 ]] && (( BACKUP_KEEP_WEEKLY > 0 )); then keep_copy "$archive" /backups/weekly "$BACKUP_KEEP_WEEKLY" || return 1; fi
  if [[ "$(date +%d)" == 01 ]] && (( BACKUP_KEEP_MONTHLY > 0 )); then keep_copy "$archive" /backups/monthly "$BACKUP_KEEP_MONTHLY" || return 1; fi
  find /backups -maxdepth 1 -name 'attachments-*.tar.gz' -mtime +"$BACKUP_KEEP_DAYS" -delete
  rm -f /backups/*.part
  log "Backup completato: attachments-$stamp.tar.gz"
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

log "Backup programmati ogni giorno alle $BACKUP_TIME, conservati $BACKUP_KEEP_DAYS giorni ($BACKUP_KEEP_WEEKLY settimanali, $BACKUP_KEEP_MONTHLY mensili)."
while true; do
  now="$(date +%s)"
  next="$(date -d "today $BACKUP_TIME" +%s)"
  if (( next <= now )); then next="$(date -d "tomorrow $BACKUP_TIME" +%s)"; fi
  sleep $(( next - now ))
  # Un errore (es. disco pieno) non ferma i backup dei giorni successivi.
  run_backup || log "Si riprova domani."
done
