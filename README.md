# Travel-planner

Applicazione web + Android per pianificare viaggi, punti di interesse e giornate con percorsi a piedi, in bici, in auto e con i mezzi pubblici.

| Cartella | Contenuto |
|---|---|
| `app/` | Client Flutter (web + Android) |
| `backend/` | API ASP.NET Core (.NET 10), PostgreSQL/PostGIS |
| `infra/` | Docker Compose, Valhalla, OpenTripPlanner, script di provisioning |
| `docs/` | Documentazione (Zensical), pubblicata su GitHub Pages |

Documentazione completa: <https://denisferrero.github.io/Travel-planner/>. L'app è in italiano, inglese e spagnolo.

## Avvio rapido (sviluppo)

```bash
cp infra/.env.example infra/.env
docker compose -f infra/docker-compose.dev.yml --env-file infra/.env up -d
dotnet run --project backend/src/TravelPlanner.Api
# http://localhost:5147/health
```

Vedi `infra/README.md` per routing (Valhalla/OTP).

## Autenticazione

Accesso con [Authelia](https://www.authelia.com) (OpenID Connect), utenti e gruppi in lldap: vedi
`docs/accesso.md`. In sviluppo `infra/scripts/auth-dev.sh` prepara Authelia e gli utenti di prova con homelab-edge,
clonato accanto a questo repository.

`GET /api/auth/oidc/start` porta alla pagina di Authelia; al ritorno l'API rimanda all'app con un codice monouso, che
`POST /api/auth/oidc/exchange` scambia con un access token JWT (15 min) e un refresh token a rotazione (60 giorni).
I client web passano `"useCookie": true` per ricevere il refresh token in un cookie HttpOnly.
Esempi in `backend/src/TravelPlanner.Api/TravelPlanner.Api.http`.

In produzione vanno impostati come segreti `Jwt__SigningKey`, `Security__HashPepper` (min. 32 caratteri) e la sezione `Oidc`
(segreto del client generato da homelab-edge).

## Luoghi, collezioni e tag

Ogni utente salva i propri punti di interesse (`/api/places`), indipendenti dai viaggi, e li organizza in
collezioni (`/api/collections`) e tag (`/api/tags`). L'elenco dei luoghi si filtra per testo, categoria, tag,
collezione, area visibile della mappa (bbox) o distanza da un punto (PostGIS, colonna `geography`).
La ricerca di nuovi luoghi usa OpenStreetMap tramite Photon (`/api/geocoding/search` e `/reverse`), nella lingua
della richiesta: in sviluppo l'istanza pubblica `photon.komoot.io` (uso moderato), in produzione quella
self-hosted del profilo `geocoding` (`infra/scripts/build-geocoding.sh`), che porta anche orari, sito e telefono,
con l'istanza pubblica come riserva (`Geocoding__FallbackBaseUrl`). Le zone coperte dall'installazione sono in
`GET /api/regions`.

## Viaggi, giornate e tappe

Un viaggio (`/api/trips`) ha una giornata per ogni data; cambiando la data di inizio le giornate si spostano
con le loro tappe. Le tappe nascono da un luogo salvato (nome e coordinate vengono copiati) o da nome e
coordinate, si riordinano e si spostano tra giornate (`/stops/{id}/move`). Gli orari si calcolano a cascata
dall'ora di partenza della giornata; una tappa con orario fisso non inizia prima di quell'ora e, se non si
arriva in tempo, il ritardo viene segnalato. Tra una tappa e l'altra il tempo di spostamento viene dalla tratta.

Partecipanti e ruoli: proprietario (gestisce partecipanti, elimina il viaggio), può modificare, può vedere
(dettagli in `docs/ruoli.md`).
Si aggiungono solo persone che hanno già un account. Ogni modifica incrementa la versione del viaggio e
finisce nel registro `/api/trips/{id}/changes?since=N`, base per il realtime (M6) e l'offline (M7).

## Tratte e mappa

Ogni tappa (tranne la prima) ha la tratta per arrivarci: a piedi, in bici, in auto o con i mezzi. La giornata ha
un mezzo predefinito; la singola tratta può cambiarlo e scegliere tra le alternative
(`PUT /api/trips/{id}/stops/{stopId}/leg`). Piedi, bici e auto vengono da **Valhalla**; i mezzi pubblici da
**OpenTripPlanner**, calcolati sull'orario reale di partenza dalla tappa precedente (linee, fermate, cambi).
I percorsi si salvano in cache in `route_cache`.

Per a piedi, bici e auto si possono scegliere le strade: sulla mappa si aggiungono fino a 5 punti di passaggio
(`via` nella stessa chiamata), da cui Valhalla fa passare il percorso. Se cambia la tappa precedente (riordino,
spostamento, eliminazione) alternativa e punti di passaggio si azzerano; il mezzo scelto resta.

Orari di apertura nel formato OpenStreetMap (`Tu-Su 09:00-19:00`, più fasce, aperture oltre la mezzanotte):
la giornata segnala le tappe in cui si arriva prima dell'apertura, dopo la chiusura, nel giorno di chiusura
o in cui il luogo chiude prima della fine della visita (`opening` nella tappa).

Entrambi i servizi sono **facoltativi**: spenti, disattivati o irraggiungibili, l'API stima la tratta in linea
d'aria e lo dice (`source: "estimate"`, `estimateReason`). Dettagli e comandi in [infra/README.md](infra/README.md).

L'app mostra le tratte nella timeline e la mappa della giornata (affiancata sopra i 1200 px, con il pulsante
"Mappa" su schermi più stretti). Lo sfondo è il basemap vettoriale indicato dall'API (`Map:BasemapUrl`,
vedi [infra/README.md](infra/README.md#mappa-e-mappe-offline)); senza, i tile raster indicati dall'API
(`Map:TileUrl`) o, in mancanza, quelli di `--dart-define=MAP_TILE_URL=...` (predefinito: tile di OpenStreetMap,
adatte solo allo sviluppo).

## Pernottamenti, partenza e arrivo

Un viaggio ha i suoi pernottamenti (`POST/PUT/DELETE /api/trips/{id}/lodgings`): un alloggio, da un luogo salvato o
da nome e coordinate, con la prima notte (`checkIn`, anche la sera prima del primo giorno) e il numero di notti.
Le notti di due alloggi non possono sovrapporsi.

Ogni giornata ha un punto di partenza e uno di arrivo (`start`/`end` nella giornata). Se non si sceglie nulla
(`Auto`) sono consigliati dai pernottamenti: si parte dall'alloggio della notte prima (il primo giorno, da quello
della sera stessa) e si arriva a quello della notte. Con `PATCH /api/trips/{id}/days/{dayId}` si può scegliere
un altro alloggio (`Lodging`), un punto qualsiasi per i viaggi on the road (`Custom`, con un luogo salvato o
coordinate) oppure nessuno (`None`). Con un punto di partenza la prima tappa ha la sua tratta e gli orari partono
da lì; il punto di arrivo aggiunge la tratta di rientro (`end.leg`) e l'ora di arrivo. Una giornata senza tappe
con partenza e arrivo diversi mostra il trasferimento. L'ottimizzazione usa partenza e arrivo come estremi fissi.

## Ottimizzazione dell'ordine

`POST /api/trips/{id}/days/{dayId}/optimize` (`keepFirst`, predefinito sì; `keepLast`, predefinito no) propone
l'ordine di visita che riduce gli spostamenti con il mezzo predefinito della giornata, rispettando gli orari fissi
e gli orari di apertura (risolto con **Google OR-Tools**). Non modifica nulla: restituisce l'ordine attuale e
quello proposto con orari, minuti in movimento, ora di fine, ritardi e tappe fuori orario. Si applica con
`PUT /api/trips/{id}/days/{dayId}/order` (`stopIds`), che azzera alternative e punti di passaggio delle tratte il
cui punto di partenza è cambiato.

I tempi vengono dalla matrice di Valhalla (`/sources_to_targets`) o, con i mezzi, da una ricerca
OpenTripPlanner per coppia di tappe (fino a `Optimization:MaxTransitStops`, predefinito 8); se i servizi sono
spenti o le tappe sono troppe si usano le stime (`source: "estimate"`). Il tempo massimo di ricerca è
`Optimization:TimeLimit` (2 s). Nell'app: pulsante "Ottimizza l'ordine" nell'intestazione della giornata
(da 3 tappe, per chi può modificare).

## Collaborazione in tempo reale

Chi apre un viaggio entra nel canale SignalR `/hubs/trips` (stesso token dell'API, passato come `access_token`
nella query perché i WebSocket del browser non mandano intestazioni). Solo i partecipanti possono entrare.

- **Modifiche**: si fanno sempre con l'API REST. Dopo ogni salvataggio il server invia `TripChanged`
  (viaggio, nuova versione, autore, tipi di elementi toccati); chi ha una versione più vecchia ricarica il viaggio
  e vede l'avviso "X ha aggiornato il viaggio". Dopo una riconnessione l'app ricarica comunque.
- **Presenza**: `JoinTrip(tripId, dayId)`, `ViewDay`, `LeaveTrip`; il server invia `Presence` con chi è collegato e
  quale giornata guarda (anello giallo in testata, iniziali accanto alla giornata). La presenza è in memoria:
  con più istanze dell'API servirebbe un backplane (es. Redis).
- **Conflitti**: le modifiche a giornata, tappa, tratta e pernottamento possono indicare `baseVersion`, la versione
  che l'utente aveva davanti. Se nel frattempo un altro ha cambiato lo stesso elemento la risposta è 409 con il nome
  di chi l'ha fatto; l'app mostra i dati aggiornati e lascia il modulo aperto per salvare di nuovo.
  Modifiche a elementi diversi non sono conflitti.
- **Viaggio eliminato o accesso revocato**: `TripDeleted` / `AccessRevoked`; l'app avvisa e torna all'elenco.

Senza connessione in tempo reale l'app funziona normalmente (in testata compare "Aggiornamenti dal vivo non attivi").

## Uso offline

L'app salva sul dispositivo le risposte del server (sembast: file privato su Android, IndexedDB sul web) e,
senza rete, continua a funzionare con quelle.

- **Cosa resta consultabile**: elenco dei viaggi, viaggi aperti almeno una volta e quelli in corso o futuri
  (scaricati in anticipo dall'elenco, con l'etichetta "Disponibile offline"), luoghi e collezioni. Le tratte già
  calcolate restano visibili sulla mappa con i loro percorsi.
- **Avvio senza rete**: si entra con l'ultimo utente che ha fatto l'accesso; il token si rinnova al ritorno della rete.
- **Modifiche offline**: dettagli di una tappa (nome, durata, orario fisso, note, orari di apertura), titolo, note e
  ora di partenza della giornata, eliminazione di una tappa, spese (nuove, modificate, eliminate). Si applicano subito sul dispositivo (orari ricalcolati
  a cascata come sul server) e vanno in coda. Aggiunte, spostamenti, mezzi e ottimizzazione richiedono i servizi di
  percorso: da offline l'app lo spiega.
- **Ritorno della rete**: un controllo ogni 15 secondi (o "Riprova") ritrova il server; la coda parte nell'ordine
  con la versione che l'utente aveva davanti (`baseVersion`). Le modifiche in conflitto con quelle di un altro
  partecipante si scartano e si elencano con il motivo; il viaggio si ricarica con i dati aggiornati.
- **Uscita dall'account**: i dati sul dispositivo si cancellano (con conferma se ci sono modifiche non inviate);
  si cancellano anche se accede un altro utente o se la sessione non è più valida.
- **Mappe**: su Android, dal menu del viaggio ("Mappa offline"), si scarica la zona di tappe e alloggi dal basemap
  del server: vie dettagliate intorno a ogni luogo, il resto della zona con meno dettagli, dimensione mostrata prima
  di scaricare. Le mappe stanno in file nella cartella privata dell'app, una per viaggio, e si eliminano con il
  viaggio. Serve il basemap sul server: i tile raster di OpenStreetMap non si possono scaricare in blocco.

## Spese e documenti

Nella schermata del viaggio le sezioni **Programma**, **Spese** e **Documenti**.

- **Spese**: descrizione, categoria, importo e valuta, chi ha pagato, tra chi si divide (di base tutti), giornata e
  tappa facoltative. In una valuta diversa da quella del viaggio si indica il cambio; il server salva l'importo
  convertito al centesimo. Il riepilogo (totale, categorie, saldo di ciascuno e pagamenti che pareggiano i conti)
  si calcola sul dispositivo, quindi funziona anche offline. Chi esce dal viaggio resta nelle spese già segnate.
  Le spese create dal client hanno un id generato sul dispositivo: se la coda offline le reinvia non si duplicano.
- **Documenti**: PDF, immagini (JPG, PNG, WEBP, GIF, HEIC) e testo fino a 20 MB (`Attachments:MaxBytes`),
  collegabili a una giornata, una tappa, un pernottamento o una spesa. Il tipo si ricava dall'estensione e il nome
  del file si ripulisce. I file stanno nella cartella `Storage:RootPath` (in produzione un volume Docker), in una cartella
  per viaggio `<numero> - <nome>/` con `Receipt/` (scontrini) e `Documents/`, che segue il nome del viaggio; si
  aprono con un link firmato valido 10 minuti (`Attachments:LinkLifetime`), così il browser li apre in una nuova
  scheda senza token. Eliminando il viaggio si eliminano anche i suoi file.
- **Tricount**: chi usa Tricount (o un altro gestore di spese) può collegare il link di condivisione del tricount
  del gruppo; nella scheda Spese compare "Apri in Tricount" per tutti i partecipanti. È solo un collegamento:
  Tricount non ha un'API pubblica, quindi le spese non vengono scambiate tra le due app.
- Permessi: chi modifica aggiunge spese e documenti, chi può solo vedere li consulta e li scarica.

## Produzione

Deploy su VPS con Docker: immagini pubblicate su GitHub Container Registry dalla pipeline `images`
(test, poi `ghcr.io/denisferrero/travel-planner-api` e `-web` per amd64/arm64), dietro homelab-edge (Traefik con
HTTPS, Authelia e lldap, PostgreSQL condiviso, Watchtower, in comune con gli altri servizi del server); Caddy interno,
backup notturni, regioni di percorso. Vedi [infra/README.md](infra/README.md#produzione).

### Android

```bash
cp app/android/key.properties.example app/android/key.properties   # e la chiave .jks indicata nel file
cd app && flutter build appbundle --release --dart-define=API_BASE_URL=https://viaggi.example.com
```

Senza `key.properties` la build di rilascio è firmata con la chiave di debug (utile solo per provare). La chiave
di rilascio va conservata con cura: senza, non si possono pubblicare aggiornamenti della stessa app. Per installare
l'app sui telefoni degli amici senza Play Store basta `flutter build apk --release` (stesse opzioni).

## Test

```bash
dotnet test backend   # richiede Docker: gli integration test avviano Postgres/PostGIS con Testcontainers
cd app && flutter test
```

## Lingue

App e server parlano italiano, inglese e spagnolo: testi dell'app in `app/lib/l10n/*.arb`, messaggi del server
tradotti dai dizionari `backend/src/TravelPlanner.Api/Localization/messages.{en,es}.json` secondo `Accept-Language`.
