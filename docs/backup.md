# Backup e ripristino

Ogni notte alle `BACKUP_HOUR` (fuso `TZ`) il servizio `backup` salva in `BACKUP_DIR`:

- il dump del database, `db-AAAAMMGG-hhmmss.dump`;
- l'archivio degli allegati, `attachments-AAAAMMGG-hhmmss.tar.gz`.

Authelia e lldap hanno un backup a parte, quello del kit di homelab-edge ([Accesso](#accesso)).

Le [foto](foto.md) non sono in questi archivi: stanno in Immich, che ha il suo backup (vedi
[Foto con Immich](foto.md#backup)).

Nell'archivio degli allegati ogni viaggio ha una cartella `<numero> - <nome del viaggio>` (lo stesso nome
dell'album delle [foto](foto.md)), con `Receipt/` per gli scontrini (i file collegati a una spesa) e `Documents/`
per tutti gli altri; ogni file tiene il suo nome con un pezzo del suo id, per esempio
`12 - Roma in primavera/Receipt/scontrino bar (0193ab12).jpg`. Quando il viaggio cambia nome, o un file passa da
documento a scontrino, l'API sposta i file entro pochi secondi (e ricontrolla tutto ogni 30 minuti); i file salvati
prima di questa versione in `trips/<id del viaggio>/` si spostano al primo avvio. Il database dice dove sta ogni
file, quindi un backup preso durante uno spostamento si ripristina comunque: al primo avvio l'API rimette a posto
quello che non è nella cartella giusta. Backup e ripristino copiano la cartella degli allegati intera, quindi non
dipendono da questa struttura.

Alla fine di ogni backup, riuscito o no, `backup.sh` scrive l'esito in `BACKUP_DIR/last-backup.json`: la pagina
[Stato del sistema](produzione.md#stato-del-sistema) mostra l'età dell'ultimo backup e, se l'ultimo non è riuscito,
il messaggio di errore (es. `pg_dump: ... password authentication failed`). Un archivio degli allegati con un file
cambiato durante la copia (`tar` esce con 1) vale comunque come backup riuscito.

Tiene `BACKUP_KEEP_DAYS` giorni (predefinito 14). Il backup avviene un'ora prima del controllo degli
aggiornamenti di Watchtower, così prima di ogni migrazione del database c'è una copia recente.

Dopo l'[eliminazione di un account](accesso.md#eliminare-un-account) i suoi dati restano nei backup più vecchi
finché non scadono: ripristinando uno di quei backup l'account torna com'era, e va eliminato di nuovo.

!!! tip "Copia fuori dalla VPS"
    Un backup sulla stessa macchina non protegge da un guasto del disco o della VPS: copiare la cartella anche
    su uno storage esterno, ad esempio con `rclone` o `restic` da cron.

## Accesso

Utenti, gruppi, password e passkey stanno in lldap e Authelia, che sono del kit di homelab-edge. In
[standalone](produzione.md#modalita) il servizio `edge-backup` salva ogni notte alle `EDGE_BACKUP_HOUR` in
`EDGE_BACKUP_DIR` (predefinita `infra/edge/backups`) un archivio `edge-AAAAMMGG-hhmmss.tar.gz` e lo tiene
`EDGE_BACKUP_KEEP_DAYS` giorni:

- `lldap/users.db`: utenti, gruppi e password cifrate;
- `authelia/db.sqlite3`: passkey, sessioni, identificativi degli utenti per i servizi;
- `secrets/`: chiavi e segreti, compresa la chiave che cifra il database di Authelia (senza, il database non si legge
  più) e quella che firma i token;
- `authelia/configuration.yml`.

I database si copiano con l'API di SQLite, quindi la copia è coerente anche con i servizi accesi. L'archivio contiene
segreti: la copia fuori dalla VPS va cifrata (es. `restic`). Dietro homelab-edge il backup è quello di homelab-edge.

L'esito dell'ultimo backup va in `last-backup.json` nella stessa cartella: la pagina
[Stato del sistema](produzione.md#stato-del-sistema) lo mostra nella voce **Backup dell'accesso** (gruppo Accesso),
letta da `ACCESS_BACKUP_DIR`; dietro homelab-edge si indica lì la sua cartella dei backup.

## Backup immediato

```bash
docker compose -f infra/docker-compose.yml --env-file infra/.env.production run --rm backup now
docker compose -f infra/docker-compose.yml --env-file infra/.env.production run --rm edge-backup now   # accesso, standalone
```

## Ripristino

```bash
infra/scripts/restore.sh infra/backups/db-20270410-030000.dump infra/backups/attachments-20270410-030000.tar.gz
```

Lo script chiede conferma, ferma l'API, sostituisce database e allegati e la riavvia. L'archivio degli allegati è
facoltativo: senza, si ripristina solo il database.

Il database si ripristina dal container del backup con l'account dedicato ([Database](produzione.md#database)), sia
in standalone sia nel PostgreSQL condiviso di homelab-edge: tutto tranne l'estensione PostGIS e la sua tabella
`spatial_ref_sys`, che sono del superutente e sono già nel database.

L'accesso si ripristina con lo script del kit, in standalone:

```bash
EDGE_ENV_FILE=infra/.env.production EDGE_COMPOSE_FILE=infra/docker-compose.yml \
  infra/edge/restore.sh infra/edge/backups/edge-20270410-030000.tar.gz
```

Ferma Authelia e lldap, sposta i dati attuali in `infra/edge/data/prod.prima-del-ripristino-<data>` (non cancella
niente), estrae l'archivio, rigenera la configurazione dal `.env.production` attuale e riavvia. Serve anche per
portare l'accesso da standalone a homelab-edge e viceversa. Su una VPS con un altro dominio, dopo il ripristino
rilanciare `infra/scripts/authelia-setup.sh` e `deploy.sh` (le passkey vanno registrate di nuovo: sono legate al
dominio).

Gli archivi `authelia-*.tar.gz` delle versioni fino alla M42 contengono la cartella `authelia/` (`secrets/`,
`lldap/`, `config/db.sqlite3`): con `tar -xzf <archivio> -C infra/data` tornano in `infra/data/authelia` e
`infra/scripts/authelia-setup.sh` li sposta nel kit (se `infra/edge/data/prod` non c'è ancora) come in
un aggiornamento ([Accesso con Authelia](accesso.md#da-una-versione-fino-alla-m42)).

Se si ripristina un backup fatto con una versione precedente dell'app, fissare prima `IMAGE_TAG` a quella
versione: all'avvio l'API più recente aggiornerebbe di nuovo lo schema.
