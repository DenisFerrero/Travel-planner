# Funzionalità

## Accesso

Si entra con un account unico, lo stesso delle foto in Immich: il pulsante **Accedi** apre la pagina di accesso
(Authelia) nel browser e, con password e passkey, si torna nell'app. Gli account li crea un amministratore nella
pagina degli utenti (lldap) e li abilita con un gruppo; chi non è nel gruppo vede un messaggio chiaro e non entra.
Sul web la sessione resta in un cookie HttpOnly, su Android nell'archivio sicuro del telefono. Dettagli in
[Accesso con Authelia](accesso.md).

Nella pagina **Utenti** gli amministratori vedono chi è entrato, quando, con che ruolo, aprono la gestione degli
utenti e possono bloccare un account: le sue sessioni si chiudono subito. I viaggi degli altri non li vedono: chi
vede cosa è in [Ruoli e visibilità](ruoli.md).

### Stato del sistema

In cima alla pagina **Utenti** un riquadro riassume lo stato del server ("Tutto funziona", oppure "1 problema, 2
avvisi") e apre la pagina **Stato del sistema**, solo per gli amministratori. Ogni voce ha un pallino verde
(funziona), giallo (lento, in ritardo, quasi pieno), rosso (non risponde, non riuscito) o vuoto (disattivato o non
configurato), con i dati utili e, se qualcosa non va, il dettaglio tecnico dell'errore:

- **Server**: versione e commit dell'API, avvio e memoria usata; database con versioni di PostgreSQL e PostGIS,
  dimensione e migrazioni in attesa; spazio libero per i file dei viaggi; età e dimensione dell'ultimo backup
  notturno, o il messaggio se non è riuscito.
- **Accesso**: Authelia (risponde e l'emittente è quello configurato) e lldap; numeri degli account (bloccati,
  entrati negli ultimi 30 giorni, mai entrati con Authelia) e sessioni aperte; età dell'ultimo backup dell'accesso
  (Authelia e lldap), o il messaggio se non è riuscito.
- **Servizi**: percorsi (Valhalla), mezzi pubblici (OpenTripPlanner), ricerca dei luoghi e la sua riserva (Photon),
  Overpass, meteo, cambi della BCE (con il giorno dei cambi più recenti) e Immich (versione e utente di servizio).
- **Lavori periodici**: avvisi di pioggia, cartelle e foto dei viaggi (con i viaggi in coda) e scaricamento dei
  cambi, con l'ultimo giro e l'ultimo errore.

I controlli partono tutti insieme e ognuno aspetta al più 5 secondi; il risultato si riusa per 30 secondi,
**Ricontrolla** li rifà subito. Configurazione in [Produzione](produzione.md#stato-del-sistema).

<div class="phones" markdown>
<figure markdown>
![Accesso](screens/login_mobile.png){ .screen }
<figcaption>Accesso, con il cambio di lingua</figcaption>
</figure>
<figure markdown>
![Utenti](screens/admin_users_mobile.png){ .screen }
<figcaption>Account e blocco (amministratori)</figcaption>
</figure>
<figure markdown>
![Account](screens/account_mobile.png){ .screen }
<figcaption>Account, lingua e tema</figcaption>
</figure>
<figure markdown>
![Stato del sistema](screens/system_status_mobile.png){ .screen }
<figcaption>Stato del sistema (amministratori)</figcaption>
</figure>
</div>

![Stato del sistema: servizi e lavori periodici](screens/system_status_services_desktop.png){ .screen }

### Esportare i dati ed eliminare l'account

Nella pagina **Account**, sotto **I tuoi dati**:

- **Esporta i miei dati** scarica un archivio ZIP, utile anche come copia personale: profilo, luoghi salvati e
  raccolte, liste modello, notifiche e, per ogni viaggio a cui partecipi, un file `trip.json` con giornate, tappe,
  pernottamenti, spostamenti, spese, liste, proposte e diario, in JSON leggibile. Ci sono anche i file che hai
  caricato tu: scontrini e documenti (cartelle `Receipt/` e `Documents/` del viaggio, come nel [backup](backup.md))
  e le foto originali (`Album/`), ognuna con il suo file `.xmp` (descrizione, tag, posizione). `LEGGIMI.txt` spiega
  il contenuto, nella lingua dell'account. L'archivio si apre nel browser con un link personale che vale
  30 minuti; con tante foto è grande e lo scaricamento dura qualche minuto. Se Immich non risponde l'archivio arriva
  senza le foto e `LEGGIMI.txt` lo dice.
- **Elimina l'account** mostra prima cosa succede e, per confermare, chiede di scrivere il proprio nome:
    - i viaggi in cui sei l'unico partecipante si eliminano, con spese, documenti e foto;
    - dai viaggi condivisi esci; se eri l'unico proprietario il viaggio passa a un altro partecipante, da scegliere
      nell'elenco (proposto: chi può modificare, poi chi è entrato prima). Spese, documenti, liste e proposte
      restano al gruppo con il nome "Account eliminato" al posto del tuo; diario e voti alle tappe si eliminano;
    - i saldi ancora aperti sono elencati: dopo non si possono più segnare come pagati, conviene chiuderli prima;
    - le foto caricate nei viaggi condivisi restano nell'album senza il tuo nome (il tag `Caricato da/...` sparisce);
      con la casella **Elimina anche le foto** vanno invece nel cestino di Immich. In quel caso Immich deve
      rispondere: se non risponde non si elimina niente e si riprova più tardi;
    - luoghi, raccolte, liste modello e notifiche si eliminano; si chiudono subito tutte le sessioni, anche il
      controllo in background di notifiche e widget su Android, e il [calendario in
      abbonamento](#calendario-in-abbonamento) smette di funzionare.

    Serve la connessione e non si può annullare.

L'utente di Authelia (in lldap) **non** si elimina: è lo stesso di Immich e lo gestisce l'amministratore. Chi entra
di nuovo trova un account **nuovo e vuoto**; per togliere anche l'accesso l'amministratore lo toglie dal gruppo.
Dettagli in [Accesso con Authelia](accesso.md#eliminare-un-account).

Gli amministratori eliminano l'account di un altro dalla pagina **Utenti** (icona del cestino), con la stessa
anteprima e la scelta dei nuovi proprietari; il proprio si elimina solo dalla pagina **Account**.

<div class="phones" markdown>
<figure markdown>
![Esporta i miei dati](screens/account_export_mobile.png){ .screen }
<figcaption>Esporta i miei dati</figcaption>
</figure>
<figure markdown>
![Elimina l'account](screens/account_delete_mobile.png){ .screen }
<figcaption>Cosa succede eliminando l'account</figcaption>
</figure>
</div>

## Luoghi

Ogni persona salva i propri luoghi (musei, ristoranti, panorami…), indipendenti dai viaggi, e li organizza in
collezioni e tag. Si cercano su OpenStreetMap, con i nomi nella lingua dell'app: nome, indirizzo e categoria
arrivano già compilati e, con la [ricerca self-hosted](mappe-e-percorsi.md#ricerca-dei-luoghi), anche orari di
apertura, sito e telefono.

Sotto ogni luogo compaiono la media dei voti dati alle tappe che lo riguardano e l'ultimo viaggio in cui ci siete
stati (es. "4,5 su 5 · 2 voti · Ci siete stati: apr 2027, Roma in primavera"), anche quando lo si sceglie come
tappa. Contano solo i viaggi a cui partecipi adesso: voti e viaggi di gruppi di cui non fai parte non si vedono. Una
tappa riguarda il luogo se è stata aggiunta da lì, se ha lo stesso riferimento OpenStreetMap o lo stesso nome a meno
di 100 m (vale anche per le tappe aggiunte da un altro partecipante dal suo luogo).

![Luoghi salvati](screens/places_desktop.png){ .screen }

### Importare i luoghi da altre app

Con **Importa luoghi** si portano in Travel Planner i posti già salvati altrove, senza ricrearli a mano. Si
sceglie un file e compare l'anteprima: per ogni luogo lo stato (**Nuovo**, **Già salvato**, **Ripetuto nel file**,
**Da controllare**, **Senza posizione**), la collezione in cui metterli (nuova, con il nome dell'elenco, o una che
c'è già) e i tag da aggiungere. Nulla si salva finché non si tocca **Importa**.

- **Già salvato**: un luogo con lo stesso nome a meno di 100 m, o con lo stesso indirizzo, è già tra i tuoi; di
  partenza non è scelto.
- **Da controllare**: il file non aveva le coordinate (succede spesso con gli elenchi di Google) e la posizione è
  stata trovata cercando il nome su OpenStreetMap; conviene controllarla sulla mappa. Si cercano al massimo 50
  luoghi per file.
- **Senza posizione**: né coordinate né un risultato della ricerca; non si può importare.
- Le note del file finiscono nelle note del luogo; le cartelle (KML) o i tipi (GPX) diventano tag e, se il nome
  lo suggerisce ("Ristoranti", "Musei"…), la categoria.
- File fino a 10 MB e 2000 luoghi. Serve la connessione.

| Da dove | Come esportare | File |
|---|---|---|
| Google Maps, luoghi con la stella | [Google Takeout](https://takeout.google.com) → deseleziona tutto → **Maps (I tuoi luoghi)** → esporta; nello zip, `Takeout/Maps (I tuoi luoghi)/Luoghi salvati.json` | GeoJSON |
| Google Maps, elenchi ("Da visitare", elenchi creati da te) | Google Takeout → **Salvati** → esporta; nello zip, un CSV per elenco in `Takeout/Salvati/` | CSV |
| Google My Maps | Apri la mappa → menu ⋮ → **Esporta in KML/KMZ** → tutta la mappa | KML o KMZ |
| Organic Maps | **Preferiti** → menu ⋮ dell'elenco → **Esporta file** (o Condividi) | KML o KMZ |
| OsmAnd | **I miei luoghi** → **Preferiti** → menu → **Condividi** o **Esporta** | GPX |

![Anteprima dell'importazione](screens/places_import_desktop.png){ .screen }

## Viaggi e giornate

Un viaggio ha una giornata per ogni data. Le tappe nascono dai luoghi salvati o da una ricerca, si riordinano
trascinandole e si spostano tra giornate. Gli orari si calcolano dall'ora di partenza: durata della visita più
tempo della tratta. L'app segnala:

- le tappe con **orario fisso** (visite prenotate) che non si riescono a rispettare;
- quelle in cui si arriva **fuori dall'orario di apertura** (formato OpenStreetMap, es. `Tu-Su 09:00-19:00`).

Con i **pernottamenti** la giornata parte dall'alloggio della notte prima e torna a quello della sera; si può
scegliere un altro punto o nessuno.

<div class="phones" markdown>
<figure markdown>
![Giornata](screens/trip_day_hotel_mobile.png){ .screen }
<figcaption>Partenza e arrivo dall'hotel</figcaption>
</figure>
<figure markdown>
![Orari non rispettati](screens/trip_day_late_mobile.png){ .screen }
<figcaption>Avvisi su orari fissi e aperture</figcaption>
</figure>
<figure markdown>
![Pernottamenti](screens/lodgings_mobile.png){ .screen }
<figcaption>Pernottamenti</figcaption>
</figure>
</div>

## Spostamenti tra città

Voli, treni, traghetti e bus da una città all'altra si aggiungono dal menu del viaggio, **Spostamenti**: tipo,
luogo di partenza e di arrivo (dai luoghi salvati o cercandoli), giorno e ora di partenza e di arrivo, e se
servono compagnia, numero, codice di prenotazione, posti, chi viaggia (nessuno indicato = tutti) e note. I
documenti (biglietti, carte d'imbarco) si collegano allo spostamento dalla scheda Documenti.

**Orari locali.** Gli orari sono quelli del biglietto, ciascuno nell'ora del suo luogo: il server ricava il fuso
dalla posizione. Un volo Roma 18:00 → Lisbona 19:35 dura quindi 2 h 35 min, e l'app segnala "orari locali"
quando i fusi sono diversi. L'arrivo può essere il giorno dopo (treno notte), fino a 72 ore dalla partenza.

Nel programma lo spostamento è un blocco a orario fisso:

- **il giorno della partenza** finisce al luogo di partenza: l'app indica entro che ora esserci (2 ore prima
  per un volo, 45 minuti per un traghetto, 10 per treno e bus) e avvisa se le tappe finiscono troppo tardi;
- **il giorno dell'arrivo** comincia dal luogo d'arrivo, non prima dell'arrivo (più 30 minuti per uscire
  dall'aeroporto, 20 dal porto): l'ora d'inizio scelta per la giornata resta, ma se è troppo presto gli orari
  partono dopo l'arrivo.

Questo vale quando partenza e arrivo della giornata sono automatici; se si è scelto un altro punto, comanda la
scelta. Uno spostamento che parte e arriva lo stesso giorno prima dell'ora d'inizio apre la giornata, altrimenti
la chiude.

Gli spostamenti compaiono anche in **Oggi** (con l'ora in cui essere alla partenza, la prenotazione e le
indicazioni per arrivarci), nei **promemoria** sul telefono (per essere alla partenza in tempo, solo a chi
viaggia), nel **PDF** e nel **calendario**. Cambiando le date del viaggio si spostano con lui; uno che
finirebbe dopo la fine del viaggio viene tolto. Senza rete si cambiano solo i dettagli (compagnia, numero,
prenotazione, posti, chi viaggia, note); luoghi, orari, aggiunte ed eliminazioni richiedono la connessione.

<div class="phones" markdown>
<figure markdown>
![Arrivo in treno](screens/trip_day_transfer_arrival_mobile.png){ .screen }
<figcaption>La giornata comincia alla stazione</figcaption>
</figure>
<figure markdown>
![Partenza in aereo](screens/trip_day_transfer_departure_mobile.png){ .screen }
<figcaption>Il volo chiude la giornata</figcaption>
</figure>
<figure markdown>
![Spostamenti](screens/transfers_mobile.png){ .screen }
<figcaption>Spostamenti del viaggio</figcaption>
</figure>
<figure markdown>
![Oggi con un volo](screens/today_transfer_mobile.png){ .screen }
<figcaption>Il volo di oggi</figcaption>
</figure>
</div>

## In viaggio

Nei giorni del viaggio (secondo il fuso del viaggio, non quello del telefono) la schermata del viaggio si apre
sulla scheda **Oggi**, e nell'elenco dei viaggi quello in corso è segnato **In corso**. La scheda mostra:

- la tappa in cui siete, fino a che ora, e la **prossima tappa** con l'ora in cui partire, il conto alla
  rovescia e la tratta (mezzo, durata, linee). Per le tappe a orario fisso l'ora di partenza è l'ultimo momento
  utile per arrivare in tempo;
- **Naviga**: apre le indicazioni verso la tappa. Su Android il telefono propone le app di navigazione
  installate (Google Maps, OsmAnd, Organic Maps…); nel browser si aprono le indicazioni di Google Maps con il
  mezzo della tratta. "Naviga" c'è anche nel menu di ogni tappa del programma, anche per chi può solo vedere;
- la giornata in breve, con le tappe già passate spuntate.

Quando il gruppo è in ritardo, **Siamo in ritardo** (+10, +20, +30 minuti o un valore a scelta) sposta gli orari
dalla prossima tappa in poi; **Partiamo adesso** li ricalcola partendo in quel momento. Il programma non cambia:
cambiano solo gli orari, per tutti i partecipanti e in tempo reale. Le tappe a orario fisso restano alla loro
ora: il ritardo riduce l'attesa o, se non basta, compare l'avviso di ritardo. Il ritardo si vede anche
nell'intestazione della giornata nel programma; **Siamo in orario** lo toglie. Funziona anche senza rete: la
modifica parte al ritorno della connessione. Solo chi può modificare il viaggio indica il ritardo.

<div class="phones" markdown>
<figure markdown>
![In viaggio](screens/today_mobile.png){ .screen }
<figcaption>Oggi, con 15 minuti di ritardo</figcaption>
</figure>
</div>

### Cosa c'è qui vicino

Ristoranti, bar e caffè, gelaterie, supermercati, farmacie, bagni pubblici, bancomat, fermate dei mezzi, parcheggi,
musei e attrazioni intorno a un punto del viaggio, dal più vicino, con la distanza e i minuti a piedi stimati
(linea d'aria × 1,3, come per le tratte senza servizi di percorso). Si apre da:

- il menu di una **tappa** (*Qui vicino*): si cerca intorno alla tappa all'ora in cui la si lascia;
- l'icona accanto alla **partenza** e all'**arrivo** della giornata, di solito il pernottamento;
- il pulsante **Qui vicino** nella scheda *Oggi*: intorno alla tappa in cui siete (o all'ultima lasciata), adesso;
- la pagina **Luoghi**: intorno a dove si trova il telefono o il computer, adesso.

Ogni risultato dice se sarà **aperto** all'ora della ricerca ("Aperto fino alle 15:00", "Apre alle 18:30",
"Chiuso"), e **Solo aperti** nasconde gli altri. Gli orari si conoscono solo con la [ricerca
self-hosted](mappe-e-percorsi.md#ricerca-dei-luoghi) o con [Overpass](mappe-e-percorsi.md#cosa-ce-qui-vicino):
con l'istanza pubblica di Photon i risultati dicono "Orari non noti". Per ogni risultato:

- **Naviga** apre le indicazioni a piedi, come per le tappe;
- **Aggiungi dopo …** lo mette nella giornata subito dopo la tappa da cui si è partiti (o come prima tappa, dalla
  partenza della giornata), salvandolo anche tra i luoghi. C'è solo per chi può modificare il viaggio;
- **Salva nei luoghi** lo aggiunge ai propri luoghi.

**La mia posizione** cerca intorno a dove si è adesso. La posizione si legge una volta sola, quando la si sceglie,
solo se il permesso è concesso: non viene seguita, salvata né mostrata agli altri partecipanti, e al server arriva
solo per la ricerca. Senza permesso si cerca comunque intorno a tappe e pernottamenti. La ricerca passa sempre
dal server, quindi da offline non funziona: il foglio lo dice chiaramente.

<div class="phones" markdown>
<figure markdown>
![Qui vicino](screens/nearby_mobile.png){ .screen }
<figcaption>Ristoranti intorno al Colosseo alle 9:30</figcaption>
</figure>
</div>

### Widget sulla schermata principale

Su Android il widget **Travel Planner** mostra la stessa cosa della scheda Oggi senza aprire l'app: durante il
viaggio la prossima tappa con l'ora in cui partire e la tratta (o la tappa in cui siete e la successiva), gli
spostamenti del giorno con l'ora in cui essere alla partenza e, in volo o in treno, l'ora d'arrivo; fuori dalle
date del viaggio il prossimo viaggio con i giorni che mancano. Il ritardo del gruppo sposta anche gli orari del
widget. Toccandolo si apre il viaggio. Se due viaggi si sovrappongono conta quello con qualcosa in programma oggi.

Si aggiunge tenendo premuto sulla schermata principale → **Widget** → **Travel Planner**. Di base occupa 4×2
celle; si può restringere fino a una sola riga (2×1), dove restano viaggio, tappa e ora. I testi sono nella
lingua dell'app, i colori seguono il tema chiaro o scuro del telefono.

Il widget si aggiorna quando si esce dall'app, quando un altro partecipante cambia il viaggio mentre l'app è
aperta e, con l'app chiusa, con il controllo periodico delle notifiche (ogni 15 minuti o più, vedi
[Notifiche sul telefono](#notifiche-sul-telefono)), che con un widget resta attivo anche con le notifiche spente.
Gli orari della giornata sono calcolati in anticipo: il passaggio da una tappa all'altra avviene da solo, anche
senza rete. Uscendo dall'account il widget invita ad accedere; se l'app non si apre da più di una settimana
invita ad aprirla.

### Diario e "ci siamo stati"

Durante e dopo il viaggio il gruppo tiene traccia di com'è andata:

- **Ci siamo stati**: una spunta del gruppo sulla tappa, dal menu della tappa (**Voti e commenti**) o, in **Oggi**,
  con il pulsante sulla tappa in cui siete. La segna chi può modificare il viaggio, come il programma; nel programma
  la tappa mostra "Ci siamo stati".
- **Voti**: ognuno, anche chi può solo vedere, dà alla tappa da 1 a 5 stelle e una frase breve (fino a 280
  caratteri). Il voto è personale: si cambia o si toglie solo il proprio. Tutti vedono i voti degli altri con il
  nome; la tappa mostra la media e quanti hanno votato.
- **Diario**: sotto le tappe di ogni giornata, **Scrivi nel diario** aggiunge una voce con il tuo nome e l'ora.
  Tutti possono scrivere e leggere; ognuno modifica o elimina solo le proprie voci.

Spunte, voti e diario funzionano anche senza rete e compaiono subito agli altri. Copiando un viaggio o una giornata
non vengono copiati. Nel PDF del programma le tappe riportano "Ci siamo stati" e la media dei voti; nella
[pagina ricordo](#pagina-ricordo) compaiono se si sceglie "Diario e voti".

<div class="phones" markdown>
<figure markdown>
![Diario della giornata](screens/trip_diary_mobile.png){ .screen }
<figcaption>Diario della giornata</figcaption>
</figure>
<figure markdown>
![Voti e commenti](screens/stop_reviews_mobile.png){ .screen }
<figcaption>Voti e commenti di una tappa</figcaption>
</figure>
</div>

## Foto

Se il server è collegato a [Immich](foto.md), il viaggio ha la scheda **Foto**: le foto e i video di tutti,
ordinati per giornata e, quando la posizione lo permette, per tappa. Si aggiungono dal telefono o dal computer
(anche chi partecipa in sola lettura) e si guardano a tutto schermo scorrendo tra una e l'altra.

Le foto finiscono in un album Immich condiviso con i partecipanti che hanno un account Immich con la stessa
email: da lì si vedono anche nelle app di Immich, e chi usa il backup di Immich può aggiungerle direttamente
all'album.

- **Mappa**: il pulsante accanto ad *Apri in Immich* mostra sulla mappa le foto con la posizione dello scatto;
  toccandone una si apre a tutto schermo.
- **Per giornata o per persona**: la galleria si divide per giornata e tappa oppure per chi ha caricato le foto
  (una sezione per partecipante, divisa per giornate; in fondo *Altre foto*, quelle di cui non si sa chi le ha
  caricate). La scelta vale per tutto il gruppo e la fa chi può modificare il viaggio; sul telefono è il pulsante
  con le persone accanto ad *Aggiungi foto*.
- **Album in ordine**: in Immich l'album si chiama come il viaggio, con il suo numero davanti
  (`12 - Roma in primavera`), e si rinomina con il viaggio. Ogni foto caricata dall'app ha una descrizione
  (viaggio, giornata, tappa) e i tag `Travel Planner/…` e `Caricato da/<nome>`. Una foto senza GPS scattata
  durante una visita prende la posizione della tappa, e lo dice ("posizione della tappa"). Vedi [Foto](foto.md).
- **Senza rete**: le foto scelte restano sul telefono, in attesa di invio (si vedono in cima alla scheda), e
  partono da sole al ritorno della rete; *Invia ora* riprova subito, per esempio dopo che Immich è tornato
  disponibile. Una foto rifiutata dal server (formato non ammesso, troppo grande) si scarta e viene segnalata.
- **Posizione**: su Android l'app chiede il permesso di leggere la posizione delle foto, così quelle scelte dalla
  galleria finiscono sulla tappa giusta. Senza permesso si caricano lo stesso, solo nella giornata.

<div class="phones" markdown>
<figure markdown>
![Foto del viaggio](screens/photos_mobile.png){ .screen }
<figcaption>Foto per giornata e tappa</figcaption>
</figure>
<figure markdown>
![Foto per persona](screens/photos_by_person_mobile.png){ .screen }
<figcaption>Foto divise per persona</figcaption>
</figure>
<figure markdown>
![Mappa delle foto](screens/photos_map_mobile.png){ .screen }
<figcaption>Le foto sulla mappa</figcaption>
</figure>
</div>

## Viaggi e giornate come modello

Dal menu del viaggio, **Duplica** crea un nuovo viaggio con le stesse giornate, tappe, tratte scelte,
pernottamenti e spostamenti (senza prenotazioni, posti e chi viaggia, che sono di quel viaggio), a partire da
un'altra data: serve per rifare un viaggio riuscito o per prepararne uno simile.
La copia è tua e ha solo te come partecipante; spese, documenti e proposte non vengono copiati. Chiunque partecipi al
viaggio, anche in sola lettura, può duplicarlo.

Il pulsante **Copia la giornata** accanto al titolo aggiunge le tappe della giornata in fondo a un'altra, dello
stesso viaggio o di un altro che puoi modificare. Se la giornata di destinazione è vuota prende anche titolo,
note, ora di partenza e mezzo.

<div class="phones" markdown>
<figure markdown>
![Duplica il viaggio](screens/copy_trip_mobile.png){ .screen }
<figcaption>Duplica il viaggio</figcaption>
</figure>
<figure markdown>
![Copia la giornata](screens/copy_day_mobile.png){ .screen }
<figcaption>Copia la giornata</figcaption>
</figure>
</div>

I luoghi salvati restano personali: nelle tappe copiate da chi non ha salvato quel luogo, nome e posizione ci
sono ma il legame con il luogo salvato no.

## Meteo

Per le giornate dei prossimi 16 giorni l'intestazione mostra la previsione nel punto in cui la giornata inizia
(la prima tappa, altrimenti la partenza): tempo, massima e minima e, se c'è, la probabilità di pioggia. L'ultima
previsione resta visibile anche senza rete.

### Avviso pioggia

Per le tappe **all'aperto** l'app guarda la previsione ora per ora nel punto della tappa, nelle ore in cui la si
visita. Se in una di quelle ore la pioggia è probabile (almeno 60%, oppure almeno 1 mm nell'ora):

- la tappa mostra "Pioggia 85% dalle 14:00";
- l'intestazione della giornata dice "Pioggia dalle 14:00 su 2 tappe all'aperto", con **Giornate vicine senza
  pioggia**.

Sono all'aperto parchi e panorami; per le altre tappe (una piazza, un mercato, un giro in barca) si accende
**All'aperto** nella modifica della tappa, e lo si spegne per un panorama al coperto. Se la previsione oraria non è
disponibile resta l'avviso di prima, per tutta la giornata piovosa.

<div class="phones" markdown>
<figure markdown>
![Pioggia sulle tappe all'aperto](screens/weather_mobile.png){ .screen }
<figcaption>Pioggia sulla tappa all'aperto</figcaption>
</figure>
<figure markdown>
![Giornate vicine senza pioggia](screens/rain_mobile.png){ .screen }
<figcaption>Giornate vicine senza pioggia</figcaption>
</figure>
</div>

**Giornate vicine senza pioggia** elenca le tappe sotto la pioggia e le giornate del viaggio fino a tre giorni prima
o dopo con una previsione senza pioggia probabile. Con **Scambia** il programma delle due giornate si scambia:
tappe, titolo, note, ora di partenza e mezzo predefinito. Restano alla loro data pernottamenti, spostamenti, punti di
partenza e arrivo, diario, spese e documenti della giornata; il ritardo del gruppo si azzera. Prima di scambiare
l'app avvisa se ci sono tappe con orario fisso (spesso sono prenotazioni). Lo scambio c'è anche senza pioggia, con
l'icona ⇄ nell'intestazione della giornata, e serve la connessione. Chi può solo vedere vede gli avvisi ma non
scambia.

**Avviso al gruppo.** Il server controlla ogni 30 minuti le giornate di oggi e domani. La sera prima (dalle 18 alle
22, ora del viaggio) o, se allora non pioveva, la mattina stessa (dalle 6 alle 11) manda a tutti i partecipanti la
notifica "Pioggia prevista domani dalle 14:00: 2 tappe all'aperto", che apre la giornata. L'avviso parte una sola
volta per giornata, anche se poi la previsione cambia; la mattina conta solo la pioggia che deve ancora arrivare.

Le previsioni sono di [Open-Meteo](https://open-meteo.com) (dati CC BY 4.0). Vedi
[Mappe e percorsi](mappe-e-percorsi.md#meteo) per disattivarle o usare un'istanza propria.

## Tratte

Ogni tappa ha la tratta per arrivarci. La giornata ha un mezzo predefinito e ogni tratta può cambiarlo e
scegliere tra le alternative. A piedi, in bici e in auto si scelgono anche le strade, toccando la mappa nei punti
da cui passare. Con i mezzi pubblici l'app mostra linee, fermate, cambi e orari reali.

![Scelta delle strade sulla mappa](screens/route_editor_desktop.png){ .screen }

I servizi di percorso sono facoltativi: senza, i tempi sono stimati dalla distanza in linea d'aria e l'app lo
indica. Vedi [Mappe e percorsi](mappe-e-percorsi.md).

Se l'installazione dichiara le sue [zone coperte](mappe-e-percorsi.md#zone-coperte) e un viaggio ne esce, sopra
il programma compare un avviso con i luoghi fuori zona: lì i tempi sono stimati e la mappa è meno dettagliata.

![Avviso per i luoghi fuori dalle zone coperte](screens/trip_day_outside_desktop.png){ .screen }

## Ottimizzazione dell'ordine

"Ottimizza l'ordine" propone l'ordine di visita che riduce gli spostamenti, rispettando orari fissi, orari di
apertura e punti di partenza e arrivo. Mostra il confronto con l'ordine attuale e cambia il viaggio solo se si
applica.

![Proposta di un nuovo ordine](screens/optimize_hotel_desktop.png){ .screen }

## Insieme, in tempo reale

I partecipanti hanno un ruolo: proprietario, può modificare, può vedere (cosa può fare ciascuno in
[Ruoli e visibilità](ruoli.md)). Chi ha il viaggio aperto vede subito le
modifiche degli altri e dove si trovano (anello giallo, iniziali accanto alla giornata). Se due persone cambiano
la stessa tappa, la seconda viene avvisata e vede i dati aggiornati prima di salvare di nuovo.

![Altri partecipanti collegati](screens/trip_live_desktop.png){ .screen }

## Notifiche

La voce **Notifiche** della navigazione, con il numero delle non lette, raccoglie quello che fanno gli altri:

- modifiche al programma di un viaggio a cui partecipi (una sola notifica per persona, che conta le modifiche
  finché non la leggi);
- spese nuove, modificate o eliminate che ti riguardano (le hai pagate o le dividi; la notifica apre le Spese);
- documenti caricati (la notifica apre i Documenti);
- voci delle liste che ti affidano (la notifica apre le Liste);
- proposte nuove e proposte chiuse, con l'opzione scelta (la notifica apre le Proposte);
- voci nuove del diario (una sola notifica per persona, che conta le voci finché non la leggi; apre il programma).
  Voti e "ci siamo stati" non generano notifiche;
- spese che superano il 90% del budget previsto o il budget intero (una volta per soglia, apre le Spese);
- pioggia prevista sulle tappe all'aperto, la sera prima o la mattina (una volta per giornata, apre la giornata;
  vedi [Avviso pioggia](#avviso-pioggia));
- quando ti aggiungono a un viaggio, cambiano il tuo ruolo o ti tolgono, e quando un viaggio viene eliminato.

Toccando una notifica si apre il viaggio; aprendo un viaggio le sue notifiche diventano lette. Le notifiche
restano 90 giorni. Niente email. Il numero si aggiorna subito mentre hai un viaggio aperto, altrimenti entro un
minuto.

![Notifiche](screens/notifications_mobile.png){ .screen }

### Notifiche sul telefono

Nell'app per Android, in **Account → Notifiche sul telefono**, si possono accendere due cose, ognuna per conto
suo:

- **Notifiche del gruppo**: le stesse notifiche qui sopra arrivano anche come notifiche del telefono, raggruppate
  per viaggio, quando l'app non è aperta davanti a te. Con l'app in background arrivano entro un minuto; con
  l'app chiusa Android controlla circa ogni 15 minuti (anche di più se la batteria è bassa o il telefono è
  fermo da tempo). Ogni notifica arriva una volta sola; quelle del programma che si aggiornano sostituiscono la
  precedente. Riaprendo l'app spariscono dalla tendina e restano nella voce Notifiche.
- **Promemoria delle tappe**: un avviso prima della partenza di ogni giornata con tappe e prima di partire per
  ogni tappa a orario fisso (contando la tratta), e prima dell'ora in cui essere alla partenza di uno
  [spostamento](#spostamenti-tra-citta) in cui si viaggia, con 15, 30 o 60 minuti di anticipo. Gli orari sono quelli
  del fuso del viaggio. Si preparano per i 7 giorni successivi e si aggiornano quando il programma cambia (anche
  per il ritardo indicato prima della partenza), a ogni apertura dell'app e dopo il riavvio del telefono.

Toccando una notifica si apre il viaggio, già sulla scheda giusta (Spese, Liste, Proposte, Documenti; le
modifiche al programma aprono il programma); un promemoria apre la scheda Oggi.
Le notifiche sono nella lingua dell'app e i canali (*Notifiche del gruppo*, *Promemoria delle tappe*) si possono
regolare anche dalle impostazioni di Android. Al primo uso l'app chiede il permesso per le notifiche; per i
promemoria all'ora precisa Android 14 e successivi chiedono un secondo permesso (**Sveglie e promemoria**):
senza, arrivano con qualche minuto di tolleranza. Uscendo dall'account le notifiche si spengono.

Nessun servizio esterno: niente Google Firebase né altri servizi di notifiche push. È il telefono a chiedere al
server se c'è qualcosa di nuovo. Nel browser questa sezione non c'è.

## Senza rete

L'app conserva sul dispositivo i viaggi aperti e quelli in programma. Senza rete:

- viaggi, luoghi e tratte già calcolate restano consultabili;
- i dettagli di tappe, giornate e spostamenti, il ritardo del gruppo, spese e budget si modificano e partono al
  ritorno della rete; i conflitti con le modifiche degli altri vengono elencati;
- liste (anche da una [lista modello](#liste-modello) già aperta una volta), proposte e voti, "ci siamo stati",
  voti alle tappe e voci del diario si aggiungono e si cambiano anche offline;
- le foto scelte restano in coda sul telefono e si caricano al ritorno della rete;
- su Android la **mappa offline** del viaggio (vie intorno a tappe e alloggi) si scarica dal menu del viaggio;
- la foto di uno scontrino resta sul telefono e si allega alla spesa al ritorno della rete.

<div class="phones" markdown>
<figure markdown>
![Offline](screens/trip_offline_mobile.png){ .screen }
<figcaption>Viaggio consultato offline</figcaption>
</figure>
<figure markdown>
![Mappa offline](screens/offline_map_saved_mobile.png){ .screen }
<figcaption>Mappa offline scaricata</figcaption>
</figure>
</div>

## Liste

La sezione **Liste** del viaggio ha due elenchi condivisi: **Da fare** (prenotazioni, biglietti, assicurazione)
e **Bagagli**. Si scrive la voce e si preme Invio; con *Altri dettagli*, o toccando una voce già scritta, si
sceglie chi se ne occupa, una scadenza (solo per le cose da fare, in rosso quando è passata) e delle note.
L'ordine si cambia trascinando la maniglia; in alto si vede quante voci sono fatte.

![Liste](screens/checklist_mobile.png){ .screen }

Nei bagagli una voce può essere **del gruppo** (l'adattatore: basta che qualcuno lo porti, la spunta dice chi) o
**per ognuno** (il documento d'identità): ciascuno la spunta per sé e la riga mostra quanti l'hanno già messa in
valigia.

- Chi modifica il viaggio aggiunge, cambia, ordina ed elimina le voci e le spunta tutte.
- Chi lo guarda in sola lettura spunta le proprie voci "per ognuno" e quelle di cui si occupa.
- Chi viene incaricato di una voce riceve una notifica.

Le liste funzionano anche senza rete e si aggiornano in tempo reale sugli altri telefoni. Copiando il viaggio
passano le voci ancora da fare e quelle per ognuno, senza incaricati né spunte e con le scadenze spostate come le
date.

### Liste modello

Le liste che servono a ogni viaggio ("Weekend in città", "Montagna", "Volo con bagaglio a mano") si salvano come
**liste modello** e si riusano con un tocco. Sono personali: le vede e le usa solo chi le ha create.

- **Salvare.** Nelle Liste del viaggio, menu *Liste modello* > *Salva come lista modello*: si sceglie il nome e
  quali liste salvare (da fare, bagagli o tutte e due). Si salvano le voci con le note e "per ognuno"; le scadenze
  diventano "giorni prima della partenza" (il 3 aprile per un viaggio che parte il 10 diventa "7 giorni prima").
  Incaricati e spunte restano nel viaggio. Con il nome di una lista modello che c'è già, la si sostituisce.
- **Usare.** Menu *Liste modello* > *Usa una lista modello* (o il pulsante che compare quando una lista è vuota),
  poi un tocco sulla lista scelta. Entrano le voci che mancano, con la scadenza calcolata dalla partenza del
  viaggio; quelle che ci sono già (stessa lista e stesso testo, maiuscole a parte) non si ripetono. Serve poter
  modificare il viaggio; funziona anche senza rete, se le liste modello sono già state aperte una volta.
- **Gestire.** Pagina *Account* > *Gestisci le liste modello*, o lo stesso menu: nuova lista, modifica del nome e
  delle voci (una scadenza negativa vuol dire "durante il viaggio"), eliminazione. I viaggi in cui una lista è
  stata usata non cambiano.

![Usa una lista modello](screens/template_use_mobile.png){ .screen }
![Modifica di una lista modello](screens/template_editor_mobile.png){ .screen }

## Proposte e voti

Quando il gruppo deve decidere (dove cenare, cosa vedere la domenica, a che ora partire) qualcuno apre una
**proposta** nella sezione **Proposte** del viaggio: una domanda, almeno due opzioni e, se serve, la giornata a
cui si riferisce, un giorno entro cui votare e la possibilità di votare più opzioni. Un'opzione è un testo libero
oppure un **luogo**, scelto tra i propri o cercato, con una nota facoltativa (es. "prenotare una settimana prima").

Ognuno vota toccando un'opzione e cambia idea quando vuole; sotto ogni opzione si vedono i voti e chi li ha dati.
Finché la proposta è aperta chiunque può aggiungere un'opzione. Nel programma, la giornata con proposte aperte
mostra un avviso che porta a votare; nella sezione il numero accanto al nome dice quante sono aperte.

<div class="phones" markdown>
<figure markdown>
![Proposte](screens/proposals_mobile.png){ .screen }
<figcaption>Proposte da votare</figcaption>
</figure>
<figure markdown>
![Chiudi la proposta](screens/proposal_close_mobile.png){ .screen }
<figcaption>Chiusura con la più votata</figcaption>
</figure>
</div>

Chi ha creato la proposta, o chi può modificare il viaggio, la **chiude** scegliendo l'opzione decisa: l'app
propone la più votata, a parità la scelta è di chi chiude. Gli altri ricevono una notifica. Passato il giorno indicato la
proposta resta aperta con la scritta *Scaduta: da chiudere*: non si chiude da sola. Una proposta chiusa si può
riaprire.

Se l'opzione scelta è un luogo, **Aggiungi come tappa** la mette in fondo alla giornata della proposta (o a quella
che si sceglie) con nome, posizione, indirizzo e nota.

- Tutti i partecipanti, anche in sola lettura, propongono, aggiungono opzioni e votano.
- Chi ha creato la proposta e chi modifica il viaggio la cambiano, la chiudono, la riaprono e la eliminano.
- Un'opzione la toglie chi l'ha aggiunta, chi ha creato la proposta o chi modifica il viaggio; ne restano almeno due.
- Solo chi modifica il viaggio aggiunge la scelta al programma.

Proposte, opzioni, voti e chiusura funzionano anche senza rete e partono al ritorno della rete; aggiungere la tappa
richiede la connessione (si calcolano le tratte). Duplicando il viaggio le proposte non vengono copiate.

## Spese e documenti

Spese con categoria, valuta (con il cambio), chi ha pagato e tra chi si divide; il riepilogo calcola i saldi e i
pagamenti che pareggiano i conti, anche offline. Chi usa Tricount può collegare il tricount del gruppo.

**Cambio proposto.** Scegliendo una valuta diversa da quella del viaggio, il cambio si compila da solo con quello
di riferimento della **Banca Centrale Europea** per la data della spesa (la giornata scelta, altrimenti la data
dello scontrino o oggi; per sabati e festivi l'ultimo giorno lavorativo prima), con sotto "Cambio BCE del 9 apr:
pari a 26,49 €". Si può correggere: un cambio scritto a mano non viene più toccato, e quello salvato con la spesa
non cambia anche se la BCE lo aggiorna. Cambiando valuta o giornata il suggerimento si aggiorna. Senza rete si usa
l'ultimo cambio ricevuto per la stessa coppia di valute, segnalato come tale; se non c'è, il cambio si scrive a
mano. La BCE pubblica circa 30 valute (dollaro, sterlina, franco svizzero, yen, corone, zloty, fiorino…): per le
altre il cambio resta da scrivere. Chi installa può spegnere i suggerimenti (`EXCHANGE_RATES_ENABLED=false`).

Una spesa si divide in tre modi, scelti sotto *Divisa tra*:

- **Parti uguali**: la stessa cifra per ognuno (il modo di sempre).
- **Quote**: ognuno conta per un numero di parti, per esempio 2 per chi viene in coppia e 1 per chi è da solo;
  accanto a ogni quota si vede quanto fa. Vanno bene anche le mezze quote (0,5).
- **Importi**: quanto spetta a ognuno, nella valuta della spesa (il menu di pesce, il biglietto ridotto); l'app
  dice quanto manca o quanto si supera il totale e salva solo quando la somma torna.

I centesimi che avanzano dalla divisione vanno sempre alle stesse persone, così i conti non cambiano da un
dispositivo all'altro; le spese in un'altra valuta si convertono in proporzione.

### Budget previsto

Prima di partire il gruppo può fissare quanto pensa di spendere (*Fissa un budget*, nelle Spese): un **totale**,
un importo **per categoria** (alloggio, cibo…) o entrambi, nella valuta del viaggio. Gli importi si scrivono **per
il gruppo** oppure **a persona**: a persona il budget del gruppo cresce con i partecipanti. Senza totale vale la
somma delle categorie.

Nelle Spese una barra confronta lo speso con il previsto e dice quanto resta o di quanto si è sforato; le categorie
con un budget hanno la loro barra. La barra cambia colore oltre il 90% e oltre il budget. A viaggio in corso
compare anche una stima: *a questo ritmo*, quanto si spenderà a fine viaggio (speso finora diviso i giorni
trascorsi, per i giorni del viaggio). I rimborsi non contano. Il budget lo fissa chi può modificare il viaggio,
anche offline; quando le spese superano il 90% o il budget intero gli altri ricevono una notifica. Copiando il
viaggio il budget resta.

![Budget previsto](screens/budget_plan_mobile.png){ .screen }

Quando qualcuno restituisce i soldi, il pagamento si **segna come pagato** (uno alla volta o *Segna tutti*): diventa
un rimborso che conta nei saldi ma non nel totale speso, compare tra i *Rimborsi segnati* e si può annullare.
Per ogni persona i conti mostrano quanto ha pagato, la sua quota delle spese e, a parte, i rimborsi dati o
ricevuti: la somma delle quote resta il totale speso.
Quando nessuno deve più niente il riepilogo mostra **Conti chiusi**. Chi riceve o fa il rimborso riceve una notifica.
Biglietti e prenotazioni (PDF, immagini, testo, fino a 20 MB) si caricano e si collegano a giornate, tappe,
pernottamenti o spese.

### Spese dagli scontrini

Nell'app Android il pulsante **Scontrino** (in Spese) fotografa uno scontrino e apre la nuova spesa già
compilata: nome dell'esercizio, importo totale, valuta, giornata del viaggio (dalla data) e categoria; chi paga è
chi scatta, divisa tra tutti. Si controlla, si cambia la divisione se serve e si salva; la foto resta allegata alla
spesa (si può anche non allegarla).

- **Tutto sul telefono.** Lo scanner di documenti e il riconoscimento del testo sono quelli di Google ML Kit e
  lavorano senza rete: lo scontrino non viene inviato a nessun servizio. Al server arriva solo la foto, come
  allegato della spesa.
- **Da controllare.** Sotto i campi letti c'è la nota *Letto dallo scontrino*; se il valore è stato indovinato
  (es. senza la voce del totale, o con la ragione sociale al posto dell'insegna) diventa *da controllare*.
  La spesa non si salva mai da sola.
- **Scontrini italiani.** Le regole seguono il documento commerciale dei registratori telematici (TOTALE
  COMPLESSIVO, DI CUI IVA, pagamento contante o elettronico, resto) e controllano che i conti tornino; per gli
  scontrini esteri si riconoscono le voci più comuni (TOTAL, SUMME, TOTAL TTC…) e le valute (CHF, GBP, USD…).
- **Quando sbaglia.** L'icona *Copia il testo letto* copia il testo e le posizioni lette (non la foto):
  incollato in una segnalazione diventa un caso di test (vedi [Sviluppo](sviluppo.md#scontrini)).
- Scanner e lettura del testo arrivano da Google Play services. Sui telefoni senza (es. Huawei recenti) si
  scatta con la fotocamera normale e la foto si allega, ma importo e nome vanno scritti a mano. Sul web la
  spesa si inserisce a mano come sempre.

<div class="phones" markdown>
<figure markdown>
![Spese](screens/budget_mobile.png){ .screen }
<figcaption>Riepilogo delle spese</figcaption>
</figure>
<figure markdown>
![Conti chiusi](screens/budget_closed_mobile.png){ .screen }
<figcaption>Rimborsi segnati e conti chiusi</figcaption>
</figure>
<figure markdown>
![Nuova spesa](screens/expense_dialog_mobile.png){ .screen }
<figcaption>Nuova spesa</figcaption>
</figure>
<figure markdown>
![Spesa divisa per quote](screens/expense_shares_mobile.png){ .screen }
<figcaption>Spesa divisa per quote</figcaption>
</figure>
<figure markdown>
![Spesa da scontrino](screens/expense_receipt_mobile.png){ .screen }
<figcaption>Spesa compilata dallo scontrino</figcaption>
</figure>
<figure markdown>
![Documenti](screens/documents_mobile.png){ .screen }
<figcaption>Documenti del viaggio</figcaption>
</figure>
</div>

## Esportazione

Dal menu del viaggio, **Esporta** prepara tre file con il viaggio com'è in quel momento:

- **Programma in PDF**: giornate con orari, tratte (mezzo, durata, distanza, linee), avvisi sugli orari, note,
  spostamenti (con prenotazioni e posti), pernottamenti, le liste da fare e dei bagagli (con una casella per voce, da spuntare anche su carta) e il budget
  previsto confrontato con le spese fin qui; da stampare o tenere sul telefono. Le tappe segnate riportano
  "Ci siamo stati" e la media dei voti (senza nomi né frasi).
- **Calendario (.ics)**: un evento per tappa, dall'arrivo alla partenza, uno per ogni pernottamento e uno per
  ogni spostamento; si importa in Google Calendar, Outlook o Apple Calendar. Gli orari sono nel fuso del viaggio,
  quelli degli spostamenti nell'ora esatta di partenza e arrivo.
- **Tracce GPX**: tappe e pernottamenti come punti, una traccia per giornata con i percorsi delle tratte; si apre in
  OsmAnd, Organic Maps, Komoot e simili. Gli spostamenti tra città non ci sono (una linea dritta Roma–Lisbona
  non serve a nessun navigatore).

Il file si apre con un link temporaneo (pochi minuti), come i documenti, ed è nella lingua dell'app. Esportare
richiede la connessione; dopo una modifica al viaggio va esportato di nuovo.

![Esporta](screens/export_mobile.png){ .screen }

### Calendario in abbonamento

Per non esportare di nuovo a ogni modifica: nella pagina **Account** (o da **Esporta**, ultima voce)
**Calendario in abbonamento** → **Crea il link**. È un link personale con **tutti i viaggi a cui partecipi**, da
aggiungere una volta al calendario: il calendario lo riscarica da solo e le modifiche al programma (tappe, orari,
pernottamenti, spostamenti) arrivano senza fare nulla. Gli eventi sono gli stessi del file .ics, nella lingua del
tuo account, con il nome del viaggio nella descrizione.

- **Google Calendar**: **Aggiungi a Google Calendar** apre la pagina di Google che propone l'abbonamento; in
  alternativa, dal computer, *Altri calendari* > **+** > *Da URL* e incolla il link. L'app di Google Calendar per
  Android non permette di aggiungerlo, ma una volta aggiunto dal computer il calendario compare anche sul telefono.
  Google lo riscarica quando vuole lui, di solito ogni poche ore: una modifica può metterci un po' ad arrivare.
- **Apple Calendario**: **Apri nel calendario** (dal Mac), oppure *File* > *Nuovo abbonamento a calendario*; su
  iPhone *Impostazioni* > *Calendario* > *Account* > *Aggiungi account* > *Altro* > *Aggiungi calendario*.
- **Outlook**: *Aggiungi calendario* > *Sottoscrivi dal Web*. **Thunderbird**: *Nuovo calendario* > *Sulla rete*,
  formato iCalendar.

Il link funziona **senza entrare** (i calendari non sanno passare da Authelia), quindi chi lo ha vede i tuoi viaggi:
tienilo per te. **Nuovo link** ne fa uno diverso e quello di prima smette subito di funzionare (va sostituito nei
calendari); **Ritira il link** lo spegne. Smette di aggiornarsi anche se l'account viene bloccato dalla pagina
**Utenti** o se non entri nell'app per **tre mesi** (chi è stato tolto dal gruppo in lldap non lo tiene per
sempre): in quel caso riparte da solo, con lo stesso link, al primo accesso. Il server deve essere raggiungibile da
Internet perché Google o Outlook possano scaricarlo.

![Calendario in abbonamento](screens/calendar_feed_mobile.png){ .screen }

## Pagina ricordo

Per mostrare il viaggio a chi non usa l'app (i nonni, i colleghi, chi non è venuto), dal menu del viaggio
**Pagina ricordo** crea un link a una pagina web in sola lettura: titolo e date, la mappa con le tappe numerate e i
percorsi colorati per giornata, il programma giorno per giorno con orari e tratte, e le foto di ogni giornata.
Si apre in qualsiasi browser, senza accesso e senza installare niente, con i colori chiari o scuri secondo il tema
del dispositivo di chi la guarda.

La gestisce chi può modificare il viaggio, e si sceglie:

- **quanto vale il link**: 7 giorni, 30 giorni o un anno; poi la pagina dice che il link è scaduto. La scadenza si
  può rinnovare in ogni momento;
- **la lingua** della pagina (italiano, inglese o spagnolo); chi la apre può cambiarla dal fondo della pagina;
- **cosa mostrare** oltre al programma: mappa, foto (se il server ha [Immich](foto.md)), nomi dei partecipanti
  (solo il nome), totale speso con le categorie e la spesa a testa, note delle tappe e descrizione del viaggio,
  **diario e voti** (spento di base: "ci siamo stati", media dei voti in stelle, le frasi con il nome di battesimo di
  chi le ha scritte e le voci del diario sotto ogni giornata, con nome di battesimo e ora).

Gli spostamenti compaiono con tipo, numero e orari. Pernottamenti e loro indirizzi, codici di prenotazione e posti
degli spostamenti, documenti, scontrini, email e conti tra le persone non compaiono mai, qualunque
scelta si faccia. La pagina non finisce sui motori di ricerca.

C'è un solo link per viaggio: **Nuovo link** lo sostituisce (quello di prima smette di funzionare, utile se è
finito nelle mani sbagliate) e **Ritira il link** lo spegne. Le modifiche al viaggio compaiono subito nella pagina:
non va rigenerata. Creare e gestire il link richiede la connessione.

![Pagina ricordo](screens/memory_mobile.png){ .screen }

## Italiano, inglese e spagnolo

L'app usa la lingua del dispositivo se è italiano, inglese o spagnolo, altrimenti l'inglese; dalla schermata di
accesso o dall'account si sceglie una lingua fissa. Date, numeri e importi seguono la lingua, e anche i messaggi del server
arrivano nella lingua scelta.

<div class="phones" markdown>
<figure markdown>
![Giornata in inglese](screens/en_trip_day_mobile.png){ .screen }
<figcaption>La giornata in inglese</figcaption>
</figure>
<figure markdown>
![Spese in inglese](screens/en_budget_mobile.png){ .screen }
<figcaption>Spese con importi all'inglese</figcaption>
</figure>
<figure markdown>
![Giornata in spagnolo](screens/es_trip_day_mobile.png){ .screen }
<figcaption>La giornata in spagnolo</figcaption>
</figure>
</div>

## Tema chiaro e scuro

L'app segue il tema chiaro o scuro del dispositivo; dall'**Account** si sceglie **Tema**: *Dispositivo*, *Chiaro* o
*Scuro*. La scelta resta sul dispositivo, come la lingua, e vale subito senza riavviare.

Il tema scuro è la stessa mappa di notte: fondi verde-petrolio (mai nero puro), testi chiari con contrasto almeno
AA, il giallo del sentiero per la giornata scelta e le evidenziazioni. Le categorie delle spese, i colori dei mezzi
e quelli scelti per le giornate si schiariscono un po' per restare leggibili. La mappa vettoriale (anche quella
scaricata per l'uso offline) usa colori notturni; le mappe a tile raster di un server esterno si vedono invertite.
Il riquadro del marchio nella schermata di accesso resta uguale nei due temi.

Anche la [pagina ricordo](#pagina-ricordo) e il widget Android seguono il tema del dispositivo di chi li guarda;
il PDF esportato resta chiaro, pensato per la stampa.

<div class="phones" markdown>
<figure markdown>
![Giornata nel tema scuro](screens/dark_trip_day_mobile.png){ .screen }
<figcaption>La giornata nel tema scuro</figcaption>
</figure>
<figure markdown>
![Mappa nel tema scuro](screens/dark_trip_map_mobile.png){ .screen }
<figcaption>La mappa della giornata</figcaption>
</figure>
<figure markdown>
![Oggi nel tema scuro](screens/dark_today_mobile.png){ .screen }
<figcaption>In viaggio, scheda Oggi</figcaption>
</figure>
</div>

![Spese nel tema scuro](screens/dark_budget_desktop.png){ .screen }
