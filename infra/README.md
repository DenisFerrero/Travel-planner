# Infrastruttura di sviluppo

```bash
cp infra/.env.example infra/.env
docker compose -f infra/docker-compose.dev.yml --env-file infra/.env up -d          # Postgres/PostGIS
infra/scripts/auth-dev.sh    # Authelia, lldap e Mailpit del kit, utenti di prova (password travelplanner-dev)
```

Accesso di sviluppo (kit di homelab-edge in `infra/edge`, dati in `infra/edge/data/dev`): Authelia su
https://127.0.0.1:9091 (certificato autofirmato da accettare una volta nel browser), utenti e gruppi in lldap su
http://localhost:17170, email di Authelia in Mailpit (http://localhost:8026). Utenti di prova: `amministratore`
(amministratore), `bea` (utente), `ospite` (senza gruppo: Authelia non lo fa entrare). L'API di sviluppo legge il
segreto del client e il certificato da `infra/edge/data/dev/secrets`.

## Percorsi: Valhalla e OpenTripPlanner (facoltativi)

L'API funziona anche senza questi due servizi: le tratte vengono **stimate** dalla distanza in linea d'aria
(× 1,3, con velocità tipiche per mezzo) e l'app le segna come stime. Si possono quindi spegnere quando la VPS
è sotto carico e riaccendere dopo, senza toccare il resto.

| Servizio | Mezzi | RAM indicativa (Torino) | Porta dev |
|---|---|---|---|
| Valhalla | a piedi, bici, auto | ~1 GB | 8002 |
| OpenTripPlanner 2 | mezzi pubblici (GTFS) | ~2 GB (build ~3 GB) | 8090 (`OTP_PORT`) |

### Dati di Torino

```bash
infra/scripts/fetch-torino.sh
```

Scarica in `infra/data/` (ignorata da git):
- l'estratto OSM di Torino da [BBBike](https://download.bbbike.org/osm/bbbike/Turin/) per Valhalla e OTP;
- il feed GTFS di GTT da [gtt.to.it/open_data](https://www.gtt.to.it/open_data/gtt_gtfs.zip).

> Licenza del feed GTT: uso **non commerciale** con citazione della fonte
> ([condizioni](https://www.gtt.to.it/gtt_gtfs_license.html)). Il credito è configurato in
> `Routing:Transit:Attribution` e l'app lo mostra accanto agli orari dei mezzi e sulla mappa.
> Il feed copre pochi mesi: per date oltre il calendario l'API usa lo stesso giorno della settimana più vicino
> e segna gli orari come indicativi. Riscaricarlo periodicamente e ricostruire il grafo.

### Avvio

```bash
# Grafo OTP (una volta, e dopo ogni aggiornamento dei dati: qualche minuto)
docker compose -f infra/docker-compose.dev.yml --env-file infra/.env --profile routing-build run --rm otp-build
# Valhalla costruisce le tile al primo avvio; poi si avvia in pochi secondi
docker compose -f infra/docker-compose.dev.yml --env-file infra/.env --profile routing up -d
```

### Spegnerli

Due modi, combinabili:

1. **Fermare i container** (`docker compose ... --profile routing stop valhalla otp`). L'API se ne accorge alla
   prima richiesta (o al controllo `/health`, che diventa `Degraded` ma non `Unhealthy`), passa alle stime e
   riprova da sola ogni minuto (`Routing:RetryAfter`): quando i servizi tornano, le tratte tornano reali.
2. **Disattivarli da configurazione**, così l'API non prova nemmeno a chiamarli:
   ```bash
   Routing__Valhalla__Enabled=false
   Routing__Transit__Enabled=false
   ```
   Le opzioni si rileggono a caldo da `appsettings.json`; con le variabili d'ambiente serve riavviare l'API.

Lo stato è visibile in `GET /api/routing/status` e in `/health`. In produzione i servizi sono disattivati per
impostazione predefinita (`appsettings.json`): vanno attivati esplicitamente.

Lo script di provisioning per regioni configurabili (`regions.yml`) arriva in M9.

## Produzione

Su una VPS con Docker: **Traefik** riceve l'HTTPS (certificati Let's Encrypt automatici) e passa il dominio
all'immagine `travel-planner-web` (Caddy interno con l'app web già compilata), che serve l'app e, sotto `/api`,
`/hubs`, `/health` e `/r`, l'API (`travel-planner-api`), tutto sullo stesso dominio. Le due immagini
le pubblica la pipeline `images` su `ghcr.io/denisferrero/` (amd64 e arm64) e **Watchtower** le aggiorna ogni
notte alle 4:00. Postgres/PostGIS e gli allegati stanno in volumi Docker; un servizio fa i backup ogni notte alle 3:00.
Valhalla e OTP restano facoltativi. L'accesso passa da **Authelia** (OpenID Connect, `auth.<dominio>`) con utenti e
gruppi in **lldap** (`utenti.<dominio>`), sempre attivi. Traefik, Authelia e lldap sono il kit di homelab-edge
(`infra/edge`): con `COMPOSE_PROFILES=standalone` li avvia questo compose, con `EDGE_EXTERNAL=true` si usano quelli
di homelab-edge già avviati sul server (stesse etichette). Guida completa: `docs/produzione.md` e `docs/accesso.md`.

### Prima installazione

1. Puntare il DNS del dominio e dei sottodomini `auth.` e `utenti.` (record A/AAAA) sulla VPS e aprire la porta
   443 (la 80 serve solo a rimandare su HTTPS).
2. Configurare:
   ```bash
   cp infra/.env.production.example infra/.env.production
   openssl rand -base64 48   # una volta per JWT_SIGNING_KEY e una per HASH_PEPPER
   ```
   Servono anche un server SMTP reale (con SPF/DKIM sul dominio: Authelia manda le email per impostare la
   password) e i dati del primo amministratore (`FIRST_ADMIN_*`).
   L'API non parte se mancano o se sono rimasti i segreti di sviluppo: il motivo è nei log.
3. Preparare l'accesso (standalone: segreti e configurazione di Authelia, gruppi e primo amministratore in lldap,
   avvio di Traefik, Authelia e lldap; dietro homelab-edge si usa il suo `kit/setup.sh`):
   ```bash
   infra/scripts/authelia-setup.sh
   ```
4. Pubblicare:
   ```bash
   infra/scripts/deploy.sh             # scarica le immagini da GHCR e avvia tutto
   infra/scripts/deploy.sh --build     # compila le immagini sulla VPS dai sorgenti
   ```
   Le migrazioni del database partono da sole all'avvio dell'API.

### Aggiornamenti

Watchtower aggiorna solo i servizi con l'etichetta `com.centurylinklabs.watchtower.enable` (app web e API), seguendo
il tag `IMAGE_TAG` di `.env.production`: `latest` (ogni push su `main`), `1` o `1.2` (rilasci semver), oppure un tag
fisso per non aggiornare. Si usa il fork mantenuto `ghcr.io/nicholas-fedor/watchtower`: l'originale containrrr è
archiviato e non parla con Docker 29. Per un aggiornamento immediato: `infra/scripts/deploy.sh`.
Se i pacchetti su GHCR sono privati: `docker login ghcr.io` sulla VPS e il volume `config.json` del servizio
`watchtower` (commentato nel compose).

### Controlli e log

- `https://<dominio>/health/live`: il processo risponde; `/health/ready`: anche il database;
  `/health`: tutto, compresi i servizi di percorso (`Degraded` se spenti, non un errore).
- Log in JSON, una riga per evento: `docker compose -f infra/docker-compose.yml --env-file infra/.env.production logs -f api caddy`
  (in standalone anche `traefik authelia lldap`).
- Un servizio esterno (es. Uptime Kuma, healthchecks.io) può interrogare `/health/ready` e avvisare se smette di rispondere.

### Backup e ripristino

Ogni notte alle `BACKUP_HOUR` il servizio `backup` salva in `BACKUP_DIR` il dump del database (`db-*.dump`),
e l'archivio degli allegati (`attachments-*.tar.gz`); tiene `BACKUP_KEEP_DAYS` giorni. Authelia e lldap hanno il
backup del kit (`edge-backup`, archivi `edge-*.tar.gz` in `infra/edge/backups`; dietro homelab-edge quello di
homelab-edge). Copiare la cartella anche
fuori dalla VPS (es. `rclone` o `restic` verso uno storage esterno): un backup sulla stessa macchina non protegge
da un guasto del disco.

```bash
docker compose -f infra/docker-compose.yml --env-file infra/.env.production run --rm backup now   # backup immediato
infra/scripts/restore.sh infra/backups/db-20270410-030000.dump infra/backups/attachments-20270410-030000.tar.gz
EDGE_ENV_FILE=infra/.env.production EDGE_COMPOSE_FILE=infra/docker-compose.yml \
  infra/edge/restore.sh infra/edge/backups/edge-20270410-030000.tar.gz                              # accesso
```

Il ripristino chiede conferma, ferma l'API, sostituisce database e allegati e la riavvia; quello dell'accesso ferma
Authelia e lldap e sposta da parte i dati attuali. Su una VPS con un altro dominio, rilanciare poi
`infra/scripts/authelia-setup.sh`.

### Percorsi reali per una o più regioni

Ogni regione è un file in `infra/regions/` (`OSM_URL`, `GTFS_URLS`, `TRANSIT_ATTRIBUTION`); `torino.env` è
l'esempio. Per aggiungerne una: copiarlo, indicare l'estratto OSM (Geofabrik per le regioni, BBBike per le città)
e i feed GTFS, verificandone la licenza.

```bash
infra/scripts/build-region.sh torino            # scarica, costruisce il grafo OTP e riavvia Valhalla e OTP
infra/scripts/build-region.sh torino milano     # più regioni nello stesso grafo (più RAM per OTP)
```

Poi in `.env.production`: `VALHALLA_ENABLED=true`, `TRANSIT_ENABLED=true`, `TRANSIT_ATTRIBUTION=...` (lo script
stampa il testo da usare) e `infra/scripts/deploy.sh --routing`. I feed GTFS coprono pochi mesi: rilanciare lo
script periodicamente.

### Ricerca dei luoghi e zone coperte

Photon self-hosted (orari, sito e telefono dei luoghi, nessuna dipendenza da photon.komoot.io):

```bash
infra/scripts/build-geocoding.sh            # dump del paese da PHOTON_DUMP_URL delle regioni di REGIONS
```

Poi `GEOCODING_URL=http://photon:2322` e `infra/scripts/deploy.sh --geocoding`. `REGIONS` in `.env.production`
dice anche all'app quali zone sono coperte (`GET /api/regions`). Dettagli: `docs/mappe-e-percorsi.md`.

### Mappa e mappe offline

La mappa consigliata è un basemap vettoriale servito dalla VPS: un solo file PMTiles con la zona delle regioni,
estratto dal basemap mondiale di [Protomaps](https://docs.protomaps.com/basemaps/downloads) (dati OpenStreetMap,
aggiornato ogni giorno). L'app ne legge solo i pezzi che servono; su Android, dal menu del viaggio
("Mappa offline"), scarica la zona di tappe e alloggi per consultarla senza rete.

```bash
infra/scripts/build-basemap.sh torino           # BBOX da infra/regions/torino.env: circa 15 MB
infra/scripts/build-basemap.sh torino milano    # più regioni nello stesso file
```

Poi `MAP_BASEMAP_URL=/tiles/basemap.pmtiles` in `.env.production` e `infra/scripts/deploy.sh`: l'API comunica
l'indirizzo all'app (`GET /api/map`), che non va ricompilata. Per aggiornare i dati basta rilanciare lo script (anche da cron).

- Una mappa offline scarica tutta la zona fino al livello 11 e le vie (fino al 15) entro 1,5 km da ogni luogo:
  per una città con una decina di luoghi pochi MB. Se si aggiungono tappe lontane, l'app propone di aggiornarla.
- Sul web la mappa vettoriale si legge solo online (lo spazio del browser non basta per i tile).
- Senza `MAP_BASEMAP_URL` l'app usa i tile raster di `MAP_TILE_URL` e `MAP_ATTRIBUTION`, anche questi comunicati
  dall'API (senza, quelli di `--dart-define` dell'app). I tile di tile.openstreetmap.org sono ammessi solo per un uso leggero e con l'attribuzione: con più
  utenti serve un fornitore (MapTiler, Stadia, Thunderforest...). In quel caso niente mappe offline.

In sviluppo: `infra/scripts/build-basemap.sh torino`, poi
`docker compose -f infra/docker-compose.dev.yml --profile tiles up -d` e l'API avviata con
`Map__BasemapUrl=http://localhost:8088/basemap.pmtiles`.
