# Architettura

<div class="diagram" markdown tabindex="0">

```mermaid
flowchart TB
  subgraph Client["App Flutter (web e Android)"]
    ui[Schermate] --> state[Riverpod]
    state --> rest[dio: REST]
    state --> hub[SignalR]
    state --> store[(sembast: dati e coda offline)]
    state --> tiles[(mappe offline)]
  end
  rest --> api
  hub --> api
  ui -. accesso nel browser .-> authelia
  subgraph Server["API ASP.NET Core (.NET 10)"]
    api[Endpoint e TripHub] --> services[Servizi applicativi]
    services --> ef[EF Core + NetTopologySuite]
    services --> routing[Percorsi: Valhalla, OTP, stime]
    services --> solver[OR-Tools]
    services --> oidc[Client OpenID Connect]
    services --> pdf[QuestPDF]
    services --> files[Allegati su disco]
  end
  ef --> pg[(PostgreSQL + PostGIS)]
  oidc --> authelia[Authelia]
  authelia --> lldap[(lldap: utenti e gruppi)]
```

</div>

## Repository

| Cartella | Contenuto |
|---|---|
| `app/` | client Flutter: `lib/core` (API, offline, mappe, tema, lingue), `lib/features` (accesso, luoghi, viaggi, amministrazione) |
| `backend/src/TravelPlanner.Domain` | entità e regole (orari, pernottamenti, orari di apertura) |
| `backend/src/TravelPlanner.Application` | casi d'uso, validazione, ottimizzazione, permessi |
| `backend/src/TravelPlanner.Infrastructure` | database, servizi di percorso, geocodifica, meteo, cambi, Immich, archivio file |
| `backend/src/TravelPlanner.Api` | endpoint, hub SignalR, autenticazione, lingue delle risposte |
| `infra/` | compose di sviluppo e produzione, Caddy (interno), dichiarazione per homelab-edge (`infra/edge/service.toml`), script per regioni, basemap e backup |
| `docs/` | questo sito |

## Scelte principali

**Il server è la fonte di verità.** Ogni modifica passa dall'API REST, che valida i permessi, ricalcola orari e
tratte e restituisce il viaggio completo. Ogni modifica incrementa la versione del viaggio e finisce in un
registro (`/api/trips/{id}/changes?since=N`) usato sia dal tempo reale sia dall'offline.
Il viaggio completo è quello che l'app salva per l'offline; per costruirlo le tratte di tutte le giornate si leggono
da `route_cache` in blocco (`LegPlanner.PrefetchAsync`: un giro a vuoto raccoglie le chiavi, poi una query; per le
tratte con i mezzi, la cui chiave contiene l'ora di partenza, un giro in più per ogni tratta coi mezzi di fila) e
restano in memoria per la richiesta, invece di una query per tratta.

**Tempo reale.** L'hub SignalR `/hubs/trips` avvisa i partecipanti collegati (`TripChanged`), che ricaricano il
viaggio, e tiene la presenza (chi guarda quale giornata). I conflitti si riconoscono dalla versione che l'utente
aveva davanti (`baseVersion`): se nel frattempo un altro ha cambiato lo stesso elemento, la risposta è 409. Anche
una `baseVersion` più vecchia della pulizia del registro (`trips.changes_pruned_version`, vedi sotto) è un 409: le
modifiche degli altri in mezzo non si possono più controllare; lo stesso per una versione che il server non ha mai
dato (database ripristinato da una copia precedente). Tra due modifiche della stessa persona allo stesso elemento, una
senza rete e una dal web, vale l'ultima **fatta**, intera: quella della coda arrivata dopo ma più vecchia riceve 409.
Queste regole stanno in `TripMutator`, che mette in fila le modifiche al viaggio bloccandone la riga e legge il ruolo
solo quando è il proprio turno: chi è stato tolto mentre aspettava non modifica più niente. Nel registro i dati che si
modificano hanno una voce loro (`tripsettings`, `daysettings`, `journeysettings`, `journeyleg`, `stop`…); `trip`, `day`
e `journey` dicono solo che il risultato è cambiato e non contano per i conflitti.
La connessione si chiude alla scadenza dell'access token (`CloseOnAuthenticationExpiration`; l'app si ricollega con
uno rinnovato) e subito quando l'account viene bloccato o eliminato (`HubConnections`).

**Accesso.** Authelia (con utenti e gruppi in lldap) è il fornitore OpenID Connect di Travel Planner e di Immich.
L'API è un client confidenziale: flusso Authorization Code con PKCE, state e nonce in `LoginRequest`, verifica
dell'`id_token` (`OidcClient`), gruppi per accesso e ruolo. Al ritorno rimanda all'app con un codice monouso che
l'app scambia con i token dell'API: access token JWT di 15 minuti e refresh token a rotazione. Il codice è legato
all'app che ha avviato l'accesso come in PKCE (challenge all'avvio in `LoginRequest.AppChallenge`, verificatore
allo scambio). Il refresh token si rivendica con un aggiornamento condizionale (`RevokedAt` ancora vuoto): di due
rinnovi contemporanei con lo stesso token ne passa uno, l'altro riceve 409 e riprova (sul web il cookie ha già il
token nuovo); lo stesso token ripresentato oltre `AuthService.RotationGrace` (10 secondi) è un riuso e chiude la sua
sessione. Una sessione (`RefreshToken.SessionId`) nasce da un accesso e resta la stessa a ogni rotazione; quella in
background del telefono ha come `ParentSessionId` quella dell'app, si apre solo finché l'app è dentro (claim `sid`
dell'access token) e si chiude con lei. L'uscita chiude entrambe anche con un token già ruotato; gli altri dispositivi
non si toccano. Rinnovi, aperture e uscite della stessa sessione vanno in fila (`LockSessionAsync`).
Così SignalR, offline e sessione in background non dipendono da Authelia; Authelia si ripassa al più tardi ogni
30 giorni. Authelia e lldap, con Traefik davanti a tutto, il database condiviso e Watchtower, sono di homelab-edge,
in produzione e in sviluppo; Travel Planner si dichiara con `infra/edge/service.toml`. Dettagli in
[Accesso con Authelia](accesso.md) e [Produzione](produzione.md#homelab-edge).

**Permessi.** Ogni viaggio ha i suoi ruoli (`TripRole`: `Viewer` < `Editor` < `Owner`); ogni modifica passa da
`TripService.MutateAndLoadAsync` con il ruolo minimo richiesto, e chi non partecipa riceve 404 (il viaggio, per
lui, non esiste). Le operazioni aperte a tutti i partecipanti (voti, diario, proposte, foto, spunte personali)
controllano in più che la voce sia della persona. Le rotte di amministrazione (`/api/admin/...`) richiedono il
ruolo `Admin` nel token (`AuthPolicies.Admin`), ricalcolato dai gruppi a ogni accesso. Tabella completa in
[Ruoli e visibilità](ruoli.md).

**Offline.** L'app salva le risposte del server in sembast (file privato su Android, IndexedDB sul web) e,
senza rete, risponde con quelle. Le modifiche ammesse offline si applicano subito sul dispositivo (con gli stessi
calcoli degli orari) e vanno in una coda inviata al ritorno della rete, con la loro `baseVersion`. Un 502, 504 o
503 senza JSON vuol dire API ferma dietro il proxy (riavvio, aggiornamento) e vale come rete assente
(`isServerDown`); il 503 dell'API stessa (Immich, ricerca) ha un corpo JSON e resta un errore. Dalla coda si tolgono
solo i rifiuti veri (dati non validi, conflitto, elemento eliminato, permessi): con 401, 408, 429 o 5xx la modifica
resta per l'invio successivo, e così se il server non conosce la chiamata (404 con `code: unknown-route`: è più
vecchio dell'app). Una modifica che aspetta ferma solo quelle dopo dello stesso viaggio; l'invio si ripete da solo
(da 5 secondi a 5 minuti) e dalla barra della coda si può rinunciare a una voce. Il viaggio salvato resta quello del
server: la coda gli si riapplica sopra ogni volta che lo si mostra. Il rinnovo della sessione chiude l'accesso solo
con 401: viaggi e mappe si cancellano, la coda resta sul telefono, legata alla persona (`owner`) e nascosta agli
altri, e parte quando rientra. Con **Esci** si cancella anche quella, dopo un avviso.

Ogni modifica porta un identificativo (`X-Request-Key`), uguale quando si ripete dopo una risposta persa: il server lo
scrive nel registro e non la applica una seconda volta (viaggi e luoghi nuovi lo usano come identificativo). Quelle
della coda dicono anche da quanti secondi sono state fatte (`X-Edit-Age`: l'età, non l'ora, che sul telefono può essere
sbagliata) e le eliminazioni la versione che si aveva davanti (`X-Base-Version`). Gli elementi creati offline hanno
inoltre un identificativo dato dall'app: spese, voci, proposte, diario e anche i file della coda (gli scontrini: campo `attachmentId`
del caricamento, scelto quando il file entra in coda; le foto le riconosce Immich dal contenuto).

**Mappe.** Il basemap è un file PMTiles letto a pezzi con richieste HTTP Range da un lettore scritto apposta
(`lib/core/map/pmtiles.dart`); le mappe offline sono gli stessi tile salvati in un file per viaggio.

**Servizi esterni facoltativi.** Valhalla, OpenTripPlanner e Photon possono mancare o non rispondere: l'API
passa a stime dichiarate come tali e, dopo un errore, li lascia in pausa per `Routing:RetryAfter` (un minuto) e
li ricontrolla con una sonda in background (`RoutingAvailability`), mai con la richiesta di un utente; la ricerca dei luoghi ripiega su un'istanza di riserva.
Guasto è solo il servizio che non risponde: chi chiude l'app a metà non lo spegne per gli altri (`ExternalCalls`).
In una risposta i percorsi hanno al più `Routing:MaxWait` (8 secondi, più l'ultima chiamata): le tratte che mancano sono stimate e si
calcolano alla lettura dopo. I percorsi salvati in `route_cache` si richiedono quando possono essere cambiati
(`LegPlanner.IsStale`): dopo un giorno se non c'era un percorso o gli orari erano indicativi, dopo un giorno o una
settimana i mezzi pubblici (viaggio entro 14 giorni o più lontano), dopo sei mesi le strade; se il servizio non
risponde resta il percorso di prima.

**Meteo.** `WeatherService` sceglie un punto per giornata (prima tappa, partenza, altrimenti la prima tappa del
viaggio), raggruppa le giornate per zona e chiede a `IWeatherProvider` (Open-Meteo) un intervallo di date per
zona, con cache in memoria. L'app tiene la risposta nella cache offline come le altre letture. Per le tappe
all'aperto (`Stop.IsOutdoor`: la scelta sulla tappa o la categoria) calcola gli orari della giornata come per il
programma e confronta le ore della visita con la previsione oraria della zona (`StopRain`). `RainAlertWorker`
(servizio in background dell'API, spento nei test) chiama ogni 30 minuti `RainAlertService`, che scrive le
notifiche `RainExpected` e segna la giornata in `rain_alerts` (chiave giornata e data: un avviso solo, anche con
più istanze dell'API).

**Importazione dei luoghi.** `PlaceFileReader` legge GeoJSON e CSV di Google Takeout, KML/KMZ e GPX (XML senza
DTD, al massimo 10 MB e 2000 luoghi) direttamente dallo stream del file caricato, senza copiarlo in memoria;
`PlaceImportService` cerca con Photon i nomi senza coordinate (al massimo 50
per file) e segna i doppioni. L'anteprima (`POST /api/places/import/preview`) non salva nulla e il server non tiene
stato: l'app rimanda i luoghi scelti a `POST /api/places/import`.

**Luoghi condivisi.** `POST /api/places/resolve-link` riceve il testo condiviso da un'altra app. `SharedLinkParser` legge i
link di Google Maps, OpenStreetMap, Apple Maps e `geo:` senza aprirli; il centro della mappa (`@lat,lon`) non è il
luogo e serve solo a orientare la ricerca. Solo i link brevi di Google Maps si aprono (`ShortLinkResolver`): al massimo
5 reindirizzamenti, ognuno ricontrollato (HTTPS e soli host di Google, così un link non può far chiamare al server la
rete interna), senza cookie né lettura della pagina. I link non finiscono nei log. Limite per utente come la ricerca.

**Carte d'imbarco.** Il `.pkpass` si legge nell'app (`boarding_pass.dart`), anche sul web, e non arriva al server se non lo
si aggiunge ai documenti. Le etichette dei campi cambiano da compagnia a compagnia e non si interpretano: valgono i dati
strutturati di Apple (`semantics`), poi il codice a barre IATA (BCBP: dà il giorno dell'anno senza l'anno, si prende quello
più vicino al viaggio), poi `relevantDate`. Posizione e fuso degli aeroporti stanno in `assets/airports.json`, generato da
`app/tool/airports.py` con i dati di [OurAirports](https://ourairports.com/data/) (pubblico dominio).

**Condivisione da Android.** `IncomingActivity`, senza Flutter, copia subito il contenuto in `cache/incoming` e apre
`MainActivity`: aprire questa dentro l'app che condivide ne creerebbe una seconda copia, con due archivi offline sullo
stesso file. Il contenuto passa in memoria e non in un Intent, che un'altra app potrebbe scrivere. `IncomingController`
lo prende solo dopo l'accesso; a uscita, cambio di persona e cambio di server si cancella.

**Cambi.** `ExchangeRateService` risponde a `GET /api/exchange-rates?from=&to=&date=` con il cambio dai file XML
ufficiali della BCE (`IEcbRatesSource`): scarica il file più piccolo che contiene la data (ultimo giorno, ultimi 90
giorni o storico completo, di cui tiene solo la settimana intorno alla data), salva i giorni mancanti nella tabella
`exchange_rates` (unità per 1 euro) e incrocia le due valute passando dall'euro, con 10 cifre significative (1 IDR
= 0,000058399446 EUR: con un numero fisso di decimali l'errore arriverebbe all'1%). La spesa salva il cambio con 12
decimali (`numeric(20,12)`). Lo stesso file non si richiede prima
di 3 ore (10 minuti dopo un errore); un errore o una valuta non pubblicata danno `available: false`, mai un errore.
L'app salva l'ultimo cambio per coppia di valute per usarlo offline.

**Foto.** `PhotoService` usa `IPhotoLibrary` (Immich con la chiave API di un utente di servizio): l'album del
viaggio nasce al primo caricamento (`trips.photo_album_id`) ed è condiviso con gli account Immich dei partecipanti
(e solo con loro: `ShareAlbumAsync` toglie chi non partecipa più, all'apertura delle foto e a ogni allineamento).
L'elenco attribuisce giornata e tappa da ora locale e posizione dello scatto; miniature e originali passano
dall'API con link firmati a scadenza arrotondata, così le immagini restano in cache; il link comprende chi l'ha
ricevuto e a ogni apertura si ricontrolla che partecipi ancora al viaggio con l'account attivo, come per i link di
documenti ed esportazioni. Una foto identica già caricata in un altro viaggio è una sola in Immich: tiene descrizione
e tag di dove è arrivata prima. Al caricamento
`IMediaMetadataReader` (MetadataExtractor) legge data e GPS dal file, l'API sceglie giornata e tappa (anche dagli
orari della visita, per le foto senza GPS) e manda a Immich il file XMP di `PhotoMetadata` (descrizione, tag
gerarchici, id nello spazio dei nomi `urn:travel-planner:photo:1`); la riga di `trip_photos` ricorda chi l'ha
caricata, giornata, tappa e i metadati già applicati (`applied_description`, `applied_tags`). `PUT
/api/trips/{id}/photo-grouping` cambia `trips.photos_by_person` (divisione della galleria per persona).

**Cartelle dei viaggi.** `trips.number` (sequenza `trip_numbers`) dà il nome `<numero> - <nome>` alla cartella
degli allegati e all'album (`TripFolders`). `TripMutator`, dopo ogni modifica di viaggio, giornate, tappe, allegati,
spese o partecipanti, mette il viaggio in `TripFolderQueue`; `TripFolderWorker` (servizio in background, spento nei test) lo
passa a `TripFolderService`, che sposta i file (prima il file, poi la chiave nel database solo se non è cambiata:
si può ripetere) e chiama `PhotoService.SyncAsync`. Questo rinomina l'album (`trips.photo_album_name` è l'ultimo
nome applicato) e, confrontando con lo stato reale di Immich, aggiorna o rimette descrizione, tag e posizione
ricavata, al più una modifica per foto a giro: Immich 3.4 perde i metadati se due letture della stessa foto si
sovrappongono. `trip_photos.written_at` è l'ultima modifica fatta in Immich (caricamento compreso): per
`Photos:SettleTime` (3 minuti) la foto non si tocca e la rinomina dell'album aspetta. Se il giro ha cambiato
qualcosa o ha saltato foto ancora in elaborazione, il viaggio torna in coda quando Immich dovrebbe aver finito (al
più 5 volte di fila); in ogni caso tutti i viaggi si ricontrollano all'avvio e ogni 30 minuti.

**Divisione delle spese.** `Expense.SplitMode` (`Equal`, `Shares`, `Amounts`) e `SplitWeights`, quote o importi
nello stesso ordine di `SplitBetween`; il server controlla che gli importi facciano il totale. I saldi si calcolano
nell'app (`BudgetSummary.splitWeighted`) ripartendo l'importo nella valuta del viaggio in proporzione ai pesi: parti
arrotondate per difetto e centesimi avanzati a chi ha il resto più grande, a parità in ordine di id. Il prodotto
centesimi × pesi si fa con `BigInt` nell'app e `Int128` sul server (`Balances`): con importi in VND o IDR supera
2^53, oltre cui nel browser gli interi perdono cifre, e anche i 64 bit. La valuta del viaggio si cambia solo finché
non ci sono spese né budget (`PUT /api/trips/{id}` risponde 400 sul campo `currency`): non si riconverte nulla.

**Budget previsto.** `Trip.Budget` (`TripBudget`: `Total`, `PerPerson`, `Categories`), colonna `jsonb`, null se non
c'è; si imposta con `PUT /api/trips/{id}/budget` (corpo vuoto = togliere) ed entra nel registro come entità
`budget`, che non genera notifiche di programma. Il confronto con lo speso si calcola nell'app (`BudgetPlan`). Il
server, salvando una spesa, confronta lo speso prima e dopo con il budget del gruppo (`TripBudget.GroupTotal`) e
notifica tutti solo quando si passa una soglia (`BudgetAlmostReached` dal 90%, `BudgetExceeded` oltre il 100%);
`trips.budget_alert` ricorda l'ultima annunciata (`BudgetAlerts`), così correggere una spesa non ripete l'avviso.

**Liste.** `ChecklistItem` (`Kind` `Todo` o `Packing`) con `SortOrder` per lista; una voce del gruppo tiene chi
l'ha fatta (`DoneByUserId`, `DoneAt`), una per ognuno l'elenco di chi l'ha spuntata (`CheckedBy`, `uuid[]`). Le
spunte hanno un percorso a parte (`PUT`/`DELETE /api/trips/{id}/checklist/{item}/done/{user}`) che vale solo per
sé: lo può usare anche chi è in sola lettura, per le voci per ognuno e per quelle di cui si occupa; il resto
richiede il ruolo di modifica. Le modifiche entrano nel registro come entità `checklist`, che non genera
notifiche di programma: si notifica solo l'incarico.

**Liste modello.** `ChecklistTemplate` (tabella `checklist_templates`) è personale: nome unico per persona e voci in
`jsonb` (lista, testo, note, per ognuno, `DueDaysBefore`), con `GET`/`POST`/`PUT`/`DELETE
/api/checklist-templates`. Il server non applica i modelli: l'app calcola le voci che mancano e le manda con
`POST /api/trips/{id}/checklist/batch`, ognuna con il suo id, tutte o nessuna. Il server salta quelle con un id già
presente (invio ripetuto dalla coda offline) o con lo stesso testo nella stessa lista; così l'aggiunta passa dalla
coda offline come le altre modifiche delle liste e un modello cancellato nel frattempo non la blocca.

**Proposte.** `Proposal` (domanda, giornata e ultimo giorno per votare facoltativi, voto singolo o multiplo) con
le sue `ProposalOption` (testo, oppure un luogo con coordinate, indirizzo e categoria copiati, e una nota); i voti
sono l'elenco di chi ha scelto l'opzione (`Votes`, `uuid[]`). Le rotte stanno sotto `/api/trips/{id}/proposals`:
creazione con le opzioni, modifica (con `baseVersion`) ed eliminazione, opzioni (`/options`), voti di sé
(`PUT /{proposal}/votes/{user}`, sostituiscono i precedenti), chiusura e riapertura (`PUT`/`DELETE /{proposal}/close`)
e trasformazione della scelta in tappa (`POST /{proposal}/stop`, che usa lo stesso codice dell'aggiunta di una
tappa). Proposte, opzioni e voti sono aperti anche a chi è in sola lettura; gestire la proposta spetta a chi l'ha
creata o a chi modifica il viaggio, la tappa solo a chi modifica. Le modifiche entrano nel registro come entità
`proposal`, che non genera notifiche di programma: si notificano solo `ProposalAdded` e `ProposalClosed` (con
l'opzione scelta in `Detail`). La scadenza non chiude nulla: l'app la segnala soltanto. La copia del viaggio non le
porta con sé.

**Rimborsi.** Un rimborso è una spesa di categoria `Settlement` pagata da chi restituisce e divisa solo con chi
riceve: così passa per la stessa API, la coda offline e il registro modifiche delle spese. I saldi la contano, il
totale speso e le categorie no.

**Promemoria dei conti.** I saldi li calcola l'app (`BudgetSummary`, anche offline); per i promemoria il server
rifà lo stesso calcolo al centesimo in `Balances` (parti con i centesimi avanzati per resto e id, pesi letti come
double come li legge l'app dal JSON, rimborsi suggeriti con chi deve di più che paga chi deve ricevere di più, a
parità in ordine di id); gli stessi casi di prova sono nei test delle due parti. `DebtReminderWorker` (spento nei
test) chiama ogni 30 minuti `DebtReminderService`: per i viaggi finiti nel loro fuso, tra le 10 e le 20, scrive una
notifica `DebtReminder` (importo = saldo con il segno, conteggio = rimborsi, oggetto = l'altra persona se è una sola)
ai partecipanti con rimborsi da fare o da ricevere verso altri partecipanti attuali (`Balances.BetweenMembers`, come
`BudgetSummary.remindable`: i rimborsi con chi è uscito restano nei conti e si possono segnare, perché un rimborso
ammette chi compare nelle spese del viaggio, ma senza promemoria) e `trip_members.debt_reminder_days` > 0 (3, 7 o 14, predefinito
7), se dall'ultimo (`debt_reminder_sent_at`) sono passati abbastanza giorni. La scelta arriva con il viaggio
(`TripDto.DebtReminderDays`, solo quella di chi lo legge) e si cambia con `PUT /api/trips/{id}/debt-reminders`, senza
versione nuova né avvisi al gruppo.

**Notifiche.** Le scrive `TripMutator` nella stessa transazione della modifica: i servizi chiedono quelle mirate
(`TripMutation.Notify`: partecipanti, spese, documenti), le modifiche al programma diventano una notifica per
autore che si aggiorna finché non è letta. Dopo il salvataggio l'hub avvisa le connessioni dell'utente
(`NotificationsChanged`, gruppo `user:{id}`); l'app controlla comunque le non lette ogni minuto.

**Notifiche push.** Dopo il salvataggio di una notifica `SignalRTripNotifier` mette gli utenti in `PushQueue`;
`PushWorker` (servizio in background dell'API) chiama `PushService.SendPendingAsync`, che manda ai dispositivi
dell'utente (`push_targets`: tipo, indirizzo, chiavi, lingua) le notifiche non lette dell'ultima ora non ancora
mandate in quella versione (`notifications.pushed_at` = `created_at` dell'ultima mandata: una notifica aggregata
del programma riparte quando cresce). Il testo lo scrive `PushTexts` nella lingua del dispositivo, come
`notificationText` dell'app; `PushTransport` lo cifra: AES-256-GCM con la chiave del telefono dentro un messaggio di
soli dati di FCM (API HTTP v1, token OAuth da un JWT firmato con la chiave dell'account di servizio), o Web Push
(RFC 8291 `aes128gcm`, VAPID ES256 con una chiave P-256 ricavata dal pepe). Un indirizzo che il servizio dà per
inesistente (404/410) si toglie. Un errore temporaneo (servizio che non risponde, 5xx) fa riprovare dopo 1, 5 e 15
minuti (`PushService.RetryDelays`, `notifications.push_attempts` e `push_retry_at`), poi si rinuncia (resta
nell'elenco dell'app); i tentativi valgono per la versione in `push_attempt_at` e ripartono se la notifica cresce.
`notifications.pushed_to` tiene i dispositivi che l'hanno già ricevuta, così un nuovo tentativo non la manda due volte.
Ogni minuto il worker ripassa gli utenti con notifiche in sospeso o da riprovare e toglie i
dispositivi fermi da più di `Auth:ReauthenticateAfter` e quelli degli account bloccati o eliminati. Le registrazioni
sono per dispositivo, non per sessione: i refresh token ruotano, l'indirizzo no. `POST /api/push/remove` funziona
senza sessione con la chiave del dispositivo come prova, così uscendo dall'account lo si toglie anche a sessione
già chiusa. Nell'app `PushNotificationsController` registra il dispositivo a ogni avvio e quando cambia la lingua
(`PushDevice`: `AndroidPushDevice` con firebase_messaging, `WebPushDevice` con il service worker `push-sw.js`).

**Notifiche sul telefono.** I promemoria delle tappe sono locali (`flutter_local_notifications`) e solo su
Android. `DeviceNotificationsController` li riprogramma mentre l'app è viva; con l'app chiusa un lavoro periodico
di WorkManager (`backgroundCheckDispatcher`, 15 minuti) fa lo stesso in un altro isolate, e aggiorna il widget.
App, lavoro periodico e ricezione delle notifiche push con l'app chiusa si parlano con un file JSON nella
cartella dell'app (`device_notifications.json`, scritto per rinomina): scelte, lingua, id delle notifiche del
gruppo mostrate (tolte quando si apre l'app) e promemoria programmati, e `aliveAt`, il segno di vita che l'app
scrive ogni minuto: se è più recente di 3 minuti il lavoro in background non fa nulla. L'id Android di una
notifica del gruppo deriva dal suo id, così una notifica aggregata del programma sostituisce la precedente; gruppo
`trip:{id}` con una notifica riassuntiva. Il lavoro in background non usa la sessione dell'app: con la rotazione
dei refresh token due isolate che rinnovano lo stesso token farebbero scattare il riuso e chiudere la
sessione. Per questo `POST /api/auth/background` emette una sessione a parte, dipendente da quella dell'app, salvata con
`flutter_secure_storage`, che eredita il limite dell'ultimo accesso con Authelia (`Auth:ReauthenticateAfter`): oltre,
l'endpoint e il rinnovo rispondono 401 come per la sessione dell'app.
I promemoria (`computeReminders`) si calcolano dai viaggi in corso o in arrivo: inizio giornata − anticipo e,
per le tappe a orario fisso, arrivo − tratta − anticipo, nel fuso della giornata (`timeZone` della giornata, quello
del viaggio se manca); 7 giorni, al massimo 60, allarmi esatti se concessi (`SCHEDULE_EXACT_ALARM`), altrimenti
inesatti. Gli orari si costruiscono come data e ora locali (`clockTime`), mai sommando minuti alla mezzanotte, e i
giorni si contano sulle date (`daysBetween`, `addDays` in `core/dates.dart`), mai con `difference().inDays` o
`Duration(days: n)`: tra due mezzanotti passano 23 ore a fine marzo e 25 a fine ottobre.

**Spostamenti.** Uno spostamento (`Journey`) ha tratte (`JourneyLeg`) con biglietto, libere o soste; i biglietti
hanno orari locali e il fuso si ricava dalla posizione con GeoTimeZone (dati inclusi nella libreria, niente servizi
esterni). `JourneySchedule` calcola gli orari su un grafo: ogni tratta segue la tratta precedente di ciascuno dei
suoi passeggeri (`PassengerIds`, vuoto = tutti), così le tratte comuni dopo quelle personali sono il ritrovo. Àncore
sono i biglietti (ritardo compreso) e le partenze fisse; prima si calcola all'indietro (durate con `arriveBy` di
OpenTripPlanner), dopo in avanti, con anticipi, uscite e coincidenze da `Trip.JourneyDefaults` o dalla tratta. Le
durate delle tratte libere vengono da `LegPlanner.PlanJourneyLegAsync` (stessa cache dei percorsi). La giornata
(`TripDtoBuilder.AssembleAsync`) è fatta di tratti separati dagli spostamenti (`DayJourneyDto`, posizione scelta in
`Journey.Placement` come "dopo la tappa X"): le tappe prima finiscono all'origine (avviso se oltre l'ora in cui
uscire), quelle dopo partono dalla destinazione, nel suo fuso (`StopDto.TimeZone`). Uno spostamento senza biglietti
si calcola dentro la sua giornata, partendo quando finiscono le tappe prima. La Casa di un partecipante (solo finché partecipa)
(`User.Home`) entra nei calcoli ma esce dalle risposte senza posizione, indirizzo né linea. Ogni modifica confronta
le giornate calcolate prima e dopo e registra quelle cambiate. Un biglietto senza orari (`NeedsTimes`, es. il ritorno
di `POST .../journeys/{id}/reverse` senza orari, che si possono dare solo se c'è un biglietto) entra nel calcolo come tratta di durata stimata dalla distanza. Le soste di
ritorno rimandano a quella dell'andata con `PairedLegId` (azzerato se l'andata sparisce, rimappato nella copia).
`PUT .../legs/{id}/delay` ricalcola e, dopo `RecordChangesAsync`, scrive per chi fa la tratta una notifica
`JourneyDelayed` (minuti nell'importo, ora d'arrivo nel dettaglio, destinazione in `Notification.Place`) con
`Replace` (aggiorna quella non letta) e `QuietPlan` (niente `TripChanged`). `Expense.JourneyLegId` collega una spesa
alla tratta (`SetNull` alla sua eliminazione). I passi fatti in Oggi sono la tabella `journey_leg_progress`
(tratta, utente, ora; caricata sempre con la tratta, `DoneBy` nella risposta; `PUT .../legs/{id}/progress` con ruolo
Viewer, solo per i propri passi, senza `TripChanged`). I paesi
del viaggio (`TripDto.Countries`) vengono dal fuso dei luoghi con `ZoneCountries`, generato da `zone.tab` con
`app/tool/countries.py` (che scrive anche i nomi dei paesi per l'app, da CLDR). I documenti per viaggiare sono
la tabella `travel_documents` (tipo, paese, scadenza), solo in `/api/me`; gli avvisi li calcola l'app. Entrambe se ne
vanno con l'account eliminato.

**Fuso della giornata.** Gli orari del programma sono quelli del luogo in cui si è. Ogni giornata ha quindi il suo
fuso (`timeZone` nella risposta, `DayZones.For`): quello della partenza della giornata (pernottamento o arrivo di uno
spostamento), altrimenti della prima tappa, altrimenti il fuso del viaggio. Lo usano il calendario .ics e il GPX
(orari in UTC), la ricerca dei mezzi pubblici, la previsione oraria della pioggia e, nell'app, la scheda Oggi, il
widget e i promemoria. Anche la giornata di oggi (`todayOf`) si sceglie così: ognuna va da mezzanotte a mezzanotte
nel suo fuso, e nel vuoto che resta volando verso ovest vale ancora quella cominciata. Il fuso del viaggio conta solo
per le giornate senza luoghi.

**Esportazione.** PDF (QuestPDF, licenza Community, con il font Overpass incluso nell'assembly), calendario
iCalendar e GPX si generano sul server dal viaggio già calcolato. L'app chiede un link firmato
(`POST /api/trips/{id}/export/{ics|gpx|pdf}/link`), valido pochi minuti e legato a formato e lingua, e lo apre nel
browser o nell'app di sistema.

**Cosa c'è qui vicino.** `GET /api/geocoding/nearby` (posizione, categoria, raggio di 800 m fino a 3 km, data e
minuto di arrivo) chiede a `INearbyPlacesSource` i luoghi della categoria: Photon con il filtro sui tag
OpenStreetMap e, se configurata (`Nearby:OverpassUrl`), Overpass. `NearbyService` unisce i risultati, calcola
distanza, minuti a piedi stimati e apertura all'ora di arrivo dagli orari OpenStreetMap, con cache per zona di
15 minuti. La posizione del telefono la legge l'app (`geolocator`) una volta, quando la si sceglie.

**Calendario in abbonamento.** `CalendarFeedService` genera con `IcsWriter` un calendario con tutti i viaggi della
persona, su `GET`/`HEAD /api/calendar/{userId}/{chiave}.ics` (senza accesso). La chiave è una firma di id e
versione del link: `POST`/`DELETE /api/me/calendar` aumentano la versione, così il link precedente smette subito di
valere, senza segreti nel database. Il link non vale per gli account bloccati o eliminati e quando l'ultimo
accesso con Authelia è più vecchio di `Auth:CalendarFeedMaxIdle` (90 giorni). Risponde con `ETag` (304 se nulla è
cambiato) e `REFRESH-INTERVAL` di un'ora.

**Cronologia e recupero.** `GET /api/trips/{id}/history` rilegge il registro dalla versione più recente (50 voci per
pagina, `before` per quella dopo) e dà una voce per modifica: chi, quando, tipo e nome **attuale** dell'elemento, letto
al momento. Il registro resta senza contenuti: per distinguere aggiunte e spostamenti ha operazioni (`create`, `restore`)
e voci (`stopmove`, `dayorder`, `dayswap`...) in più, che non contano per i conflitti. Voti, spunte e diario non si
mostrano. Eliminando una tappa, la copia va in `deleted_stops` nella stessa transazione; `GET .../deleted-stops` le
elenca e `POST .../stops/{stopId}/restore` (con `dayId` se la giornata non c'è più) rimette la tappa con lo stesso
identificativo e ricollega solo ciò che esiste ancora e non è stato collegato ad altro. Chi esce dal viaggio o elimina
l'account perde i propri voti anche nelle copie.

**Stato del sistema.** `SystemStatusService` (`GET /api/admin/status`, solo amministratori) controlla in
parallelo, ognuno con un tempo massimo, database e migrazioni, disco, ultimi backup (`last-backup.json` degli
allegati, del database e dell'accesso di homelab-edge, `last-check.json` per l'integrità del database),
Authelia, lldap, i servizi esterni e i lavori periodici registrati da `BackgroundJobMonitor` (in memoria); il
risultato si riusa per 30 secondi. Gli indirizzi mostrati non contengono mai credenziali.

**Dati che si cancellano da soli.** `DataRetentionWorker` (spento nei test) chiama ogni giorno
`DataRetentionService`, che cancella quello che altrimenti crescerebbe senza limite:

| Tabella | Cosa si cancella | Perché quel limite |
|---|---|---|
| `refresh_tokens` | scaduti da più di 30 giorni | un token scaduto non dà più accesso; fino ad allora il riuso di uno già ruotato chiude tutte le sessioni |
| `notifications` | più vecchie di 90 giorni | come l'elenco dell'app, anche per chi non lo apre |
| `rain_alerts` | giornate passate da più di 30 giorni | servono solo a non ripetere l'avviso della stessa giornata |
| `trip_changes` | più vecchie di un anno; prima `trips.changes_pruned_version` segna l'ultima versione cancellata | il controllo dei conflitti (`baseVersion`) le legge anche per le modifiche offline inviate giorni dopo; una modifica su una versione già ripulita vale come conflitto |
| `deleted_stops` | tappe eliminate da più di 30 giorni | il tempo per recuperarle; scaduto, il recupero è rifiutato anche prima della pulizia |
| `route_cache` | percorsi non letti da un anno (`used_at`, aggiornato al più una volta al giorno) | tappe spostate e viaggi mai riaperti; riaprendo un viaggio così le tratte si ricalcolano, quelle con i mezzi su orari indicativi se il feed non copre più la data |

Restano invece i cambi della BCE (servono per le spese scritte in ritardo) e tutti i dati dei viaggi.

**Esportare i dati ed eliminare l'account.** `AccountExportService` scrive l'archivio ZIP mentre si scarica (niente
file temporanei) da un link firmato valido 30 minuti (`POST /api/me/export/link`): JSON leggibili e i file
caricati dalla persona nelle cartelle del viaggio; le foto no (restano negli album di Immich).
`AccountDeletionService` (`GET /api/me/deletion` per l'anteprima, `POST /api/me/delete`, e le stesse rotte sotto
`/api/admin/users/{id}`) elimina i viaggi in cui la persona è sola, passa a un altro partecipante quelli di cui è
unica proprietaria, rende anonima la riga dell'utente (`deleted_at`) per le spese condivise e revoca sessioni,
sessioni in background, dispositivi delle notifiche push e link del calendario; `RevokedUsers` rifiuta subito anche gli access token ancora validi.

**Zone coperte.** Le regioni di `infra/regions` indicate in `REGIONS` sono lette dall'API (montate in `/regions`)
e pubblicate in `GET /api/regions`; l'app confronta tappe e alloggi con i loro riquadri, anche offline.

**Lingue.** I testi dell'app sono in file ARB (italiano come modello). I messaggi del server sono scritti in
italiano e tradotti al confine HTTP secondo `Accept-Language`. Vedi [Lingue](lingue.md).

## Modello dei dati

| Entità | Contenuto |
|---|---|
| `User`, `LoginRequest`, `RefreshToken` | account (legati all'utente di Authelia), accessi OpenID Connect in corso, sessioni a rotazione |
| `Place`, `Collection`, `Tag` | luoghi personali (`geography` PostGIS), collezioni e tag |
| `Trip`, `TripMember` | viaggio, partecipanti con ruolo |
| `TripDay`, `Stop` | giornate e tappe (copia di nome e coordinate del luogo); la tappa porta anche la tratta per arrivarci: mezzo, alternativa scelta, punti di passaggio |
| `Lodging` | pernottamenti, da cui partenza e arrivo consigliati delle giornate |
| `Expense`, `Attachment` | spese con divisione tra partecipanti, documenti |
| `ChecklistItem` | voci delle liste da fare e bagagli, con incarico, scadenza e spunte |
| `ChecklistTemplate` | liste modello personali, con le voci in `jsonb` e la scadenza in giorni prima della partenza |
| `Proposal`, `ProposalOption` | proposte da votare, opzioni (testo o luogo) con chi le ha votate, opzione scelta e tappa nata dalla scelta |
| `TripChange` | registro delle modifiche: che cosa, versione, autore, quando è stata fatta e identificativo della richiesta; mai il contenuto |
| `DeletedStop` | copia in `jsonb` di una tappa eliminata, con voti e identificativi degli elementi collegati, per recuperarla |
| `RouteCacheEntry` | percorsi già calcolati |
