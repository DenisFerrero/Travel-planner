#!/usr/bin/env bash
# Ripristina gli allegati da un backup del servizio "backup": SOSTITUISCE i file attuali.
# Uso: infra/scripts/restore.sh [--no-copy] [--dump <dump del database>] [<attachments-AAAAMMGG-HHMMSS.tar.gz>]
#   restore.sh --dump <dump>          propone l'archivio della stessa notte del dump di homelab-edge ripristinato
#   restore.sh --dump <dump> <arch.>  confronta le date dei due e avvisa se sono di momenti diversi
#   restore.sh <archivio>             cerca da solo il dump più vicino (se la sua cartella è leggibile)
#   restore.sh                        elenca gli archivi disponibili
# Prima di sostituirli salva gli allegati attuali con un backup (--no-copy per non farlo, es. senza spazio su disco).
# Database e allegati vanno ripristinati dalla stessa notte (docs/backup.md#ripristino-coerente). Il database si
# ripristina con homelab-edge, che ne fa il backup:
#   python3 database/database.py restore travelplanner <dump>
# Authelia e lldap (utenti, gruppi, passkey, segreti) con il kit/restore.sh di homelab-edge.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
ENV_FILE="${ENV_FILE:-$ROOT/infra/.env.production}"
COMPOSE=(docker compose -f "$ROOT/infra/docker-compose.yml" --env-file "$ENV_FILE")

dump=""
archive=""
copy=true
while (( $# > 0 )); do
  case "$1" in
    --dump) dump="${2:?Indica il file del dump dopo --dump}"; shift ;;
    --no-copy) copy=false ;;
    -*) echo "Opzione sconosciuta: $1" >&2; exit 2 ;;
    *) [[ -z "$archive" ]] || { echo "Un solo archivio alla volta." >&2; exit 2; }; archive="$1" ;;
  esac
  shift
done

if [[ -n "$archive" ]]; then
  [[ -f "$archive" ]] || { echo "File non trovato: $archive" >&2; exit 1; }
  case "$(basename "$archive")" in
    edge-*) echo "$archive è un backup dell'accesso: usa kit/restore.sh di homelab-edge (docs/backup.md)." >&2; exit 1 ;;
    *.dump) echo "$archive è un dump del database: si ripristina con homelab-edge, python3 database/database.py restore (docs/backup.md); qui va dopo --dump." >&2; exit 1 ;;
  esac
fi

# shellcheck source=lib/env.sh
source "$ROOT/infra/scripts/lib/env.sh"
load_env "$ENV_FILE"

# Cartelle relative a infra/, come nel compose.
infra_path() { [[ "$1" == /* ]] && echo "$1" || echo "$ROOT/infra/${1#./}"; }
backup_dir="$(infra_path "${BACKUP_DIR:-./backups}")"
edge_dir="${HOMELAB_EDGE_DIR:-../../homelab-edge}"
dump_dir="$(infra_path "${DATABASE_BACKUP_DIR:-$edge_dir/database/backups/${POSTGRES_DB:-travelplanner}}")"

# Momento di un backup dal nome (…-AAAAMMGG-HHMMSS.estensione), in secondi; vuoto se il nome non ha la data.
# Database e allegati scrivono l'ora nello stesso fuso (TZ del server): il confronto vale anche se questo
# terminale ne ha un altro.
stamp_of() {
  local name
  name="$(basename "$1")"
  [[ "$name" =~ -([0-9]{4})([0-9]{2})([0-9]{2})-([0-9]{2})([0-9]{2})([0-9]{2})\. ]] || return 0
  TZ=UTC date -d "${BASH_REMATCH[1]}-${BASH_REMATCH[2]}-${BASH_REMATCH[3]} ${BASH_REMATCH[4]}:${BASH_REMATCH[5]}:${BASH_REMATCH[6]}" +%s
}
when() { TZ=UTC date -d "@$1" '+%d/%m/%Y %H:%M'; }
span() {
  local s=$(( $1 < 0 ? -$1 : $1 ))
  if (( s < 3600 )); then echo "$(( s / 60 )) minuti"
  elif (( s < 172800 )); then echo "$(( s / 3600 )) ore"
  else echo "$(( s / 86400 )) giorni"; fi
}

# Archivi degli allegati (giornalieri, settimanali e mensili; le copie hanno lo stesso nome), dal più vecchio.
list_archives() {
  local folder
  for folder in "$backup_dir" "$backup_dir/weekly" "$backup_dir/monthly"; do
    # Le cartelle settimanali e mensili sono 700, di chi possiede BACKUP_DIR: da un altro utente si saltano.
    if [[ -d "$folder" && -r "$folder" && -x "$folder" ]]; then find "$folder" -maxdepth 1 -name 'attachments-*.tar.gz'; fi
  done | awk -F/ '!seen[$NF]++' | while read -r f; do echo "$(stamp_of "$f") $f"; done | sort -n
}

# Primo elemento di "<momento> <file>" fatto dopo $1 entro un giorno (stessa notte), altrimenti il più vicino.
closest() {
  local target="$1" best="" best_diff="" after=""
  while read -r t f; do
    [[ -n "$t" ]] || continue
    if [[ -z "$after" ]] && (( t >= target && t - target <= 86400 )); then after="$f"; fi
    local d=$(( t > target ? t - target : target - t ))
    if [[ -z "$best_diff" ]] || (( d < best_diff )); then best="$f"; best_diff="$d"; fi
  done
  echo "${after:-$best}"
}

archives="$(list_archives)"
if [[ -z "$archive" && -z "$dump" ]]; then
  echo "Archivi degli allegati in $backup_dir:"
  if [[ -z "$archives" ]]; then echo "  nessuno"; fi
  while read -r t f; do [[ -n "$t" ]] && echo "  $(when "$t")  $f"; done <<< "$archives"
  echo
  echo "Uso: $0 [--dump <dump del database ripristinato>] [<archivio>]"
  echo "Con --dump lo script propone l'archivio della stessa notte del dump (docs/backup.md#ripristino-coerente)."
  exit 2
fi

if [[ -n "$dump" ]]; then
  dump_time="$(stamp_of "$dump")"
  [[ -n "$dump_time" ]] || { echo "Il nome del dump non ha la data (…-AAAAMMGG-HHMMSS.dump): $dump" >&2; exit 1; }
  if [[ -z "$archive" ]]; then
    archive="$(closest "$dump_time" <<< "$archives")"
    [[ -n "$archive" ]] || { echo "Nessun archivio degli allegati in $backup_dir." >&2; exit 1; }
    echo "Archivio proposto per il dump del $(when "$dump_time"): $archive"
  fi
else
  # Dump più vicino all'archivio, se la cartella di homelab-edge si legge da qui (di solito è di root, 700).
  if [[ -r "$dump_dir" && -x "$dump_dir" ]]; then
    archive_time="$(stamp_of "$archive")"
    dumps="$(find "$dump_dir" -name '*.dump' 2>/dev/null | while read -r f; do t="$(stamp_of "$f")"; if [[ -n "$t" ]]; then echo "$t $f"; fi; done | sort -n || true)"
    if [[ -n "$archive_time" && -n "$dumps" ]]; then
      # Il dump della stessa notte è quello subito prima dell'archivio (03:30, gli allegati alle 03:45).
      best="" best_diff=""
      while read -r t f; do
        d=$(( archive_time - t )); (( d < 0 )) && d=$(( -d ))
        if [[ -z "$best_diff" ]] || (( d < best_diff )); then best="$f"; best_diff="$d"; fi
      done <<< "$dumps"
      dump="$best"
      echo "Dump del database più vicino all'archivio: $dump"
      echo "(se hai ripristinato un altro dump, rilancia con --dump <file>)"
    fi
  else
    echo "La cartella dei dump ($dump_dir) non è leggibile da qui: per confrontare le date indica il dump"
    echo "ripristinato con --dump <file> (o lancia lo script con sudo)."
  fi
fi

archive_time="$(stamp_of "$archive")"
echo
if [[ -n "$archive_time" ]]; then
  echo "Allegati: archivio del $(when "$archive_time")  $(basename "$archive")"
else
  echo "Allegati: $(basename "$archive") (nome senza data)"
fi
if [[ -n "$dump" ]]; then
  dump_time="$(stamp_of "$dump")"
  echo "Database: dump del $(when "$dump_time")  $(basename "$dump")"
  if [[ -n "$archive_time" ]]; then
    diff=$(( archive_time - dump_time ))
    if (( diff < 0 )); then
      echo
      echo "ATTENZIONE: gli allegati sono di $(span "$diff") prima del database. I file caricati in quel tempo"
      echo "mancheranno (le spese e i documenti restano, ma senza file): meglio un archivio fatto dopo il dump."
      echo
      echo "Se stai tornando indietro dopo un aggiornamento andato male, NON continuare: gli allegati che ci sono"
      echo "adesso contengono già tutto quello che il dump cita. Basta aver ripristinato il database."
    elif (( diff > 6 * 3600 )); then
      echo
      echo "ATTENZIONE: gli allegati sono di $(span "$diff") dopo il database. I file caricati in quel tempo"
      echo "resteranno sul disco senza una spesa o un documento che li usi."
    fi
    better="$(closest "$dump_time" <<< "$archives")"
    if [[ -n "$better" && "$(basename "$better")" != "$(basename "$archive")" ]]; then
      echo "Archivio più adatto a questo dump (il primo fatto dopo, o il più vicino): $better"
    fi
    if (( diff < 0 || diff > 86400 )); then
      echo "Gli archivi più vecchi di BACKUP_KEEP_DAYS giorni (e delle copie settimanali e mensili) sono nella copia"
      echo "fuori dal server di homelab-edge: lì quello della stessa notte del dump (docs/backup.md#ripristino-coerente)."
    fi
  fi
fi
echo

# Gli archivi sono 600, dell'utente che possiede BACKUP_DIR (quello di deploy.sh).
if [[ ! -r "$archive" ]]; then
  echo "Non riesco a leggere $archive (archivi 600, di chi possiede la cartella dei backup): lancia lo script con quell'utente o con sudo." >&2
  exit 1
fi

read -r -p "Gli allegati attuali di ${DOMAIN} verranno sostituiti. Scrivi RIPRISTINA per continuare: " answer
[[ "$answer" == "RIPRISTINA" ]] || { echo "Annullato."; exit 1; }

# Aperto adesso: il backup qui sotto toglie gli archivi scaduti, e potrebbe essere proprio questo.
exec 3< "$archive"

echo "Fermo l'API..."
# "up" e non "start": riparte con la versione scritta adesso in IMAGE_TAG, non con quella del container di prima.
start_api() { "${COMPOSE[@]}" up -d --no-build --no-deps api; }
trap 'echo "Ripristino NON riuscito. Riavvio l'"'"'API con gli allegati che ci sono..." >&2; start_api || echo "L'"'"'API non riparte: infra/scripts/deploy.sh" >&2' EXIT
"${COMPOSE[@]}" stop api

if [[ "$copy" == true ]]; then
  echo "Salvo gli allegati attuali in $backup_dir..."
  if ! "${COMPOSE[@]}" run --rm --no-deps -T backup now < /dev/null; then
    echo "Copia degli allegati attuali non riuscita: non sostituisco niente (--no-copy per farne a meno)." >&2
    exit 1
  fi
fi

echo "Ripristino gli allegati..."
# L'archivio (cartella "attachments") arriva da stdin e si estrae a parte, nello stesso volume (.restore); solo se
# l'estrazione riesce il contenuto del volume viene sostituito. Con l'utente dell'API, senza privilegi né capability
# (come nel compose): i file estratti sono già suoi.
"${COMPOSE[@]}" run --rm --no-deps -T --entrypoint sh api -c '
  set -e
  cd /data/attachments
  trap "rm -rf /data/attachments/.restore" EXIT
  rm -rf .restore
  mkdir .restore
  tar -xzf - -C .restore
  test -d .restore/attachments
  find . -mindepth 1 -maxdepth 1 ! -name .restore -exec rm -rf {} +
  find .restore/attachments -mindepth 1 -maxdepth 1 -exec mv {} . \;' <&3
trap - EXIT

echo "Riavvio l'API..."
start_api
echo "Ripristino completato. Al riavvio l'API rimette nella cartella giusta i file che il database cerca altrove"
echo "(viaggi rinominati tra i due backup)."
