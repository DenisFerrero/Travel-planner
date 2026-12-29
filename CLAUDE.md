# Travel Planner

Pianificatore di viaggi per un gruppo di amici: luoghi salvati, viaggi divisi in giornate con tappe, tratte a
piedi/bici/auto/mezzi pubblici, ottimizzazione dell'ordine, modifiche insieme in tempo reale, uso offline su
Android, spese con saldi, documenti e foto degli scontrini. Accesso con Authelia (account in lldap, lo stesso
di Immich).

La documentazione per gli utenti e per chi installa è in `docs/` (sito su GitHub Pages): leggere lì prima di
cambiare comportamenti già descritti, e aggiornarla insieme al codice.

## Stato

- Milestone M0–M54 completate e unite in `main`. Ultime, 2026-11-30: M14 esportazione, M15 notifiche, M16 saldi,
  M17 meteo, M18 copia di viaggi e giornate, M19 foto con Immich, M20 spese divise per quote o importi, M21
  spagnolo, M22 foto complete, M23 liste da fare e bagagli, M24 budget previsto, M25 proposte e voti, M26 pagina
  ricordo condivisibile, M27 notifiche Android. 2026-12-01: M28 modalità In viaggio (scheda Oggi, Naviga, ritardo
  del gruppo), M29 spostamenti lunghi (voli, treni, traghetti, bus, fusi ricavati dalla posizione), M30 cambi
  delle valute dalla BCE, M31 importazione dei luoghi (Google Takeout, KML/KMZ, GPX), M32 diario e "ci siamo
  stati", M33 widget Android, M34 tema scuro.
- M35 "Cosa c'è qui vicino" (unita in `main` il 2026-12-01): Photon con filtro sui tag, Overpass
  facoltativa con `Nearby:OverpassUrl`; posizione del telefono letta una volta, con `geolocator`.
- M36 "Accesso con Authelia" (unita in `main` il 2026-12-01): OpenID Connect con
  Authelia e lldap, accesso con codice email rimosso. Vedi `docs/accesso.md`.
- M38 "Avviso pioggia" (unita in `main` il 2026-12-01): previsione oraria sulle
  tappe all'aperto (`Stop.Outdoor` o categoria), notifica `RainExpected` dal servizio in background
  `RainAlertWorker` (una per giornata, tabella `rain_alerts`), scambio di due giornate (`POST .../days/{id}/swap`).
- M39 "Calendario in abbonamento" (unita in `main` il 2026-12-01): link personale
  `/api/calendar/{utente}/{chiave}.ics` senza accesso, chiave = firma di id e `CalendarFeedVersion` (nessun segreto
  salvato), ETag/304, valido finché l'account è attivo e l'ultimo accesso è entro `Auth:CalendarFeedMaxIdle`.
- M40 "Liste modello" (unita in `main` il 2026-12-01): liste personali
  (`checklist_templates`), applicate dall'app con `POST /api/trips/{id}/checklist/batch` (anche offline).
- M37 "Foto organizzate e metadati" (unita in `main` il 2026-12-01):
  `trips.number` (sequenza) dà il nome `<numero> - <nome>` ad album Immich e cartella degli allegati
  (`Receipt/`, `Documents/`); `TripFolderWorker` sposta i file e allinea album e metadati (`trip_photos`); sidecar
  XMP, tag `Travel Planner/...` e `Caricato da/...`; galleria per persona (`trips.photos_by_person`). Vedi
  `docs/foto.md`.
- M41 "Stato del sistema" (unita in `main` il 2026-12-01): pagina per
  l'amministratore (`GET /api/admin/status`), lavori periodici in `BackgroundJobMonitor`, `backup.sh` scrive
  `last-backup.json`.
- M42 "Esporta i miei dati / elimina l'account" (unita in `main` il 2026-12-01): archivio ZIP
  (`AccountExportService`, link firmato di 30 minuti) e `AccountDeletionService` (account anonimizzato con `users.deleted_at`, viaggi passati a un altro proprietario, foto tenute o nel cestino di Immich,
  `RevokedUsers` per gli access token). L'utente in lldap resta: un nuovo accesso crea un account vuoto, tranne se
  era bloccato. Vedi `docs/accesso.md#eliminare-un-account`.
- Correzione C-370 (unita in `main` il 2026-12-01): sul web il `login_code` restava nell'indirizzo e ricaricando si
  usciva. Pagina `docs/ruoli.md` e documentazione allineata a M35–M42 (unite in `main` il 2026-12-01).
- M43 "Accesso con homelab-edge" (unita in `main` il 2026-12-01): Traefik, Authelia e lldap
  dal kit di homelab-edge (`infra/edge`, copia di `homelab-edge/kit`), standalone (`COMPOSE_PROFILES=standalone`) o
  dietro homelab-edge (`EDGE_EXTERNAL=true`); Caddy interno; "account non abilitato" anche su `access_denied`.
- M44 "Database con account dedicato e app con Obtainium" (unita in `main` il 2026-12-02):
  account dedicato non superutente (`infra/database/init.sh` o PostgreSQL condiviso di homelab-edge), kit
  homelab-edge 1.2.0 (proxy dell'API di Docker, monitoraggio), APK firmato nelle release (`android.yml`). Collaudi
  C-450..C-456.
- M45 "Solo homelab-edge" (unita in `main` il 2026-12-02): niente più kit copiato in `infra/edge` né
  modalità standalone; ingresso, accesso, database e Watchtower sono sempre di homelab-edge (2.0), anche in sviluppo
  (`auth-dev.sh` lancia `../homelab-edge/kit/dev.sh`). Resta solo `infra/edge/service.toml`. Collaudi §47.
- M46 "Alleggerimento" (unita in `main` il 2026-12-02): tolti il link a Tricount, la pagina ricordo (`/r/...`,
  migrazione `DropMemoriesAndExpensesLink`), la lettura degli scontrini con ML Kit (resta la foto con `image_picker`,
  allegata alla nuova spesa) e le foto da "Esporta i miei dati" (restano in Immich). Collaudi §48.
- M48 "Segreti e backup" (unita in `main` il 2026-12-03): segreti dell'API come file
  (`SecretFiles`, chiavi `XFile` e `Database:PasswordFile`; `deploy.sh` li crea o li sposta dal `.env` in
  `infra/secrets`), backup del database da homelab-edge (voce `databaseBackup` con `last-backup.json` e
  `last-check.json` di `database/backups/travelplanner`), `backup.sh` solo allegati, ambiente `release` per i job
  che pubblicano. Collaudi §49.
- M49 "Notifiche push" (unita in `main` il 2026-12-03): notifiche del gruppo con FCM
  (Android, messaggi di soli dati cifrati AES-GCM con la chiave del telefono) e Web Push (browser, RFC 8291, VAPID
  ricavata dal pepe); `push_targets`, `notifications.pushed_at`, `PushService`/`PushWorker`/`PushTransport`, endpoint
  `/api/push` (rimozione anche senza sessione con la chiave del dispositivo); nell'app `PushNotificationsController`
  e `web/push-sw.js`; il controllo periodico resta solo per promemoria e widget. Vedi `docs/notifiche-push.md`.
  Collaudi §50.
- M50 "Promemoria dei conti" (unita in `main` il 2026-12-04): a viaggio finito notifica `DebtReminder` a chi
  deve dare o ricevere, il giorno dopo e poi ogni `trip_members.debt_reminder_days` (3, 7, 14; 0 = mai; predefinito
  7), tra le 10 e le 20 ora del viaggio (`DebtReminderService`/`DebtReminderWorker`); saldi rifatti sul server in
  `Balances`, identico a `BudgetSummary` dell'app (stessi casi nei test); scelta personale con
  `PUT /api/trips/{id}/debt-reminders` (anche offline). Collaudi §51.
- Pulizia dei dati vecchi (unita in `main` il 2026-12-05): `DataRetentionService`/`DataRetentionWorker` ogni giorno
  (refresh token scaduti da 30 giorni, notifiche oltre 90, avvisi di pioggia passati da 30, `trip_changes` oltre un
  anno, `route_cache` non letta da un anno con `used_at`); voce `cleanupJob` in Stato del sistema. Vedi
  `docs/architettura.md`.
- Correzioni della revisione (unite in `main` il 2026-12-05): coda offline e sessione con l'API ferma (502/503
  come rete assente, uscita solo con 401); niente token nei log di API e Caddy (`RequestLogging`); sessione in
  background entro `ReauthenticateAfter`; codice monouso legato all'app con un verificatore (`app_challenge`);
  fuso della giornata (`TripDayDto.TimeZone`) per calendario, promemoria e widget, date con `daysBetween`;
  accorciare il viaggio chiede conferma (`ConfirmRemovedDays`); album di Immich allineati ai partecipanti e foto
  ferme per `Photos:SettleTime` dopo una modifica; push ritentate (`pushed_to`); container irrobustiti (limiti di
  memoria, `cap_drop`, Caddy non root sulla 8080), `build-region.sh` a parte, ripristino coerente con
  `restore.sh --dump`; azioni della CI fissate per SHA.
- Correzioni di gravità bassa (unite in `main` il 2026-12-05): link delle foto con l'utente dentro la firma e
  partecipazione ricontrollata (`Photos:MemberCheck`), `RevokedUsersLoader` all'avvio, rotazione del refresh atomica
  (409 entro `RotationGrace`), per email si collega solo un account senza `ExternalSubject`, e con Authelia che perde gli
  identificativi si ricollega per nome utente di lldap (`ExternalUsername`), push di un altro account solo con la sua chiave, limiti per utente (`RateLimiting:*`, 429 con coda che riparte da sola), CSP
  sulle pagine web, SignalR chiuso al blocco; cambi a 10 cifre significative, scontrini offline con `attachmentId`,
  saldi con `Int128`/`BigInt`, valuta bloccata con spese o budget, `trips.changes_pruned_version`; caricamenti su
  disco (volume `uploads`, video fino a `PHOTOS_MAX_VIDEO_MB`, 300 MB), backup degli allegati 600/700, `deploy.sh` con dump
  di homelab-edge prima delle migrazioni; `VALHALLA_THREADS` (4, ~200 MB per thread). Collaudi C-370/C-371 in
  sviluppo.
- M51 "Spostamenti porta a porta" (unita in `main` il 2026-12-06): `Journey`/`JourneyLeg` (biglietti, tratte libere,
  soste) al posto di `Transfer`; orari con `JourneySchedule` (grafo per passeggero: àncore sui biglietti, all'indietro
  prima con `arriveBy` di OTP, in avanti dopo, coincidenze, ritardo, ritrovo); blocco nella giornata
  (`Journey.Placement` = dopo la tappa X), chi guida, Casa personale (`User.Home`, mai posizione nelle risposte),
  anticipi del viaggio (`Trip.JourneyDefaults`); parcheggi e noleggi con "dove ho lasciato l'auto" (`PairedLegId`),
  "Crea il ritorno" (biglietti `NeedsTimes`), procedura in tre domande (orari e numero del biglietto facoltativi), spesa
  da una tratta (`Expense.JourneyLegId`), ritardo con notifica `JourneyDelayed`; Oggi passo per passo
  (`journey_leg_progress`), promemoria di navetta, imbarco e check-in, franchigia e liquidi nei bagagli, documenti per
  viaggiare (`travel_documents`, avvisi nell'app con `TripDto.Countries` da `ZoneCountries`), fuso e jet lag, widget.
  API `/journeys`, `/legs`, `/placement`, `/journey-defaults`, `/api/me/home`, `/api/me/documents`. Collaudi §52.
- M52 "Scelta del server" (unita in `main` il 2026-12-23): l'APK non contiene l'indirizzo di un server, si sceglie al
  primo avvio e si cambia da accesso e account (`core/server/`, `features/server/`, `files/server.json`); al cambio
  uscita dal vecchio server, pulizia e riavvio dell'app; "Esci" cancella anche le mappe scaricate. Vedi
  `docs/android.md#scelta-del-server`. Collaudi §53.
- Icona e pulizia (unite in `main` il 2026-12-03): icona da `app/tool/app_icon.py`; nessuno ha ancora installato,
  quindi documentazione e codice senza guide di aggiornamento né compatibilità con versioni vecchie.
- Correzioni prima della 1.0.0 (unite in `main` il 2026-12-24): coda
  offline legata alla persona (`owner`), che resta dopo una sessione scaduta; conflitti sull'intero elemento, vince
  l'ultima modifica fatta (`X-Edit-Age`); Casa visibile solo al proprietario, anche da durate e fermate; link dei file
  legati alla persona e validi zero minuti dopo l'uscita; fuso del luogo per oggi, orari e avvisi; rimborsi, uscite dal
  viaggio e budget con modifiche insieme; errori dei servizi facoltativi con `ExternalCalls.IsFailure`; installazione
  (`deploy.sh` ricrea l'API se cambia un segreto, `restore.sh` salva prima gli allegati attuali). Con
  `fix/indirizzo-traefik-e-aggiornamenti` in homelab-edge (rete `edge` da rifare una volta). Collaudi §54.
- Revisione grafica (in `main` il 2026-12-28): contrasti AA dei testi, ruoli colore di Material dalla palette,
  allineamenti di Viaggi, Account e Proposte, apostrofi curvi nei testi dell'app; nel sito immagini scure e schemi
  leggibili sul telefono. Sezioni del viaggio su mobile (`_CompactSections`): nome solo su quella aperta, le altre con
  l'icona e il nome come suggerimento.
- M53 "Biglietti e condivisione da Android" (unita in `main` il 2026-12-29): carte d'imbarco
  `.pkpass` lette nell'app (`boarding_pass.dart`, aeroporti in `assets/airports.json` da `app/tool/airports.py`), foglio
  che crea o completa un biglietto, file nei documenti solo con la spunta; condivisione da altre app
  (`IncomingActivity`, `features/incoming/`); luogo da un link con `POST /api/places/resolve-link` (link brevi di Google
  Maps aperti dal server, `Places:ResolveShortLinks`). Collaudi §55.
- M54 "Cronologia e recupero" (unita in `main` il 2026-12-29): `GET /api/trips/{id}/history` (chi, che cosa, quando,
  mai i valori; voci `stopmove`, `dayorder`, `dayswap`... fuori da `EditedEntities`), tappe eliminate recuperabili per 30
  giorni (`deleted_stops`, `DeletedStopService`, `POST .../stops/{id}/restore`), **Annulla** dopo l'eliminazione e foglio
  Cronologia nel menu del viaggio. Collaudi §56.
- Prossimo lavoro: i collaudi sul campo in `COLLAUDI.md`. Segnare lì esiti e note; le correzioni nate da un
  collaudo citano il codice della prova nel commit (es. `fix C-31: ...`).
- Piano originale: `~/.claude/plans/ho-bisogno-di-realizzare-rustling-hare.md`.

## Struttura

| Cartella | Contenuto |
|---|---|
| `app/` | Flutter 3.50.1, web e Android (niente iOS). `lib/core` (api Dio, offline, mappe, tema, l10n), `lib/features/{auth,admin,home,places,trips}` |
| `app/lib/features/trips/receipts/` | foto degli scontrini: fotocamera con `image_picker` (`_io`) / non disponibile (`_web`) |
| `backend/` | .NET 10: `TravelPlanner.Api` (endpoint minimal API, SignalR, auth), `.Application`, `.Domain`, `.Infrastructure` (EF Core + Npgsql + NetTopologySuite, Valhalla/OTP/Photon, OR-Tools, QuestPDF); client OpenID Connect in `Api/Auth` |
| `backend/tests/TravelPlanner.Tests` | integration test con Postgres/PostGIS in Testcontainers |
| `infra/` | compose di produzione (dietro homelab-edge) e sviluppo (Postgres proprio), Caddyfile (Caddy interno), `edge/service.toml` (dichiarazione per homelab-edge), `regions/*.env`, `scripts/` (deploy, restore, auth-dev, immich-dev, build-region, build-basemap; `lib/env.sh` legge il `.env` come docker compose, mai `source`) |
| `docs/` | sito Zensical (`mkdocs.yml`); `docs/prepare.py` copia golden e font prima della build |
| `.github/workflows/` | `app`, `backend` (rami), `images` (solo tag `v*` → GHCR), `android` (tag → APK firmato nella release, per Komi Store e Obtainium), `docs` (Pages) |

Scelte da rispettare:
- Accesso **solo con Authelia** (OpenID Connect, codice + PKCE), utenti e gruppi in **lldap**, nessun accesso di
  riserva. L'API fa da client confidenziale e poi emette **i propri token** come prima (access JWT + refresh a
  rotazione); all'app arriva solo un codice monouso da scambiare. Gruppo `travel-planner` per entrare,
  `travel-planner-admin` per il ruolo Admin (ricalcolato a ogni accesso); account legato al `sub`, la prima volta
  per email. Togliere l'accesso: blocco immediato dalla pagina Utenti, altrimenti vale al più tardi dopo
  `Auth:ReauthenticateAfter` (30 giorni). Nei test Authelia è `FakeOidcProvider`.
- Ingresso, accesso, database e aggiornamenti **solo da homelab-edge** (`../homelab-edge`, repository accanto, anche
  sul server), niente modalità standalone né copie del kit: le modifiche all'accesso si fanno là. Travel Planner ha
  solo la dichiarazione `infra/edge/service.toml` (letta da `optional_include` di `homelab-edge/services.toml`) e le
  etichette di Traefik su Caddy; reti esterne `edge` e `homelab-db`; segreto del client e backup dell'accesso da
  `HOMELAB_EDGE_DIR` (predefinita `../../homelab-edge` rispetto a `infra/`). Caddy non ha porte pubbliche; l'API ha
  l'alias `travel-planner-api`. L'IP del client si crede solo a Traefik dal suo indirizzo fisso (`TRAEFIK_ADDRESS`,
  Caddy) e, nell'API, solo alla rete interna del progetto (`Proxy:TrustedNetworks`): mai a tutte le reti private.
- Database: in produzione il PostgreSQL condiviso di homelab-edge (`databases.toml` lì), con l'**account dedicato**
  `POSTGRES_USER` (proprietario del solo database, non superutente) per API e backup, al più 20 connessioni
  (`Maximum Pool Size`: il server ne ha 50 anche per car-tracking; parametri regolati da `database.py setup` di
  homelab-edge); in sviluppo il Postgres di `docker-compose.dev.yml`. Niente nelle migrazioni che richieda il superutente (estensioni nuove: in
  `databases.toml` di homelab-edge).
- Servizi di percorso e ricerca (Valhalla, OpenTripPlanner, Photon) **facoltativi**: senza, l'API stima le tratte
  e usa l'istanza Photon di riserva. Photon proprio è un servizio comune di homelab-edge (profilo `geocoding` là,
  `GEOCODING_URL=http://homelab-photon:2322`), condiviso con car-tracking. Le zone coperte arrivano da `GET /api/regions`.
- `applicationId` Android **`io.github.denisferrero.travelplanner`** (anche `namespace` e pacchetto Kotlin), definitivo: per
  Android un ID diverso è un'altra app. Lo stesso nome è in Firebase e in `Push:AndroidPackage`.
- Server **scelto nell'app Android** (il web usa il dominio da cui è aperto); `API_BASE_URL` solo per lo sviluppo.
  L'indirizzo si legge sempre con `apiBaseUrl`, che vale per l'isolate: chi gira ad app chiusa chiama prima
  `activateSavedServer`. Cambiando server niente del vecchio deve arrivare al nuovo: il nuovo indirizzo si usa solo
  dopo il riavvio, a pulizia finita (`serverSwitchProvider`, `prepareServer`). Un dato nuovo salvato sul telefono va
  aggiunto a `wipeServerData`.
- Offline con **sembast** (JSON) e un intercettore Dio con cache e coda; i file grandi (mappe offline, foto in coda)
  stanno in file nella cartella privata dell'app, non in sembast.
- Meteo da Open-Meteo chiamato **dall'API** (mai dall'app), facoltativo (`Weather:Enabled`): senza risposta le giornate restano senza previsione.
  Gli avvisi di pioggia li decide il server (`RainAlertService`, spento nei test: lì si chiama il servizio con
  l'orologio finto); l'app mostra i segni dalla risposta di `/weather` (`rain` null = previsione oraria assente).
- Cambi delle valute dai file XML della **BCE**, chiamati **dall'API** e salvati in `exchange_rates`, facoltativi
  (`ExchangeRates:Enabled`): senza risposta nessun suggerimento, il cambio si scrive a mano.
- Foto in **Immich** (facoltativo, `Photos:Enabled`): l'API crea un album per viaggio con un utente di servizio
  (**non** amministratore: basta una chiave API con tutti i permessi) e lo condivide per email; l'app passa sempre
  dall'API (link firmati), mai direttamente da Immich. Album `<numero> - <nome>` (stesso nome della cartella degli
  allegati); al caricamento descrizione e tag arrivano **solo** con il file XMP (via API solo per i doppioni); dopo,
  **al più una modifica per foto a ogni giro** di `TripFolderWorker`, confrontando con lo stato reale di Immich:
  in Immich 3.4 due letture dei metadati sovrapposte (ogni modifica di tag o descrizione ne fa una, e sposta il
  file con il modello di archiviazione) perdono descrizione, tag, data e posizione. Mai toccare data e GPS dello
  scatto; posizione della tappa solo per foto senza GPS, segnata come ricavata.
- Configurazione della mappa servita dall'API (`GET /api/map`): l'app non si ricompila per cambiarla.
- Scontrini **solo come foto** (fotocamera, `image_picker`): niente lettura del testo né Google Play services;
  importo e descrizione si scrivono a mano.
- Segreti **solo come file** montati in sola lettura (`/run/secrets/...`, letti con `XFile`), mai in `environment`
  dei compose né nel `.env`: il proxy dell'API di Docker di homelab-edge mostra le variabili d'ambiente dei
  container. Password del database = il file di homelab-edge (`database/data/secrets/db_travelplanner`); chiave dei
  token, pepe, chiave di Immich e file di Firebase in `infra/secrets` (ignorata da git). Senza i file (sviluppo, test)
  valgono gli user-secrets o appsettings.
- Backup del **database da homelab-edge** (dump notturni e `pg_amcheck` settimanale, ripristino con
  `database.py restore`); Travel Planner salva solo gli allegati (`backup.sh`, senza rete) e mostra entrambi in
  Stato del sistema.
- APK: compilato senza firma in un job senza segreti (`UNSIGNED_RELEASE`), firmato a parte con il solo `apksigner` e con
  il certificato controllato. `latest`, `X` e `X.Y` delle immagini solo in avanti (`.github/scripts/image-tags.sh`).
- Rilasci: i job che pubblicano (immagini, APK) usano l'ambiente GitHub `release` (approvazione, solo tag `v*`,
  segreti della firma solo lì); tag `v*` protetti da un ruleset (`docs/ci-cd.md#rilasci-protetti`).
- Versioni: tag `vX.Y.Z` o, per le pre-release, `vX.Y.Z-rc.N` (N 1–98, mai `latest`); `versionCode` =
  (X·10000 + Y·100 + Z)·100 + 99 per le stabili, + N per le pre-release (`docs/ci-cd.md#pre-release`).
- Spese **solo in Travel Planner** (niente collegamenti a Tricount o altri gestori); "Esporta i miei dati" **senza
  foto** (restano negli album di Immich).
- Notifiche del gruppo **solo push** (decisione del 2026-12-03, sostituisce "niente FCM"): **FCM** su Android e
  **Web Push** standard nel browser (niente SDK JS di Firebase), contenuto **sempre cifrato** per il dispositivo, testo
  scritto dal server nella lingua del dispositivo (`PushTexts`, allineato a `notificationText`). Firebase si avvia
  con le opzioni date dall'API (`GET /api/push/config`): niente `google-services.json` nell'APK; senza Firebase sul
  server o senza servizi Google le notifiche restano nell'elenco dell'app. Niente servizi in primo piano, ntfy o
  UnifiedPush. Segreto dell'account di servizio come file (`Push:FcmServiceAccount`).
- Promemoria Android **locali + controllo periodico** (WorkManager, 15 min). Il controllo in background usa una
  sessione propria (`POST /api/auth/background`), mai il refresh token dell'app (la rotazione chiuderebbe tutte le
  sessioni); app, background e ricezione push con l'app chiusa condividono `device_notifications.json`.
- Widget Android **senza logica nativa**: l'app (e il controllo in background, attivo finché c'è un widget) scrive
  in `files/home_widget.json` le voci dei prossimi giorni già tradotte; `TripWidgetProvider.kt` sceglie quella del
  momento e si ridisegna all'inizio della successiva. Nessuna dipendenza (niente `home_widget`).

## Comandi

Flutter è in `~/flutter/bin`, non nel PATH di Git Bash: `export PATH="$PATH:$HOME/flutter/bin"`.

```bash
# sviluppo
docker compose -f infra/docker-compose.dev.yml --env-file infra/.env up -d   # Postgres/PostGIS
infra/scripts/auth-dev.sh            # ../homelab-edge/kit/dev.sh: Authelia su https://127.0.0.1:9091, lldap :17170, Mailpit :8026; utenti amministratore/bea/ospite, password travelplanner-dev
dotnet run --project backend/src/TravelPlanner.Api                          # http://localhost:5147
cd app && flutter run -d chrome
# foto: Immich (:2283) nel profilo photos; lo script attiva le foto nei segreti utente dell'API
docker compose -f infra/docker-compose.dev.yml --env-file infra/.env --profile photos up -d && infra/scripts/immich-dev.sh

# test
dotnet test backend                       # serve Docker
cd app && flutter analyze && flutter test
flutter test --update-goldens test/goldens_test.dart   # dopo modifiche volute all'interfaccia

# Android
flutter build apk --release --split-per-abi

# documentazione
pip install -r docs/requirements.txt && python docs/prepare.py && zensical build --strict
```

Testi dell'app: `app/lib/l10n/app_it.arb`, `app_en.arb` e `app_es.arb`, poi `flutter gen-l10n`; nel codice si usa
il getter globale `l10n`. Il server traduce i messaggi italiani in inglese e spagnolo al confine HTTP
(`messages.en.json`, `messages.es.json`: un messaggio nuovo va in entrambi, un test lo controlla).

## Convenzioni

- Testi dell'app (`.arb`) e messaggi del server (codice e `messages.*.json`) con l'apostrofo curvo (’). Nel sito, un'immagine con il golden scuro si mette due volte:
  `#only-light` e `#only-dark`.
- Testi per l'utente, commenti, documentazione e riepiloghi finali **in italiano**; identificatori in inglese.
- Flutter 3.50: importare `package:material_ui/material_ui.dart` (`flutter/material.dart` è deprecato).
- Ogni schermata ha golden desktop (1440×900) e mobile (390×844) in `app/test/goldens/`: rigenerarli e
  **guardarli** prima del commit. In CI i golden non girano (generati su Windows).
- Colori sempre da `AppColors` (`lib/core/theme/app_theme.dart`, palette chiara e scura scelta dal tema attuale)
  o dal `Theme`, mai colori fissi pensati per il fondo chiaro: per i fondi pieni con testo bianco `inkFill`,
  `waterFill`, `errorFill`; testo sul sentiero `onTrail`; colori di categorie o scelti dall'utente con
  `AppColors.adapt`. I colori dei testi devono superare 4,5:1 su ogni fondo della palette (`theme_test.dart`);
  `contour` solo per bordi e linee, mai per testi. Le schermate principali hanno anche golden scuri (`goldens/dark_*`). Lo stile scuro della
  mappa vettoriale si rigenera con `python app/tool/dark_map_theme.py` se cambia quello chiaro.
- Font Overpass corretto da `python app/tool/fix_fonts.py` (in GDEF il "·" e gli accenti da soli erano segni
  diacritici, larghi zero): rilanciarlo se si aggiorna il font, che sta anche nel backend per i PDF.
- Icona (launcher Android adattiva e monocromatica, avvio, icone e favicon del web, badge delle notifiche nel
  browser, logo del sito) disegnata da `python app/tool/app_icon.py`: si cambia lì e si rilancia, mai a mano.
- Git:
  - un ramo per milestone o correzione (`feature/m14-...`, `fix/...`), commit in italiano;
  - i commit terminano con `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`;
  - merge in `main` (`--no-ff`, messaggio "Merge Mxx: ...") **solo quando l'utente lo chiede**;
  - il push lo fa l'utente.

## Insidie dell'ambiente (Windows, Git Bash)

- Heredoc con apostrofi italiani si rompono in Bash: scrivere file e script con Write, poi eseguirli.
- Git Bash converte argomenti come `/photon/...` in percorsi Windows: per i comandi docker usare
  `MSYS2_ARG_CONV_EXCL="/photon"` (non `MSYS_NO_PATHCONV`, che rompe altro). `docker compose -v C:/...` non
  funziona: usare cartelle sotto `infra/data/`.
- Nei widget test le operazioni dirette su sembast vanno in `inFakeTime(tester, ...)` (`test/helpers.dart`), non
  in `runAsync`.
- Build Android di rilascio: il lint di rilascio è spento perché si blocca su `image_picker_android`. L'SDK Android è installato.
- In sviluppo OTP è sulla porta 8090 (la 8080 è occupata da un altro container).
- Valhalla di sviluppo: `valhalla_build_tiles` può fermarsi con "Tile file might be corrupted" (scrittura sulla
  cartella di Windows); al riavvio servirebbe le tile incomplete senza dirlo. Fermarlo, cancellare
  `infra/data/valhalla/valhalla_tiles*` e `file_hashes.txt` (resta il `.osm.pbf`) e ricrearlo.
- Immich di sviluppo: il database sta in un volume Docker (Postgres su una cartella di Windows non parte); i test
  di integrazione usano l'ambiente `Testing`, quindi i segreti utente (foto attive) non li toccano.
- Su Android le foto si scelgono con il canale nativo `travel_planner/media` (`MainActivity.kt`): con
  `ACCESS_MEDIA_LOCATION` legge l'originale con il GPS. Il picker di sistema di Android 14+ (Photo Picker) lo
  conserva; `file_picker` invece no. Il canale restituisce una copia in `cache/picked` (percorso e dimensione), mai i
  byte: un video da 300 MB non sta nella memoria Java né passa da un canale; Dart lo invia con
  `MultipartFile.fromFile` o lo sposta nella coda (`OfflineFiles.adopt`), poi `release` cancella le copie.
- Authelia di sviluppo (homelab-edge, dati in `../homelab-edge/kit/data/dev`, progetto compose `homelab-edge-dev`):
  dominio del cookie `127.0.0.1` (non accetta `localhost`), HTTPS con certificato autofirmato
  `kit/data/dev/secrets/tls.crt` (l'API si fida solo di quello, `Oidc:BackchannelCertificatePath`; il browser va
  fatto accettare una volta). Si avvia con `auth-dev.sh`, si ferma con
  `docker compose -f ../homelab-edge/docker-compose.dev.yml stop`. La Mailpit di Authelia è sulla **8026**.
- Passkey in sviluppo: solo con `DEV_POLICY=two_factor` e Authelia su `https://auth.edge.localhost:9091`
  (WebAuthn non accetta un IP). Chrome risolve `*.localhost`, .NET su Windows no: per l'API serve `hosts` o, nelle
  prove, un proxy CONNECT locale con `HTTPS_PROXY`. Una passkey registrata in un browser di prova chiuso resta in
  Authelia: `authelia storage user webauthn delete <utente> --all --config /config/configuration.yml`.
- Docker Desktop: un file montato da solo dalla cartella dei segreti di homelab-edge non si legge da un utente non
  root (I/O error); sul server Linux sì. Nelle prove locali della produzione `OIDC_CLIENT_SECRET_FILE` su una copia. Immich nel container la raggiunge come `host.docker.internal:9091`
  (secondo cookie e SAN del certificato). In lldap l'identificativo `admin` è l'utente interno.
- Authelia risponde 303 (non 302) alla richiesta di autorizzazione; nei test con il browser simulato accettare
  entrambi.
- Heredoc in Bash: anche `\\` diventa `\` (rompe Python e Dart): usare Write.
- Emulatore Android: `infra/scripts/android-emulator.sh`. `sdkmanager` ora delega alla CLI `android sdk`, che
  vuole i pacchetti con `/` (`system-images/android-35/...`); gli AVD si scrivono a mano (lo fa lo script).
