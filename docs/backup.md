# Backup e ripristino

Ogni notte alle `BACKUP_HOUR` (fuso `TZ`) il servizio `backup` salva in `BACKUP_DIR`:

- il dump del database, `db-AAAAMMGG-hhmmss.dump`;
- l'archivio degli allegati, `attachments-AAAAMMGG-hhmmss.tar.gz`.

Authelia e lldap hanno un backup a parte, quello di homelab-edge ([Accesso](#accesso)).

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
    Un backup sulla stessa macchina non protegge da un guasto del disco o della VPS. La copia fuori dal server di
    homelab-edge (restic, cifrata) copia anche `infra/backups`: è il campo `backup` di `infra/edge/service.toml`. Se
    `BACKUP_DIR` è un'altra cartella, cambiarlo anche lì.

## Accesso

Utenti, gruppi, password e passkey stanno in lldap e Authelia, che sono di homelab-edge: il suo backup notturno
salva in `kit/backups` un archivio `edge-AAAAMMGG-hhmmss.tar.gz` (database di lldap e di Authelia, segreti) e
l'esito in `last-backup.json` (guida di homelab-edge, "Backup e ripristino"). La pagina
[Stato del sistema](produzione.md#stato-del-sistema) lo mostra nella voce **Backup dell'accesso** (gruppo Accesso),
con la cartella montata in sola lettura nell'API.

## Backup immediato

```bash
docker compose -f infra/docker-compose.yml --env-file infra/.env.production run --rm backup now
```

## Ripristino

```bash
infra/scripts/restore.sh infra/backups/db-20270410-030000.dump infra/backups/attachments-20270410-030000.tar.gz
```

Lo script chiede conferma, ferma l'API, sostituisce database e allegati e la riavvia. L'archivio degli allegati è
facoltativo: senza, si ripristina solo il database.

Il database si ripristina dal container del backup con l'account dedicato ([Database](produzione.md#database)), nel
PostgreSQL condiviso di homelab-edge: tutto tranne l'estensione PostGIS e la sua tabella `spatial_ref_sys`, che sono
del superutente e sono già nel database.

L'accesso si ripristina in homelab-edge, con il suo `kit/restore.sh` (sua guida, "Backup e ripristino"). Gli archivi
`edge-*.tar.gz` del kit copiato in Travel Planner (M43–M44) si ripristinano allo stesso modo; quelli `authelia-*.tar.gz`
fino alla M42 contengono la cartella `authelia/` (`secrets/`, `lldap/`, `config/db.sqlite3`), da copiare in
homelab-edge come nella sua guida "Migrazione dei progetti".

Se si ripristina un backup fatto con una versione precedente dell'app, fissare prima `IMAGE_TAG` a quella
versione: all'avvio l'API più recente aggiornerebbe di nuovo lo schema.
