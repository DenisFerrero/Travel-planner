# Backup e ripristino

I dati di Travel Planner hanno tre backup notturni, ognuno con il suo ripristino:

| Cosa | Chi fa il backup | Dove | Ripristino |
|---|---|---|---|
| database (viaggi, luoghi, spese, account...) | homelab-edge | `database/backups/travelplanner` di homelab-edge | `python3 database/database.py restore` ([Database](#database)) |
| allegati (scontrini e documenti) | servizio `backup` di Travel Planner | `BACKUP_DIR` (`infra/backups`) | `infra/scripts/restore.sh` ([Allegati](#allegati)) |
| accesso (Authelia e lldap) | kit di homelab-edge | `kit/backups` di homelab-edge | `kit/restore.sh` ([Accesso](#accesso)) |

Le [foto](foto.md) non sono in questi archivi: stanno in Immich, che ha il suo backup (vedi
[Foto con Immich](foto.md#backup)).

La pagina [Stato del sistema](produzione.md#stato-del-sistema) mostra tutti e tre: età e dimensione dell'ultimo
backup e, se non è riuscito, il messaggio di errore. I backup avvengono prima del controllo degli aggiornamenti di
Watchtower (alle 4:00), così prima di ogni migrazione del database c'è una copia recente.

Dopo l'[eliminazione di un account](accesso.md#eliminare-un-account) i suoi dati restano nei backup più vecchi
finché non scadono: ripristinando uno di quei backup l'account torna com'era, e va eliminato di nuovo.

!!! tip "Copia fuori dalla VPS"
    Un backup sulla stessa macchina non protegge da un guasto del disco o della VPS. La copia fuori dal server di
    homelab-edge (restic, cifrata) copia i suoi backup (database e accesso) e anche `infra/backups` e i
    [segreti](produzione.md#segreti) di `infra/secrets`: è il campo `backup` di `infra/edge/service.toml`. Se
    `BACKUP_DIR` o `SECRETS_DIR` sono altre cartelle, cambiarlo anche lì e rilanciare `python3 offsite/offsite.py
    setup` in homelab-edge. Su un server nuovo i segreti vanno rimessi in `infra/secrets` **prima** del primo
    `deploy.sh`, che altrimenti ne genera di nuovi: con una chiave dei token nuova tutti devono rientrare, con un pepe
    nuovo i link del calendario già dati non funzionano più.

## Database

Il database sta nel PostgreSQL condiviso di homelab-edge, che ne fa il backup ogni notte (sua guida, "Backup del
database"): dump in `database/backups/travelplanner/` (`daily/`, `weekly/`, `monthly/`) ed esito in
`last-backup.json`. Una volta alla settimana controlla anche l'integrità del database in uso (`pg_amcheck`) e scrive
l'esito in `last-check.json`. Se un backup o un controllo non riesce, il monitoraggio di homelab-edge scrive agli
amministratori.

La cartella è montata in sola lettura nell'API: la voce **Backup del database** della pagina Stato del sistema
(gruppo Server) è gialla se l'ultimo backup ha più di 26 ore o il controllo di integrità più di 8 giorni, rossa se il
backup ha più di 52 ore o se backup o controllo non sono riusciti (con il messaggio).

Fino alla M47 il dump lo faceva Travel Planner (`infra/backups/db-*.dump`): quei file restano finché non scadono
(`BACKUP_KEEP_DAYS`) e si ripristinano allo stesso modo.

### Ripristinare il database

Nella cartella di homelab-edge:

```bash
python3 database/database.py restore travelplanner database/backups/travelplanner/daily/<file>.dump
```

Prima di sostituire il database chiede conferma (`--yes` per non chiederla). Con `--into <nome>` il dump finisce
in un database nuovo, per guardarlo senza toccare quello in uso. Durante il ripristino conviene fermare l'API:

```bash
C="docker compose -f infra/docker-compose.yml --env-file infra/.env.production"
$C stop api      # nella cartella di Travel Planner
# ... ripristino in homelab-edge ...
$C start api
```

Se si ripristina un backup fatto con una versione precedente dell'app, fissare prima `IMAGE_TAG` a quella
versione: all'avvio l'API più recente aggiornerebbe di nuovo lo schema.

## Allegati

Ogni notte alle `BACKUP_HOUR` (fuso `TZ`) il servizio `backup` salva in `BACKUP_DIR` l'archivio degli allegati,
`attachments-AAAAMMGG-hhmmss.tar.gz`, e tiene `BACKUP_KEEP_DAYS` giorni (predefinito 14). Il servizio legge solo il
volume degli allegati: non ha rete né accesso al database.

Nell'archivio ogni viaggio ha una cartella `<numero> - <nome del viaggio>` (lo stesso nome dell'album delle
[foto](foto.md)), con `Receipt/` per gli scontrini (i file collegati a una spesa) e `Documents/` per tutti gli altri;
ogni file tiene il suo nome con un pezzo del suo id, per esempio
`12 - Roma in primavera/Receipt/scontrino bar (0193ab12).jpg`. Quando il viaggio cambia nome, o un file passa da
documento a scontrino, l'API sposta i file entro pochi secondi (e ricontrolla tutto ogni 30 minuti); i file salvati
prima di questa versione in `trips/<id del viaggio>/` si spostano al primo avvio. Il database dice dove sta ogni
file, quindi un backup preso durante uno spostamento si ripristina comunque: al primo avvio l'API rimette a posto
quello che non è nella cartella giusta. Backup e ripristino copiano la cartella degli allegati intera, quindi non
dipendono da questa struttura.

Alla fine di ogni backup, riuscito o no, `backup.sh` scrive l'esito in `BACKUP_DIR/last-backup.json`: la voce
**Backup degli allegati** della pagina Stato del sistema mostra l'età dell'ultimo archivio e, se l'ultimo backup non
è riuscito, il messaggio di errore (es. `tar: ... No space left on device`). Un archivio con un file cambiato durante
la copia (`tar` esce con 1) vale comunque come backup riuscito.

### Backup immediato

```bash
docker compose -f infra/docker-compose.yml --env-file infra/.env.production run --rm backup now
```

### Ripristinare gli allegati

```bash
infra/scripts/restore.sh infra/backups/attachments-20270410-030000.tar.gz
```

Lo script chiede conferma, ferma l'API, sostituisce gli allegati e la riavvia. Database e allegati si ripristinano
separatamente: per tornare a una notte precisa, usare il dump e l'archivio della stessa notte.

## Accesso

Utenti, gruppi, password e passkey stanno in lldap e Authelia, che sono di homelab-edge: il suo backup notturno
salva in `kit/backups` un archivio `edge-AAAAMMGG-hhmmss.tar.gz` (database di lldap e di Authelia, segreti) e
l'esito in `last-backup.json` (guida di homelab-edge, "Backup e ripristino"). La pagina
[Stato del sistema](produzione.md#stato-del-sistema) lo mostra nella voce **Backup dell'accesso** (gruppo Accesso),
con la cartella montata in sola lettura nell'API. Si ripristina con il `kit/restore.sh` di homelab-edge.
