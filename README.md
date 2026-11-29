# Travel-planner

Applicazione web + Android per pianificare viaggi, punti di interesse e giornate con percorsi a piedi, in bici, in auto e con i mezzi pubblici.

| Cartella | Contenuto |
|---|---|
| `app/` | Client Flutter (web + Android) |
| `backend/` | API ASP.NET Core (.NET 10), PostgreSQL/PostGIS |
| `infra/` | Docker Compose, Valhalla, OpenTripPlanner, script di provisioning |

## Avvio rapido (sviluppo)

```bash
cp infra/.env.example infra/.env
docker compose -f infra/docker-compose.dev.yml --env-file infra/.env up -d
dotnet run --project backend/src/TravelPlanner.Api
# http://localhost:5147/health
```

Vedi `infra/README.md` per routing (Valhalla/OTP).

## Autenticazione

Accesso solo su invito: gli account li crea un amministratore (`/api/admin/users`); il primo amministratore
si configura con `Auth__BootstrapAdmins__0=<email>` (in sviluppo: `admin@travelplanner.local`) e viene creato all'avvio.

Accesso senza password: `POST /api/auth/otp/request` invia un codice di 6 cifre via email solo agli account registrati e attivi
(in sviluppo su Mailpit, http://localhost:8025),
`POST /api/auth/otp/verify` restituisce un access token JWT (15 min) e un refresh token a rotazione (60 giorni).
I client web passano `"useCookie": true` per ricevere il refresh token in un cookie HttpOnly.
Esempi in `backend/src/TravelPlanner.Api/TravelPlanner.Api.http`.

In produzione vanno impostati come segreti `Jwt__SigningKey`, `Security__HashPepper` (min. 32 caratteri) e la sezione `Smtp`.

## Luoghi, collezioni e tag

Ogni utente salva i propri punti di interesse (`/api/places`), indipendenti dai viaggi, e li organizza in
collezioni (`/api/collections`) e tag (`/api/tags`). L'elenco dei luoghi si filtra per testo, categoria, tag,
collezione, area visibile della mappa (bbox) o distanza da un punto (PostGIS, colonna `geography`).
La ricerca di nuovi luoghi usa OpenStreetMap tramite Photon (`/api/geocoding/search` e `/reverse`):
in sviluppo l'istanza pubblica `photon.komoot.io` (uso moderato), in produzione un'istanza self-hosted
(`Geocoding__PhotonBaseUrl`).

## Viaggi, giornate e tappe

Un viaggio (`/api/trips`) ha una giornata per ogni data; cambiando la data di inizio le giornate si spostano
con le loro tappe. Le tappe nascono da un luogo salvato (nome e coordinate vengono copiati) o da nome e
coordinate, si riordinano e si spostano tra giornate (`/stops/{id}/move`). Gli orari si calcolano a cascata
dall'ora di partenza della giornata; una tappa con orario fisso non inizia prima di quell'ora e, se non si
arriva in tempo, il ritardo viene segnalato. I tempi di spostamento tra le tappe arrivano con le tratte (M4).

Partecipanti e ruoli: proprietario (gestisce partecipanti, elimina il viaggio), può modificare, può vedere.
Si aggiungono solo persone che hanno già un account. Ogni modifica incrementa la versione del viaggio e
finisce nel registro `/api/trips/{id}/changes?since=N`, base per il realtime (M6) e l'offline (M7).

## Test

```bash
dotnet test backend   # richiede Docker: gli integration test avviano Postgres/PostGIS con Testcontainers
```
