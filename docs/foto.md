# Foto con Immich

Le foto dei viaggi stanno in [Immich](https://immich.app), un'alternativa self-hosted a Google Foto con app per
Android e iOS. Travel Planner non conserva le foto: per ogni viaggio crea un album in Immich e lo condivide
con i partecipanti; nell'app le foto dell'album si vedono ordinate per giornata e tappa.

Le foto sono facoltative: finché non si configurano, la scheda **Foto** non compare.

## Come funziona

- Al primo caricamento l'API crea l'album del viaggio con un **utente di servizio** di Immich e lo condivide,
  con permesso di modifica, con gli utenti Immich che hanno **la stessa email** dei partecipanti. Chi viene
  aggiunto al viaggio dopo riceve l'album entro pochi minuti; a chi esce dal viaggio, viene tolto o elimina
  l'account la condivisione si toglie allo stesso modo (le foto che ha caricato restano nell'album).
- Dall'app si caricano foto (fino a 25 MB l'una, `Photos:MaxBytes`) e video (fino a 300 MB, circa due minuti in
  Full HD, `PHOTOS_MAX_VIDEO_MB`). Su Android l'app copia il file scelto nella sua cache e lo invia leggendolo da
  lì, senza tenerlo in memoria; senza rete la copia passa nella coda. Il selettore di foto di Android non dice il
  nome del file (solo un numero, per riservatezza): l'app gli dà un nome come quelli della fotocamera, dalla data
  dello scatto (`VID_20270305_111500.mp4`, `IMG_...jpg`). Mentre arriva il file sta su disco nel volume
  `uploads` dell'API (`ASPNETCORE_TEMP`), non in memoria, e da lì va a Immich: ogni chiamata a Immich ha
  `Photos:Timeout` (30 secondi), un caricamento in più il tempo del file a 1 MB/s (5 minuti per 300 MB), così
  funziona anche con Immich su un altro computer della rete di casa. Chi usa l'app Immich può anche aggiungere le foto
  direttamente all'album condiviso (anche i video più lunghi): compaiono comunque in Travel Planner.
- Giornata e tappa si ricavano da data, ora e posizione dello scatto, che Immich legge dai metadati: una foto va
  sulla tappa più vicina della giornata se è entro 300 m, altrimenti resta nella giornata. Le foto con la
  posizione si vedono anche sulla mappa.
- Senza rete (o con Immich che non risponde) le foto scelte nell'app restano in coda sul telefono, nella cartella
  privata dell'app, e partono al ritorno della rete.
- Le miniature passano dall'API con link firmati: chi non partecipa al viaggio non le vede, e Immich non deve
  essere raggiungibile da internet. Ogni link è personale e vale qualche ora (così le immagini restano in cache), ma
  chi viene tolto dal viaggio o bloccato smette di aprirle entro un minuto (serve solo per aprire l'album nel browser o nell'app Immich).
- Partecipanti senza account Immich vedono comunque le foto nell'app di Travel Planner.
- La galleria si divide **per giornata** o **per persona** (chi ha caricato la foto): è un'impostazione del
  viaggio, uguale per tutti, che cambia solo chi può modificare il viaggio.
- Chi elimina il proprio account sceglie se le foto caricate nei viaggi condivisi restano nell'album (senza il tag
  `Caricato da/<nome>`) o vanno nel cestino di Immich; le foto dei viaggi in cui era da solo si eliminano con il
  viaggio. L'archivio di **Esporta i miei dati** non contiene le foto: restano nell'album, da cui si scaricano.

## Album, cartelle e metadati

**Nome dell'album.** L'album si chiama `<numero> - <nome del viaggio>`, per esempio `12 - Roma in primavera`. Il
numero è quello progressivo del viaggio: lo assegna il database alla creazione, non si riusa e non cambia mai. È corto, si legge bene in un elenco di cartelle e
tiene distinti due viaggi con lo stesso nome; l'id interno del viaggio (un UUID di 36 caratteri) sarebbe stato
altrettanto stabile ma illeggibile. Lo stesso nome ha la cartella dei documenti del viaggio sul server (vedi
[Backup](backup.md)). Quando il viaggio cambia nome l'album si rinomina da solo.

Nel nome restano solo caratteri sicuri per i nomi dei file su Windows, Linux e macOS: `< > : " / \ | ? *` diventano
spazi, l'apostrofo diritto diventa quello tipografico (`d’inverno`: il modello di archiviazione di Immich
scriverebbe `d&#x27;inverno`), `&` diventa `+` e `=` diventa `-`; il nome del viaggio si accorcia a 60 caratteri.

**Metadati di ogni foto caricata dall'app.** Insieme alla foto Travel Planner manda a Immich un file **XMP**
(sidecar) con:

- titolo (la tappa, o il viaggio) e descrizione: `Roma in primavera · 10 aprile 2027 · Colosseo`;
- tag gerarchici `Travel Planner/<numero> - <viaggio>/<data>/<tappa>` (senza la tappa se la foto non ne ha una,
  senza la data se è fuori dalle date del viaggio) e `Caricato da/<nome>`; i testi sono nella lingua di chi ha
  creato il viaggio (`Uploaded by`, `Subido por`);
- nello spazio dei nomi `urn:travel-planner:photo:1` gli id di viaggio, giornata, tappa e di chi l'ha caricata,
  il numero del viaggio e se la posizione è ricavata.

Data e ora dello scatto e posizione GPS della foto non si toccano mai. Solo una foto **senza GPS** scattata durante
la visita a una tappa (dall'arrivo meno 15 minuti alla partenza più 15) riceve nel file XMP la posizione della
tappa, con l'ora dello scatto nel fuso del luogo (senza, Immich la sposterebbe di un'ora); la descrizione lo dice
(*Posizione della tappa: la foto non aveva il GPS*) e l'app mostra "posizione della tappa". Il voto (stelle) non
c'è: Travel Planner non dà voti alle foto.

**Quando cambiano i nomi.** Se cambiano il nome del viaggio, di una tappa o la giornata di una foto, descrizione e
tag si aggiornano entro qualche minuto (un servizio in background dell'API, che ricontrolla anche tutti i viaggi
ogni 30 minuti). Una descrizione scritta a mano in Immich resta finché non cambia quella di Travel Planner.

!!! warning "Una modifica per foto alla volta"
    Immich 3.4 riscrive il file XMP e rilegge i metadati a ogni modifica di descrizione o tag (anche eliminando un
    tag) e, con il modello di archiviazione, sposta il file. Due di queste letture insieme sulla stessa foto possono
    perdere descrizione, tag, data e posizione (verificato con Immich di sviluppo). Per questo Travel Planner, a ogni
    giro, fa al più una modifica per foto: prima i tag che mancano, poi quelli da togliere, poi la descrizione. Dopo
    un caricamento o una modifica lascia la foto a Immich per 3 minuti (`Photos:SettleTime`) e solo dopo ricontrolla:
    una foto appena caricata, mentre Immich legge ancora il file XMP, sembra senza descrizione e tag, e rimetterli
    subito farebbe proprio due letture insieme. Anche la rinomina dell'album aspetta che nessuna foto del viaggio sia
    in elaborazione. Ogni giro confronta con quello che c'è davvero in Immich e rimette descrizione, tag e posizione
    ricavata se sono spariti. Dopo una rinomina, quindi, per qualche minuto alcune foto hanno ancora la descrizione
    di prima.

**Foto aggiunte dall'app Immich.** Restano di chi le ha aggiunte: Travel Planner non le modifica (l'utente di
servizio non può), quindi non hanno descrizione né tag; nella divisione per persona compaiono sotto il loro
proprietario.

**Limiti di Immich.** I tag e la descrizione si vedono aprendo la foto, anche nell'album condiviso; la pagina
*Tag* e la ricerca per descrizione di Immich mostrano invece solo le foto **proprie**, quindi funzionano per
l'utente di servizio (che possiede le foto caricate dall'app), non per i partecipanti. Per questo la divisione per
persona sta nell'app di Travel Planner, mentre in Immich c'è solo il tag `Caricato da/<nome>`. Dopo uno spostamento
Immich lascia nella libreria la cartella vecchia vuota.

!!! note "Posizione delle foto caricate da Android"
    Android toglie la posizione GPS dalle foto lette da un'app che non ha il permesso *ACCESS_MEDIA_LOCATION*.
    La prima volta che si aggiungono foto l'app lo chiede (Android lo presenta come accesso a foto e video): con
    il permesso legge il file originale (`MediaStore.setRequireOriginal`) e la foto finisce sulla tappa; negato
    il permesso, la foto si carica comunque ma resta nella giornata. Le foto salvate dal backup dell'app Immich
    e aggiunte all'album mantengono sempre la posizione.

## Installazione

1. Installare Immich seguendo la [guida ufficiale](https://immich.app/docs/install/docker-compose), sullo stesso
   server o su un altro. Conviene un suo dominio, per esempio `foto.example.com`, se si vuole usare l'app Immich
   fuori casa.
2. In Immich creare l'utente di servizio (per esempio `viaggi@example.com`) e, accedendo come lui, una **chiave
   API** in *Impostazioni account → Chiavi API* con tutti i permessi (album, foto, tag, utenti). L'utente di
   servizio **non** deve essere amministratore di Immich: non serve per nulla di quello che fa Travel Planner.
3. Attivare l'accesso con Authelia (sezione seguente): ogni partecipante entra in Immich con lo stesso account di
   Travel Planner e il suo utente Immich nasce al primo accesso, con la stessa email. In alternativa si creano a
   mano in Immich gli account, con la stessa email usata in Travel Planner.
4. In `.env.production`:

    ```bash
    PHOTOS_ENABLED=true
    PHOTOS_URL=http://immich_server:2283      # come l'API raggiunge Immich
    PHOTOS_PUBLIC_URL=https://foto.example.com  # link "Apri in Immich"; vuoto = PHOTOS_URL
    PHOTOS_MAX_VIDEO_MB=300                   # peso massimo di un video caricato dall'app
    ```

    e la chiave API nel suo file, mai nel `.env` ([Segreti](produzione.md#segreti)):

    ```bash
    printf '%s' '<chiave API>' > infra/secrets/photos_api_key
    ```

    Se Immich gira sullo stesso Docker, collegare il suo container alla rete di Travel Planner
    (`docker network connect travelplanner_default immich_server`) oppure usare l'indirizzo pubblico.

5. `infra/scripts/deploy.sh` per riavviare l'API.
6. Facoltativo ma consigliato: il **modello di archiviazione** di Immich, perché i file stiano in una cartella per
   viaggio (sezione seguente).

## Cartella dell'album nella libreria di Immich

Di suo Immich salva i file per utente e per data di caricamento. Con il modello di archiviazione li mette nella
cartella dell'album, cioè del viaggio. È un'impostazione **globale** dell'istanza (vale per tutti gli utenti e
tutti gli album) che solo l'amministratore di Immich può cambiare: *Amministrazione → Impostazioni → Modello di
archiviazione* (Storage Template), attivarlo e scrivere come modello:

```text
{{#if album}}{{album}}{{else}}{{y}}/{{y}}-{{MM}}-{{dd}}{{/if}}/{{filename}}
```

Le foto in un album vanno in `<album>/`, le altre per data (`2027/2027-04-10/`). I file stanno in
`library/<etichetta>/...`, dove `<etichetta>` è l'**etichetta di archiviazione** (Storage label) dell'utente proprietario
(*Amministrazione → Utenti → modifica*, per esempio `viaggi` per l'utente di servizio) o, senza etichetta, il suo id.
Per le foto caricate da Travel Planner il proprietario è l'utente di servizio:
`library/viaggi/12 - Roma in primavera/IMG_1234.jpg`.

- Immich applica il modello quando rilegge i metadati di una foto: succede da sé dopo il caricamento e dopo ogni
  modifica di descrizione o tag. Quando un viaggio cambia nome, Travel Planner rinomina l'album e fa rileggere le
  sue foto (`refresh-metadata`, permesso dalla chiave API dell'utente di servizio, senza diritti di
  amministratore): i file si spostano nella cartella nuova entro qualche minuto.
- Le foto già in Immich prima di attivare il modello (anche quelle personali) restano dove sono finché non si
  rileggono: per spostarle tutte, l'amministratore avvia una volta *Amministrazione → Processi (Jobs) → Migrazione del
  modello di archiviazione (Storage Template Migration)*.
- Una foto in più album finisce nella cartella di uno solo. Le foto aggiunte da un partecipante con l'app Immich
  restano nella sua cartella (`library/<sua etichetta>/<album>/`).

In sviluppo le stesse impostazioni sono `Photos__Enabled`, `Photos__BaseUrl`, `Photos__PublicUrl` e
`Photos__ApiKey` (in produzione `Photos__ApiKeyFile`); Immich di sviluppo si prepara in un passo solo (vedi sotto).

## Accesso a Immich con Authelia

Authelia ([Accesso con Authelia](accesso.md)) ha un client OpenID Connect per Immich, con gli indirizzi di
ritorno di `IMMICH_HOST` (`https://foto.<dominio>`) e dell'app mobile, dichiarato da homelab-edge
(`services.d/immich.toml`). Chi è nel gruppo `immich` entra; chi è anche in `immich-admin` è amministratore
di Immich. In Immich, come amministratore, *Amministrazione → Impostazioni → Autenticazione OAuth*:

| Campo | Valore |
|---|---|
| Abilita | sì |
| Issuer URL | `https://auth.<dominio>` (`AUTH_HOST`) |
| Client ID | `immich` |
| Client Secret | il contenuto di `kit/data/prod/secrets/oidc_client_immich` di homelab-edge (`python3 kit/edge.py secrets --show` lì) |
| Scope | `openid email profile immich` |
| Role Claim | `immich_role` (amministratore chi è in `immich-admin`) |
| Metodo di autenticazione del token (se presente) | `client_secret_post` |
| Testo del pulsante | per esempio `Accedi con Authelia` |
| Registrazione automatica | sì: l'utente Immich nasce al primo accesso |
| Override URI mobile | no (l'app Immich usa `app.immich:///oauth-callback`, già registrato) |

- Un utente Immich che esiste già con **la stessa email** viene collegato al primo accesso: album e foto restano.
- L'utente di servizio di Travel Planner non serve che entri da Authelia: lavora con la chiave API.
- Se Immich è raggiungibile solo dalla rete di casa, il server di Immich deve comunque raggiungere `https://auth.<dominio>`.
- *Accesso con password* nella stessa pagina si può spegnere quando tutti entrano con Authelia (l'amministratore
  di Immich resta raggiungibile da riga di comando: `immich-admin`).
- Chi viene tolto dal gruppo o disattivato in lldap non entra più neanche in Immich; Immich non legge i gruppi di
  Travel Planner, quindi chiunque abbia un account in lldap può entrare in Immich (vede solo le proprie foto e gli
  album condivisi con lui).

## Immich in sviluppo

Il compose di sviluppo ha Immich (v3.4.2, senza machine learning) nel profilo `photos`, su
<http://localhost:2283>:

```bash
docker compose -f infra/docker-compose.dev.yml --env-file infra/.env --profile photos up -d
infra/scripts/immich-dev.sh        # poi riavviare l'API
```

Lo script crea l'amministratore di Immich, che fa da utente di servizio (`viaggi@travelplanner.local`; in
sviluppo è amministratore per comodità, in produzione non serve), un utente Immich per ogni email del database di
sviluppo (o per quelle passate come argomenti), attiva il modello di archiviazione con la cartella dell'album
(i file vanno in `infra/data/immich/library/admin/<album>/`), crea una chiave API e salva
`Photos:Enabled`, `Photos:BaseUrl` e `Photos:ApiKey` nei **segreti utente** dell'API (`dotnet user-secrets list
--project backend/src/TravelPlanner.Api`), fuori dal repository. Si può rilanciare: la chiave viene sostituita.
La password di tutti gli utenti Immich di sviluppo è `travelplanner-dev`. Le foto stanno in
`infra/data/immich/library`, il database di Immich in un volume Docker (`immich-db`).

Se c'è l'Authelia di sviluppo di homelab-edge (`infra/scripts/auth-dev.sh`) lo script attiva anche l'accesso OAuth in Immich
(passo 4), con issuer `https://host.docker.internal:9091`: è l'indirizzo con cui sia il container di Immich sia il
browser raggiungono Authelia (Docker Desktop lo aggiunge al file hosts di Windows; il certificato autofirmato è
fidato dal container con `NODE_EXTRA_CA_CERTS`). Si entra con gli utenti di prova di Authelia, che Immich collega
per email a quelli creati dallo script.

Per tornare senza foto: `dotnet user-secrets remove Photos:Enabled --project backend/src/TravelPlanner.Api`.

## Backup

Le foto sono nel backup di Immich (vedi la [sua guida](https://immich.app/docs/administration/backup-and-restore)),
non in quello di Travel Planner, che conserva solo l'id e il nome dell'album di ogni viaggio e, per ogni foto
caricata dall'app, chi l'ha caricata con giornata, tappa e i metadati già mandati (tabella `trip_photos`). I file
XMP stanno accanto alle foto nella libreria di Immich e sono nel suo backup. Ripristinando Immich da un backup gli
album restano collegati. Con un'installazione di Immich nuova, invece, gli album indicati non esistono più: per
ripartire da album vuoti vanno svuotate le colonne `photo_album_id` e `photo_album_name` della tabella `trips` e la
tabella `trip_photos`.
