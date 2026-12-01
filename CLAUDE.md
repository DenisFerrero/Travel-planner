# Travel Planner

Pianificatore di viaggi per un gruppo di amici: luoghi salvati, viaggi divisi in giornate con tappe, tratte a
piedi/bici/auto/mezzi pubblici, ottimizzazione dell'ordine, modifiche insieme in tempo reale, uso offline su
Android, spese con saldi, documenti e spese lette dagli scontrini. Accesso solo su invito.

La documentazione per gli utenti e per chi installa è in `docs/` (sito su GitHub Pages): leggere lì prima di
cambiare comportamenti già descritti, e aggiornarla insieme al codice.

## Stato

- Milestone M0–M27 completate e unite in `main` (ultime, 2026-11-30: M14 esportazione, M15 notifiche, M16 saldi,
  M17 meteo, M18 copia di viaggi e giornate, M19 foto con Immich, M20 spese divise per quote o importi, M21 spagnolo, M22 foto complete, M23 liste da fare e bagagli, M24
  budget previsto, M25 proposte e voti, M26 pagina ricordo condivisibile, M27 notifiche Android).
- Sul ramo `feature/m28-in-viaggio` (da unire): M28 modalità In viaggio (scheda Oggi, Naviga, ritardo del gruppo),
  sopra `fix/rifiniture-m23-m27` (liste e budget nel PDF, Condividi della pagina ricordo, contatore delle notifiche).
- M29 spostamenti lunghi (voli, treni, traghetti, bus tra città, con orari locali e fusi ricavati dalla
  posizione) sul ramo `feature/m29-spostamenti`, da unire.
- M30 cambi delle valute proposti dalla BCE (e promemoria degli spostamenti solo a chi viaggia) sul ramo
  `feature/m30-cambi`, da unire.
- M31 importare i luoghi (Google Takeout JSON/CSV, KML/KMZ, GPX, con anteprima e doppioni) sul ramo
  `feature/m31-importa-luoghi`, da unire.
- M32 diario e "ci siamo stati" (spunta del gruppo, voti personali alle tappe, diario delle giornate, voti sui luoghi
  salvati, opzione della pagina ricordo, notifica `DiaryAdded` raggruppata) sul ramo `feature/m32-diario`, da unire.
- M33 widget Android (viaggio di oggi o prossimo, calcolato in Dart e letto dal widget nativo) sul ramo
  `feature/m33-widget`, da unire.
- M34 tema scuro (Dispositivo/Chiaro/Scuro dall'Account, mappa notturna, pagina ricordo con
  `prefers-color-scheme`) sul ramo `feature/m34-tema-scuro`, da unire.
- Prossimo lavoro: i collaudi sul campo in `COLLAUDI.md`. Segnare lì esiti e note; le correzioni nate da un
  collaudo citano il codice della prova nel commit (es. `fix C-31: ...`).
- Piano originale: `~/.claude/plans/ho-bisogno-di-realizzare-rustling-hare.md`.

## Struttura

| Cartella | Contenuto |
|---|---|
| `app/` | Flutter 3.50.1, web e Android (niente iOS). `lib/core` (api Dio, offline, mappe, tema, l10n), `lib/features/{auth,admin,home,places,trips}` |
| `app/lib/features/trips/receipts/` | lettura scontrini: `receipt_parser.dart` (Dart puro), scanner ML Kit (`_io`) / non disponibile (`_web`) |
| `backend/` | .NET 10: `TravelPlanner.Api` (endpoint minimal API, SignalR, auth), `.Application`, `.Domain`, `.Infrastructure` (EF Core + Npgsql + NetTopologySuite, Valhalla/OTP/Photon, OR-Tools, MailKit, QuestPDF) |
| `backend/tests/TravelPlanner.Tests` | integration test con Postgres/PostGIS in Testcontainers |
| `infra/` | compose di produzione e sviluppo, Caddyfile, `regions/*.env`, `photon/`, `scripts/` (deploy, restore, build-region, build-basemap, build-geocoding) |
| `docs/` | sito Zensical (`mkdocs.yml`); `docs/prepare.py` copia golden e font prima della build |
| `.github/workflows/` | `app`, `backend` (rami), `images` (main e tag → GHCR), `docs` (Pages) |

Scelte da rispettare:
- Servizi di percorso e ricerca (Valhalla, OpenTripPlanner, Photon) **facoltativi**: senza, l'API stima le tratte
  e usa l'istanza Photon di riserva. Le zone coperte arrivano da `GET /api/regions`.
- Offline con **sembast** (JSON) e un intercettore Dio con cache e coda; i file grandi (mappe offline, foto in coda)
  stanno in file nella cartella privata dell'app, non in sembast.
- Meteo da Open-Meteo chiamato **dall'API** (mai dall'app), facoltativo (`Weather:Enabled`): senza risposta le giornate restano senza previsione.
- Cambi delle valute dai file XML della **BCE**, chiamati **dall'API** e salvati in `exchange_rates`, facoltativi
  (`ExchangeRates:Enabled`): senza risposta nessun suggerimento, il cambio si scrive a mano.
- Foto in **Immich** (facoltativo, `Photos:Enabled`): l'API crea un album per viaggio con un utente di servizio e lo
  condivide per email; l'app passa sempre dall'API (link firmati), mai direttamente da Immich.
- Configurazione della mappa servita dall'API (`GET /api/map`): l'app non si ricompila per cambiarla.
- Scontrini letti **solo sul telefono** (ML Kit via Google Play services, nessun servizio esterno). Il
  riconoscimento del testo del plugin è sostituito in `app/android/app/build.gradle.kts` con la versione Play
  services (quella inclusa pesa ~11 MB per architettura).
- Notifiche Android **locali + controllo periodico** (WorkManager, 15 min), **niente FCM** né servizi push esterni.
  Il controllo in background usa una sessione propria (`POST /api/auth/background`), mai il refresh token dell'app
  (la rotazione chiuderebbe tutte le sessioni); app e background condividono `device_notifications.json`.
- Widget Android **senza logica nativa**: l'app (e il controllo in background, attivo finché c'è un widget) scrive
  in `files/home_widget.json` le voci dei prossimi giorni già tradotte; `TripWidgetProvider.kt` sceglie quella del
  momento e si ridisegna all'inizio della successiva. Nessuna dipendenza (niente `home_widget`).

## Comandi

Flutter è in `~/flutter/bin`, non nel PATH di Git Bash: `export PATH="$PATH:$HOME/flutter/bin"`.

```bash
# sviluppo
docker compose -f infra/docker-compose.dev.yml --env-file infra/.env up -d   # Postgres/PostGIS, Mailpit (:8025)
dotnet run --project backend/src/TravelPlanner.Api                          # http://localhost:5147
cd app && flutter run -d chrome
# foto: Immich (:2283) nel profilo photos; lo script attiva le foto nei segreti utente dell'API
docker compose -f infra/docker-compose.dev.yml --env-file infra/.env --profile photos up -d && infra/scripts/immich-dev.sh

# test
dotnet test backend                       # serve Docker
cd app && flutter analyze && flutter test
flutter test --update-goldens test/goldens_test.dart   # dopo modifiche volute all'interfaccia

# Android
flutter build apk --release --split-per-abi --dart-define=API_BASE_URL=https://<dominio>

# documentazione
pip install -r docs/requirements.txt && python docs/prepare.py && zensical build --strict
```

Testi dell'app: `app/lib/l10n/app_it.arb`, `app_en.arb` e `app_es.arb`, poi `flutter gen-l10n`; nel codice si usa
il getter globale `l10n`. Il server traduce i messaggi italiani in inglese e spagnolo al confine HTTP
(`messages.en.json`, `messages.es.json`: un messaggio nuovo va in entrambi, un test lo controlla).

## Convenzioni

- Testi per l'utente, commenti, documentazione e riepiloghi finali **in italiano**; identificatori in inglese.
- Flutter 3.50: importare `package:material_ui/material_ui.dart` (`flutter/material.dart` è deprecato).
- Ogni schermata ha golden desktop (1440×900) e mobile (390×844) in `app/test/goldens/`: rigenerarli e
  **guardarli** prima del commit. In CI i golden non girano (generati su Windows).
- Colori sempre da `AppColors` (`lib/core/theme/app_theme.dart`, palette chiara e scura scelta dal tema attuale)
  o dal `Theme`, mai colori fissi pensati per il fondo chiaro: per i fondi pieni con testo bianco `inkFill`,
  `waterFill`, `errorFill`; testo sul sentiero `onTrail`; colori di categorie o scelti dall'utente con
  `AppColors.adapt`. Le schermate principali hanno anche golden scuri (`goldens/dark_*`). Lo stile scuro della
  mappa vettoriale si rigenera con `python app/tool/dark_map_theme.py` se cambia quello chiaro.
- Nuove letture di scontrini: file JSON in `app/test/fixtures/receipts/` (`expected` + `lines` copiate dall'app
  con "Copia il testo letto"); mai foto nel repository.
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
- Build Android di rilascio: `proguard-rules.pro` serve per R8 (modelli ML Kit non inclusi) e il lint di
  rilascio è spento perché si blocca su `image_picker_android`. L'SDK Android è installato.
- In sviluppo OTP è sulla porta 8090 (la 8080 è occupata da un altro container).
- Immich di sviluppo: il database sta in un volume Docker (Postgres su una cartella di Windows non parte); i test
  di integrazione usano l'ambiente `Testing`, quindi i segreti utente (foto attive) non li toccano.
- Su Android le foto si scelgono con il canale nativo `travel_planner/media` (`MainActivity.kt`): con
  `ACCESS_MEDIA_LOCATION` legge l'originale con il GPS. Il picker di sistema di Android 14+ (Photo Picker) lo
  conserva; `file_picker` invece no.
- Emulatore Android: `infra/scripts/android-emulator.sh`. `sdkmanager` ora delega alla CLI `android sdk`, che
  vuole i pacchetti con `/` (`system-images/android-35/...`); gli AVD si scrivono a mano (lo fa lo script).
