# Produzione e aggiornamenti

Su una VPS con Docker, dietro **homelab-edge**: l'ingresso e i servizi comuni del server, nel suo repository
accanto a quello di Travel Planner (es. `/srv/homelab-edge` e `/srv/Travel-planner`).

```mermaid
flowchart LR
  user([Browser e telefoni]) -->|HTTPS| traefik[Traefik]
  subgraph VPS
    subgraph edge[homelab-edge]
      traefik
      authelia[Authelia]
      lldap[lldap]
      db[(PostgreSQL condiviso)]
      watchtower[Watchtower]
    end
    traefik -->|dominio| web["travel-planner-web<br/>Caddy + app web"]
    web -->|/api, /hubs, /r| api[travel-planner-api]
    traefik -->|auth.dominio| authelia
    traefik -->|utenti.dominio| lldap
    authelia --> lldap
    api -->|OpenID Connect| authelia
    api --> db
    backup[backup notturno] --> db
    watchtower -.->|nuove immagini| web
    watchtower -.-> api
    api -.->|facoltativi| routing[Valhalla, OpenTripPlanner, Photon]
  end
  ghcr[(GitHub Container Registry)] -.-> watchtower
```

Travel Planner avvia solo i suoi servizi:

- **travel-planner-web**: Caddy con l'app web già compilata, solo interno (nessuna porta pubblica): serve l'app, il
  basemap delle mappe e inoltra `/api`, `/hubs`, `/health` e `/r` all'API.
- **travel-planner-api**: l'API .NET; all'avvio aggiorna lo schema del database.
- **backup**: dump del database e archivio degli allegati ogni notte ([Backup e ripristino](backup.md)).
- facoltativi: Valhalla, OpenTripPlanner e Photon ([Mappe e percorsi](mappe-e-percorsi.md)).

Entrambe le immagini sono pubblicate dalla [pipeline](ci-cd.md) su `ghcr.io/denisferrero/`, per amd64 e arm64.

## homelab-edge

Tutto il resto è di homelab-edge, condiviso con gli altri servizi dello stesso server (Immich, car-tracking):

| Cosa | In homelab-edge |
|---|---|
| Ingresso HTTPS | **Traefik** (porte 80 e 443): certificati di Let's Encrypt, intestazioni di sicurezza, rete Docker `edge` a cui si collega Caddy |
| Accesso | **Authelia** (`auth.<dominio>`) e **lldap** (`utenti.<dominio>`), [Accesso con Authelia](accesso.md); segreto del client in `kit/data/prod/secrets/oidc_client_travel_planner` |
| Database | database `travelplanner` del **PostgreSQL condiviso** (rete `homelab-db`), con un account dedicato ([Database](#database)) |
| Aggiornamenti | **Watchtower**, per i container con l'etichetta `com.centurylinklabs.watchtower.enable` ([Aggiornamenti automatici](#aggiornamenti-automatici)) |
| Backup dell'accesso | backup notturno di Authelia e lldap in `kit/backups` ([Backup](backup.md#accesso)) |
| Copia dei backup fuori dal server | restic, cifrata: copia anche `infra/backups` e `infra/secrets` (campo `backup` di `infra/edge/service.toml`) |
| Avvisi | monitoraggio: controlla `/health` (campo `health` di `infra/edge/service.toml`) e i container del progetto (backup non riuscito o più vecchio di 26 ore: healthcheck del servizio `backup`) e scrive ai membri di `travel-planner-admin` |

Travel Planner si dichiara a homelab-edge con `infra/edge/service.toml`: client di Authelia, gruppi, monitoraggio e
backup. homelab-edge lo legge dal repository accanto (`optional_include` nel suo `services.toml`). Le etichette di
Traefik su Caddy sono in `infra/docker-compose.yml`: router `travel-planner`, entrypoint `websecure`, certificato
`letsencrypt`, middleware `security-headers@file`.

## Database

L'API entra con un **account dedicato** (`POSTGRES_USER`, predefinito `travelplanner`): è proprietario del solo
database di Travel Planner, non è superutente, non crea ruoli né database e nessun altro account del server può
aprire quel database. Il superutente non lo usa nessun servizio di Travel Planner.

Database e account li crea homelab-edge nel suo PostgreSQL condiviso (immagine `timescaledb-ha`, PostgreSQL 17 con
PostGIS), lo stesso di car-tracking, che ha il proprio database e il proprio account. Il suo `databases.toml` dichiara
già `travelplanner` (estensione `postgis`, che l'account da solo non potrebbe creare): `python3 database/database.py
setup` lì e la password è in `database/data/secrets/db_travelplanner`: l'API la legge da quel file, montato in sola
lettura (altro file con `POSTGRES_PASSWORD_FILE`), e si collega alla rete interna `homelab-db` (`POSTGRES_HOST` e
`DATABASE_NETWORK`, predefiniti `homelab-db`).

Il backup del database lo fa homelab-edge ogni notte, con un controllo di integrità settimanale: vedi
[Backup e ripristino](backup.md#database).

## Segreti

I segreti stanno **solo in file**, montati in sola lettura nell'API: mai nel `.env` né nelle variabili d'ambiente dei
container. Le variabili d'ambiente le legge chiunque possa chiedere a Docker la configurazione del container, e in
homelab-edge Traefik, CrowdSec e il monitoraggio lo fanno (attraverso il proxy in sola lettura dell'API di Docker).

| File | Contenuto | Da dove arriva |
|---|---|---|
| `database/data/secrets/db_travelplanner` di homelab-edge | password dell'account dedicato | `database.py setup` di homelab-edge |
| `kit/data/prod/secrets/oidc_client_travel_planner` di homelab-edge | segreto del client OpenID Connect | `kit/setup.sh` di homelab-edge |
| `infra/secrets/jwt_signing_key` | firma dei token dell'API | generato da `deploy.sh` |
| `infra/secrets/hash_pepper` | pepe dei codici e dei link del calendario | generato da `deploy.sh` |
| `infra/secrets/photos_api_key` | chiave API dell'utente di servizio di Immich ([Foto](foto.md)) | scritto a mano, vuoto senza foto |
| `infra/secrets/fcm_service_account.json` | chiave dell'account di servizio di Firebase ([Notifiche push](notifiche-push.md)) | scaricato da Firebase, vuoto senza push su Android |
| `infra/secrets/google-services.json` | progetto e app di Firebase (non è un segreto, sta qui per comodità) | scaricato da Firebase, vuoto senza push su Android |

`deploy.sh` crea `infra/secrets` (altra cartella con `SECRETS_DIR`, ignorata da git) chiusa agli altri utenti
(700), con i file leggibili (644) perché l'API, che nel container non è root, li possa aprire: Docker monta il
singolo file, la cartella resta chiusa. I segreti si generano solo la prima volta (`openssl rand -base64 48`) e non
cambiano più: una nuova chiave dei token chiuderebbe tutte le sessioni, un nuovo pepe renderebbe inutili i link del
calendario già dati. Nell'API ogni segreto `X` si legge dal file indicato da `XFile` (`Jwt__SigningKeyFile`,
`Security__HashPepperFile`, `Photos__ApiKeyFile`, `Oidc__ClientSecretFile`, `Push__FcmServiceAccountFile`); `Database__PasswordFile` aggiunge la
password alla stringa di connessione. Se un file indicato non c'è, l'API non parte e dice quale manca.

La [copia fuori dal server](backup.md) di homelab-edge prende anche `infra/secrets` (cifrata con restic): su un server
nuovo si rimettono lì prima del primo `deploy.sh`.

Per la chiave di Immich:

```bash
printf '%s' '<chiave API>' > infra/secrets/photos_api_key
infra/scripts/deploy.sh
```

### Aggiornare dalla M47

Fino alla M47 i segreti stavano nel `.env.production`. Dopo il `git pull`:

1. `infra/scripts/deploy.sh`: trova `JWT_SIGNING_KEY`, `HASH_PEPPER` e `PHOTOS_API_KEY` nel `.env`, li scrive nei
   file di `infra/secrets` (sessioni e link del calendario restano validi) e lo dice alla fine; la password del
   database la prende dal file di homelab-edge, che c'è già.
2. Togliere dal `.env.production` `POSTGRES_PASSWORD`, `JWT_SIGNING_KEY`, `HASH_PEPPER` e `PHOTOS_API_KEY`.
3. `infra/scripts/deploy.sh` di nuovo, per ricreare i container senza i valori vecchi.

Un'API configurata ancora con le variabili (`Jwt__SigningKey`, una `Password=` nella stringa di connessione...)
funziona lo stesso, ma all'avvio scrive nei log un avviso per ognuna. Il backup del database lo fa ora homelab-edge:
serve la sua versione con il backup dei database (sua guida); i vecchi `infra/backups/db-*.dump` scadono da soli.

## Requisiti

- VPS Linux con Docker Engine e il plugin Compose; 2 GB di RAM bastano senza servizi di percorso. CPU, RAM e
  disco minimi e consigliati, con e senza Valhalla, OpenTripPlanner, Photon e Immich, sono in
  [Requisiti del server](requisiti.md).
- homelab-edge installato e avviato, con i suoi requisiti: DNS di `auth.<dominio>` e `utenti.<dominio>` verso la VPS,
  porta 443 aperta, server SMTP per le email di Authelia (codice per registrare le passkey, reimpostare la password).
- Il record A/AAAA del dominio di Travel Planner verso la VPS.

## Prima installazione

1. homelab-edge e Travel Planner uno accanto all'altro:
   ```bash
   cd /srv
   git clone <repository di homelab-edge> homelab-edge
   git clone https://github.com/DenisFerrero/Travel-planner.git
   ```
2. homelab-edge, come nella sua guida (Installazione): nel suo `.env` c'è `TRAVEL_PLANNER_HOST` (il dominio di
   Travel Planner), poi `kit/setup.sh` (crea il client `travel-planner` e i gruppi `travel-planner` e
   `travel-planner-admin` in lldap) e `python3 database/database.py setup` (database e account `travelplanner`).
3. Configurare Travel Planner:
   ```bash
   cd /srv/Travel-planner
   cp infra/.env.production.example infra/.env.production
   ```
   Nel file: dominio, `AUTH_HOST` e `USERS_HOST` uguali a quelli di homelab-edge. Se homelab-edge non è accanto al
   repository: `HOMELAB_EDGE_DIR`. Nessun segreto: la password del database è il file di homelab-edge, gli altri
   li genera `deploy.sh` ([Segreti](#segreti)). L'API non parte se manca qualcosa o se sono rimasti i segreti di
   sviluppo: il motivo è nei log.
4. Avviare:
   ```bash
   infra/scripts/deploy.sh                         # scarica le immagini e avvia tutto
   infra/scripts/deploy.sh --routing --geocoding   # anche Valhalla, OpenTripPlanner e Photon
   ```
   Lo script controlla che ci siano le reti `edge` e `homelab-db`, il segreto del client e la password del
   database, crea i segreti dell'API la prima volta, poi aspetta che `https://<dominio>/health/ready` risponda.
5. Entrare con il primo amministratore di homelab-edge (è in tutti i gruppi) e creare gli altri utenti in lldap
   (**Utenti** → **Gestisci utenti**), nel gruppo `travel-planner`.

## Aggiornare dalla M44

Fino alla M44 Travel Planner poteva avviare da sé accesso, database e Watchtower; dalla M45 sono sempre di
homelab-edge. Su un server già dietro homelab-edge (`EDGE_EXTERNAL=true`):

1. `git pull` in homelab-edge (2.0 o successiva) e in Travel Planner.
2. Da `.env.production` togliere le variabili che non ci sono più nell'esempio (`EDGE_*`, `DATABASE_EXTERNAL`,
   `COMPOSE_PROFILES=standalone`, ...). `OIDC_CLIENT_SECRET_FILE` e `ACCESS_BACKUP_DIR` si possono togliere: li trova
   da sé con `HOMELAB_EDGE_DIR`.
3. `infra/scripts/deploy.sh`.

Se il database era ancora quello di Travel Planner (`DATABASE_EXTERNAL=false`), **prima del `git pull`** backup e
spegnimento (`C="docker compose -f infra/docker-compose.yml --env-file infra/.env.production"`, poi
`$C run --rm backup now` e `$C stop postgres`); dopo il passo 2, `python3 database/database.py setup` in
homelab-edge, poi il dump nel nuovo database con `python3 database/database.py restore travelplanner
<percorso di infra/backups/db-<data>.dump>` (sempre in homelab-edge) e il passo 3. Il dump si carica anche se la
versione di PostGIS è diversa. Quando tutto funziona: `docker volume rm travelplanner_postgres-data`.

## Aggiornamenti automatici

Il Watchtower di homelab-edge controlla il registro ogni notte (`UPDATES_SCHEDULE` nel suo `.env`, alle 4:00 dopo i
backup delle 3:00). Se trova una nuova immagine per app web o API la scarica, riavvia il servizio ed elimina quella
vecchia. Il resto (backup degli allegati, Photon, servizi di percorso) non ha l'etichetta e non viene toccato. Travel Planner non
ha un Watchtower suo: due aggiornerebbero gli stessi container due volte.

Quale versione seguire si sceglie con `IMAGE_TAG` in `.env.production`:

| `IMAGE_TAG` | Cosa arriva |
|---|---|
| `latest` | ogni rilascio (tag `v*`), escluse le pre-release |
| `1` | i rilasci 1.x.y (nessun cambio di versione principale) |
| `1.2` | solo le correzioni 1.2.x |
| `1.2.3` o `sha-…` | versione fissa: Watchtower non aggiorna nulla |

Immagini private su GHCR e avvisi degli aggiornamenti: nella guida di homelab-edge (Aggiornamenti).

Aggiornamento immediato, senza aspettare la notte:

```bash
infra/scripts/deploy.sh
```

!!! warning "Tornare a una versione precedente"
    Le migrazioni del database vanno solo avanti. Per tornare indietro: fissare `IMAGE_TAG` alla versione
    precedente e, se lo schema era cambiato, ripristinare il backup della notte prima
    (vedi [Backup e ripristino](backup.md)).

## Compilare in locale

Con modifiche non ancora pubblicate, le immagini si possono costruire sulla VPS dai sorgenti:

```bash
infra/scripts/deploy.sh --build
```

Finché `IMAGE_TAG` punta a un tag pubblicato, la notte dopo Watchtower rimetterà l'immagine del registro:
per tenere quella locale usare un tag che non esiste su GHCR (es. `IMAGE_TAG=locale`).

## Controlli e log

- `https://<dominio>/health/live`: il processo risponde; `/health/ready`: anche il database;
  `/health`: tutto, compresi i servizi di percorso (`Degraded` se spenti, non un errore).
- Log in JSON, una riga per evento:
  ```bash
  docker compose -f infra/docker-compose.yml --env-file infra/.env.production logs -f api caddy
  docker compose logs -f traefik authelia     # nella cartella di homelab-edge
  ```
- Il monitoraggio di homelab-edge controlla `/health` e scrive ai membri di `travel-planner-admin` se smette di
  rispondere.

## Stato del sistema

Gli amministratori hanno nell'app la pagina [Stato del sistema](funzionalita.md#stato-del-sistema) (dalla pagina
**Utenti**), servita da `GET /api/admin/status`. Il compose di produzione la configura già:

- `Status__LldapUrl: http://lldap:17170`: lldap si controlla dentro la rete `edge` (`/health`), perché da fuori
  la sua pagina è dietro Authelia. Senza, la voce mostra solo il link alla pagina degli utenti.
- `Status__DatabaseBackupDirectory: /database-backups`, con la cartella dei backup del database di homelab-edge
  (`database/backups/travelplanner`, altra con `DATABASE_BACKUP_DIR`) montata in sola lettura: voce **Backup del
  database** con l'esito dell'ultimo backup (`last-backup.json`: giallo oltre 26 ore, rosso oltre 52,
  `Status__BackupMaxAge`, o se non è riuscito), la sua dimensione, i dump conservati e il controllo di integrità
  settimanale (`last-check.json`: giallo oltre 8 giorni, `Status__IntegrityCheckMaxAge`, rosso se non è riuscito).
- `Status__BackupDirectory: /backups`, con `BACKUP_DIR` montata in sola lettura nell'API: voce **Backup degli
  allegati** con l'età dell'ultimo `attachments-*.tar.gz` (stesse soglie) e l'esito che `backup.sh` scrive in
  `last-backup.json` (rosso se l'ultimo backup non è riuscito, con il messaggio di errore).
- `Status__AccessBackupDirectory: /access-backups`, con la cartella dei backup di homelab-edge (`kit/backups`, altra
  con `ACCESS_BACKUP_DIR`) montata in sola lettura: voce **Backup dell'accesso** nel gruppo Accesso, con l'età
  dell'ultimo `edge-*.tar.gz` (Authelia e lldap) e il suo `last-backup.json`, con le stesse soglie.
- Spazio su disco della cartella degli allegati: giallo sotto il 10% libero o 2 GB, rosso sotto il 3% se restano
  anche meno di 10 GB, o comunque sotto 1 GB (`Status__DiskWarningPercent`, `Status__DiskErrorPercent`).
- Versione e commit dell'API arrivano dalla pipeline (`APP_VERSION`, `SOURCE_REVISION` nel Dockerfile); compilata
  in locale con `deploy.sh --build` la versione è `0.0.0-locale`.

Ogni controllo aspetta al più `Status__ProbeTimeout` (5 secondi), oltre `Status__SlowAfter` (2 secondi) un servizio
è "lento"; il risultato si riusa per `Status__CacheDuration` (30 secondi). L'ultimo giro dei lavori periodici è
tenuto in memoria: dopo un riavvio dell'API la pagina dice "non ancora eseguito" finché non ripartono. Negli
indirizzi mostrati non ci sono mai credenziali, query o chiavi.

## Configurazione

| Variabile | A cosa serve |
|---|---|
| `DOMAIN` | dominio pubblico (lo stesso in `TRAVEL_PLANNER_HOST` nel `.env` di homelab-edge) |
| `HOMELAB_EDGE_DIR` | cartella di homelab-edge, relativa a `infra/` (predefinita `../../homelab-edge`) |
| `AUTH_HOST`, `USERS_HOST` | pagina di accesso e gestione utenti, gli stessi di homelab-edge ([Accesso](accesso.md)) |
| `OIDC_ACCESS_GROUP`, `OIDC_ADMIN_GROUP` | gruppi di chi entra e degli amministratori (gli stessi di `infra/edge/service.toml`) |
| `OIDC_CLIENT_SECRET_FILE`, `ACCESS_BACKUP_DIR` | segreto del client e backup dell'accesso, se non sono in `HOMELAB_EDGE_DIR` |
| `POSTGRES_DB`, `POSTGRES_USER` | database e account dedicato dell'API ([Database](#database)) |
| `POSTGRES_PASSWORD_FILE`, `DATABASE_BACKUP_DIR` | password dell'account e backup del database, se non sono in `HOMELAB_EDGE_DIR` |
| `POSTGRES_HOST`, `DATABASE_NETWORK` | host e rete del PostgreSQL condiviso (predefiniti `homelab-db`) |
| `SECRETS_DIR` | cartella dei segreti dell'API, relativa a `infra/` (predefinita `./secrets`, [Segreti](#segreti)) |
| `IMAGE_REGISTRY`, `IMAGE_TAG` | immagini e versione da seguire |
| `COMPOSE_PROFILES` | profili facoltativi sempre attivi: `routing`, `geocoding` |
| `REGIONS` | zone coperte, file di `infra/regions` ([Mappe e percorsi](mappe-e-percorsi.md#zone-coperte)) |
| `MAP_BASEMAP_URL`, `MAP_TILE_URL`, `MAP_ATTRIBUTION` | sfondo delle mappe ([Mappe e percorsi](mappe-e-percorsi.md)) |
| `GEOCODING_URL`, `GEOCODING_FALLBACK_URL`, `PHOTON_HEAP`, `PHOTON_VERSION` | ricerca dei luoghi ([Mappe e percorsi](mappe-e-percorsi.md#ricerca-dei-luoghi)) |
| `NEARBY_OVERPASS_URL` | Overpass API facoltativa per "Cosa c'è qui vicino" (bagni, bancomat, parcheggi senza nome); vuota = solo Photon ([Mappe e percorsi](mappe-e-percorsi.md#cosa-ce-qui-vicino)) |
| `VALHALLA_ENABLED`, `TRANSIT_ENABLED`, `TRANSIT_ATTRIBUTION`, `OTP_*` | percorsi reali |
| `ANDROID_PACKAGE` | pacchetto dell'app Android in `google-services.json`, se diverso da `it.travelplanner.travel_planner` ([Notifiche push](notifiche-push.md)) |
| `WEATHER_ENABLED`, `WEATHER_URL`, `WEATHER_RAIN_ALERTS` | meteo delle giornate e avvisi di pioggia ([Mappe e percorsi](mappe-e-percorsi.md#meteo)) |
| `EXCHANGE_RATES_ENABLED`, `EXCHANGE_RATES_URL` | cambio proposto nelle spese in altra valuta, dai cambi di riferimento BCE ([Funzionalità](funzionalita.md#spese-e-documenti)); `false` = cambio sempre a mano |
| `PHOTOS_ENABLED`, `PHOTOS_URL`, `PHOTOS_PUBLIC_URL` | foto ([Foto con Immich](foto.md)); la chiave API è nel file `photos_api_key` |
| `BACKUP_HOUR`, `BACKUP_KEEP_DAYS`, `BACKUP_DIR`, `TZ` | backup degli allegati ([Backup e ripristino](backup.md#allegati)) |

Dominio del cookie, SMTP, primo amministratore, base di lldap e gruppo che gestisce gli utenti sono nel `.env` di
homelab-edge.

Le impostazioni della mappa arrivano all'app dall'API: si cambiano senza ricompilare l'app, né web né Android.

L'API legge l'indirizzo vero del client da `X-Forwarded-For` risalendo i proxy della rete interna (Traefik e Caddy): i limiti
sulle richieste di accesso valgono per chi le fa, non per Traefik.
Il [calendario in abbonamento](funzionalita.md#calendario-in-abbonamento) sta sotto `/api/calendar/` e si apre
senza accesso: va lasciato raggiungibile da Internet (Google e Outlook lo scaricano dai loro server). La sua mappa
usa i tile raster di `MAP_TILE_URL` o, se c'è solo il basemap PMTiles, quelli di OpenStreetMap.
