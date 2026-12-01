# Produzione e aggiornamenti

Su una VPS con Docker, tutto sullo stesso dominio:

```mermaid
flowchart LR
  user([Browser e telefoni]) -->|HTTPS| web
  subgraph VPS
    web["travel-planner-web<br/>Caddy + app web"] -->|/api, /hubs, /r| api[travel-planner-api]
    web -->|auth.dominio| authelia[Authelia]
    web -->|utenti.dominio| lldap[lldap]
    authelia --> lldap
    api -->|OpenID Connect| authelia
    api --> db[(Postgres + PostGIS)]
    backup[backup notturno] --> db
    watchtower[Watchtower] -.->|nuove immagini| web
    watchtower -.-> api
    api -.->|facoltativi| routing[Valhalla, OpenTripPlanner, Photon]
  end
  ghcr[(GitHub Container Registry)] -.-> watchtower
```

- **travel-planner-web**: Caddy con l'app web già compilata. Ottiene e rinnova da solo il certificato HTTPS
  (Let's Encrypt), serve l'app, il basemap delle mappe e inoltra `/api` e `/hubs` all'API.
- **travel-planner-api**: l'API .NET; all'avvio aggiorna lo schema del database.
- **Authelia** e **lldap**: pagina di accesso su `auth.<dominio>` e utenti e gruppi su `utenti.<dominio>`
  ([Accesso con Authelia](accesso.md)), sempre attivi.
- **Watchtower** controlla ogni notte se ci sono nuove immagini e riavvia solo app web e API.

Entrambe le immagini sono pubblicate dalla [pipeline](ci-cd.md) su `ghcr.io/denisferrero/`, per amd64 e arm64.

## Requisiti

- VPS Linux con Docker Engine e il plugin Compose; 2 GB di RAM bastano senza servizi di percorso. CPU, RAM e
  disco minimi e consigliati, con e senza Valhalla, OpenTripPlanner, Photon e Immich, sono in
  [Requisiti del server](requisiti.md).
- Un dominio con il record A/AAAA verso la VPS, anche per `auth.<dominio>` e `utenti.<dominio>`, e le porte 80 e
  443 aperte.
- Un server SMTP per le email di Authelia (impostare o reimpostare la password: Brevo, Postmark, Amazon SES…), con
  SPF e DKIM configurati sul dominio.

## Prima installazione

1. Scaricare il repository sulla VPS (servono `infra/` e gli script):
   ```bash
   git clone https://github.com/DenisFerrero/Travel-planner.git && cd Travel-planner
   ```
2. Configurare:
   ```bash
   cp infra/.env.production.example infra/.env.production
   openssl rand -base64 48   # una volta per JWT_SIGNING_KEY e una per HASH_PEPPER
   ```
   Nel file: dominio, email per Let's Encrypt, password del database, i due segreti, il server SMTP e il primo
   amministratore (`FIRST_ADMIN_*`). L'API non parte se manca qualcosa o se sono rimasti i segreti di sviluppo:
   il motivo è nei log.
3. Preparare l'accesso ([Accesso con Authelia](accesso.md)): segreti e configurazione di Authelia, gruppi e primo
   amministratore in lldap (chiede la sua password):
   ```bash
   infra/scripts/authelia-setup.sh
   ```
4. Avviare:
   ```bash
   infra/scripts/deploy.sh                         # scarica le immagini e avvia tutto
   infra/scripts/deploy.sh --routing --geocoding   # anche Valhalla, OpenTripPlanner e Photon
   ```
   Lo script aspetta che `https://<dominio>/health/ready` risponda.
5. Entrare con il primo amministratore e creare gli altri utenti in lldap (**Utenti** → **Gestisci utenti**),
   nel gruppo `travel-planner`.

## Aggiornamenti automatici

Watchtower (il fork mantenuto [nicholas-fedor/watchtower](https://github.com/nicholas-fedor/watchtower):
l'originale è archiviato e non funziona con Docker 29) controlla il registro ogni giorno alle 4:00, dopo il
backup delle 3:00. Se trova una nuova immagine per app web o API la scarica, riavvia il servizio ed elimina
quella vecchia. Il database non viene mai toccato: ha un'etichetta diversa.

Quale versione seguire si sceglie con `IMAGE_TAG` in `.env.production`:

| `IMAGE_TAG` | Cosa arriva |
|---|---|
| `latest` | ogni modifica del ramo `main` che passa i test |
| `1` | i rilasci 1.x.y (nessun cambio di versione principale) |
| `1.2` | solo le correzioni 1.2.x |
| `1.2.3` o `sha-…` | versione fissa: Watchtower non aggiorna nulla |

Altre impostazioni:

- `WATCHTOWER_SCHEDULE`: quando controllare, in formato cron con i secondi (`0 0 4 * * *`).
- **Pacchetti privati**: se le immagini su GHCR non sono pubbliche, sulla VPS
  `docker login ghcr.io` con un token che ha `read:packages`, poi togliere il commento al volume
  `config.json` del servizio `watchtower` in `infra/docker-compose.yml`.
- **Avvisi**: Watchtower può notificare gli aggiornamenti (email, Telegram, ntfy…) con
  `WATCHTOWER_NOTIFICATION_URL`, da aggiungere al servizio; vedi la sua documentazione.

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
  docker compose -f infra/docker-compose.yml --env-file infra/.env.production logs -f api caddy watchtower
  ```
- Un servizio esterno (Uptime Kuma, healthchecks.io…) può interrogare `/health/ready` e avvisare se smette di
  rispondere.

## Stato del sistema

Gli amministratori hanno nell'app la pagina [Stato del sistema](funzionalita.md#stato-del-sistema) (dalla pagina
**Utenti**), servita da `GET /api/admin/status`. Il compose di produzione la configura già:

- `Status__LldapUrl: http://lldap:17170`: lldap si controlla dentro la rete di Docker (`/health`), perché da fuori
  la sua pagina è dietro Authelia. Senza, la voce mostra solo il link alla pagina degli utenti.
- `Status__BackupDirectory: /backups`, con `BACKUP_DIR` montata in sola lettura nell'API: l'età dell'ultimo
  `db-*.dump` (giallo oltre 26 ore, rosso oltre 52, `Status__BackupMaxAge`) e l'esito che `backup.sh` scrive in
  `last-backup.json` (rosso se l'ultimo backup non è riuscito, con il messaggio di errore).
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
| `DOMAIN`, `ACME_EMAIL` | dominio pubblico e contatto per Let's Encrypt |
| `POSTGRES_*` | database |
| `JWT_SIGNING_KEY`, `HASH_PEPPER` | segreti dell'API (almeno 32 caratteri, diversi) |
| `AUTH_DOMAIN`, `USERS_DOMAIN` | pagina di accesso (Authelia) e gestione utenti (lldap); vuoti = `auth.` e `utenti.` del dominio ([Accesso](accesso.md)) |
| `OIDC_ACCESS_GROUP`, `OIDC_ADMIN_GROUP`, `LDAP_BASE_DN` | gruppi di lldap di chi entra e degli amministratori |
| `LLDAP_UID`, `LLDAP_GID` | utente e gruppo con cui lldap scrive i suoi file (predefiniti 1000) |
| `FIRST_ADMIN_USER`, `FIRST_ADMIN_EMAIL`, `FIRST_ADMIN_NAME` | primo amministratore, creato da `authelia-setup.sh` |
| `SMTP_*` | email di Authelia (password dimenticata) |
| `IMAGE_REGISTRY`, `IMAGE_TAG`, `WATCHTOWER_SCHEDULE` | immagini e aggiornamenti |
| `REGIONS` | zone coperte, file di `infra/regions` ([Mappe e percorsi](mappe-e-percorsi.md#zone-coperte)) |
| `MAP_BASEMAP_URL`, `MAP_TILE_URL`, `MAP_ATTRIBUTION` | sfondo delle mappe ([Mappe e percorsi](mappe-e-percorsi.md)) |
| `GEOCODING_URL`, `GEOCODING_FALLBACK_URL`, `PHOTON_HEAP`, `PHOTON_VERSION` | ricerca dei luoghi ([Mappe e percorsi](mappe-e-percorsi.md#ricerca-dei-luoghi)) |
| `NEARBY_OVERPASS_URL` | Overpass API facoltativa per "Cosa c'è qui vicino" (bagni, bancomat, parcheggi senza nome); vuota = solo Photon ([Mappe e percorsi](mappe-e-percorsi.md#cosa-ce-qui-vicino)) |
| `VALHALLA_ENABLED`, `TRANSIT_ENABLED`, `TRANSIT_ATTRIBUTION`, `OTP_*` | percorsi reali |
| `WEATHER_ENABLED`, `WEATHER_URL`, `WEATHER_RAIN_ALERTS` | meteo delle giornate e avvisi di pioggia ([Mappe e percorsi](mappe-e-percorsi.md#meteo)) |
| `EXCHANGE_RATES_ENABLED`, `EXCHANGE_RATES_URL` | cambio proposto nelle spese in altra valuta, dai cambi di riferimento BCE ([Funzionalità](funzionalita.md#spese-e-documenti)); `false` = cambio sempre a mano |
| `PHOTOS_ENABLED`, `PHOTOS_URL`, `PHOTOS_PUBLIC_URL`, `PHOTOS_API_KEY` | foto ([Foto con Immich](foto.md)) |
| `BACKUP_HOUR`, `BACKUP_KEEP_DAYS`, `BACKUP_DIR`, `TZ` | backup ([Backup e ripristino](backup.md)) |

Le impostazioni della mappa arrivano all'app dall'API: si cambiano senza ricompilare l'app, né web né Android.

La [pagina ricordo](funzionalita.md#pagina-ricordo) è servita dall'API su `/r/...`: il Caddyfile incluso la
inoltra già, chi usa un altro proxy deve inoltrare anche `/r/*` oltre a `/api`, `/hubs` e `/health`.
Il [calendario in abbonamento](funzionalita.md#calendario-in-abbonamento) sta sotto `/api/calendar/` e si apre
senza accesso: va lasciato raggiungibile da Internet (Google e Outlook lo scaricano dai loro server). La sua mappa
usa i tile raster di `MAP_TILE_URL` o, se c'è solo il basemap PMTiles, quelli di OpenStreetMap.
