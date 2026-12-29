# Funzionalità

## Accesso

Si entra con un account unico, lo stesso delle foto in Immich: il pulsante **Accedi** apre la pagina di accesso
(Authelia) nel browser e, con password e passkey, si torna nell'app. Gli account li crea un amministratore nella
pagina degli utenti (lldap) e li abilita con un gruppo; chi non è nel gruppo vede un messaggio chiaro e non entra.
Sul web la sessione resta in un cookie HttpOnly, su Android nell'archivio sicuro del telefono. Dettagli in
[Accesso con Authelia](accesso.md).

L'app Android al primo avvio chiede l'indirizzo del **server** del gruppo (es. `viaggi.example.com`). Si può cambiare
dalla schermata di accesso o dall'account: l'app esce, cancella i dati salvati sul telefono e si riavvia sul server
nuovo; viaggi e foto sul server vecchio restano dove sono ([Scelta del server](android.md#scelta-del-server)). L'app
web usa il server da cui è aperta.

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
  notturno del database (con il controllo di integrità settimanale) e di quello degli allegati, o il messaggio se
  non è riuscito.
- **Accesso**: Authelia (risponde e l'emittente è quello configurato) e lldap; numeri degli account (bloccati ed
  entrati negli ultimi 30 giorni) e sessioni aperte; età dell'ultimo backup dell'accesso
  (Authelia e lldap), o il messaggio se non è riuscito.
- **Servizi**: percorsi (Valhalla), mezzi pubblici (OpenTripPlanner), ricerca dei luoghi e la sua riserva (Photon),
  Overpass, meteo, cambi della BCE (con il giorno dei cambi più recenti) e Immich (versione e utente di servizio).
- **Lavori periodici**: avvisi di pioggia, cartelle e foto dei viaggi (con i viaggi in coda), scaricamento dei
  cambi, promemoria dei conti e pulizia dei dati vecchi, con l'ultimo giro e l'ultimo errore.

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
  raccolte, liste modello, notifiche, Casa e documenti per viaggiare e, per ogni viaggio a cui partecipi, un file `trip.json` con giornate, tappe,
  pernottamenti, spostamenti, spese, liste, proposte e diario, in JSON leggibile. Ci sono anche i file che hai
  caricato tu: scontrini e documenti (cartelle `Receipt/` e `Documents/` del viaggio, come nel [backup](backup.md)).
  Le foto no: restano negli album di [Immich](foto.md), da cui si scaricano. `LEGGIMI.txt` spiega il contenuto,
  nella lingua dell'account. L'archivio si apre nel browser con un link personale che vale 30 minuti.
- **Elimina l'account** mostra prima cosa succede e, per confermare, chiede di scrivere il proprio nome:
    - i viaggi in cui sei l'unico partecipante si eliminano, con spese, documenti e foto;
    - dai viaggi condivisi esci; se eri l'unico proprietario il viaggio passa a un altro partecipante, da scegliere
      nell'elenco (proposto: chi può modificare, poi chi è entrato prima). Spese, documenti, liste e proposte
      restano al gruppo con il nome "Account eliminato" al posto del tuo; diario e voti alle tappe si eliminano, anche
      quelli delle [tappe eliminate](#cronologia-e-tappe-eliminate) ancora recuperabili. I nomi
      scritti nei testi (es. la descrizione di un rimborso) restano come sono;
    - i saldi ancora aperti sono elencati: conviene chiuderli prima (dopo gli altri li possono ancora segnare come
      pagati, ma non ricevono più promemoria per quei conti);
    - le foto caricate nei viaggi condivisi restano nell'album senza il tuo nome (il tag `Caricato da/...` sparisce);
      con la casella **Elimina anche le foto** vanno invece nel cestino di Immich. In quel caso Immich deve
      rispondere: se non risponde non si elimina niente e si riprova più tardi;
    - luoghi, raccolte, liste modello e notifiche si eliminano; si chiudono subito tutte le sessioni, anche il
      controllo in background di promemoria e widget su Android, le notifiche push si spengono e il [calendario in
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

![Luoghi salvati](screens/places_desktop.png#only-light){ .screen }
![Luoghi salvati](screens/dark_places_desktop.png#only-dark){ .screen }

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
- File fino a 10 MB e 2000 luoghi; con tracce molto lunghe può essere troppo complesso: conviene esportare solo i
  luoghi. Serve la connessione.

| Da dove | Come esportare | File |
|---|---|---|
| Google Maps, luoghi con la stella | [Google Takeout](https://takeout.google.com) → deseleziona tutto → **Maps (I tuoi luoghi)** → esporta; nello zip, `Takeout/Maps (I tuoi luoghi)/Luoghi salvati.json` | GeoJSON |
| Google Maps, elenchi ("Da visitare", elenchi creati da te) | Google Takeout → **Salvati** → esporta; nello zip, un CSV per elenco in `Takeout/Salvati/` | CSV |
| Google My Maps | Apri la mappa → menu ⋮ → **Esporta in KML/KMZ** → tutta la mappa | KML o KMZ |
| Organic Maps | **Preferiti** → menu ⋮ dell'elenco → **Esporta file** (o Condividi) | KML o KMZ |
| OsmAnd | **I miei luoghi** → **Preferiti** → menu → **Condividi** o **Esporta** | GPX |

![Anteprima dell'importazione](screens/places_import_desktop.png){ .screen }

### Condividere da altre app

Con l'app Android si usa il menu **Condividi** delle altre app e si sceglie **Travel Planner**:

- un **luogo** da Google Maps, OpenStreetMap o Apple Maps (o un testo con nome e indirizzo): si conferma il punto del
  link, o uno dei risultati trovati su OpenStreetMap con lo stesso nome, e lo si salva tra i propri luoghi e, volendo,
  in una giornata di un viaggio;
- un **PDF**, un'**immagine** o un testo: si sceglie il viaggio e finisce tra i documenti;
- una **carta d'imbarco** `.pkpass`: si apre il foglio descritto in [Dalla carta d'imbarco](#dalla-carta-dimbarco).

Alcuni link di Google Maps contengono solo nome e indirizzo, senza la posizione: in quel caso si sceglie tra i risultati
della ricerca. I link brevi (`maps.app.goo.gl`) li apre il server, non il telefono: Google vede l'indirizzo del server e
nessun dato di chi condivide. Chi installa può spegnerlo con `RESOLVE_SHORT_LINKS=false`
([In produzione](produzione.md)).

Se non hai ancora fatto l'accesso, quello che hai condiviso aspetta e si apre appena entri; uscendo dall'account si
butta. Per i luoghi serve la connessione.

<div class="phones" markdown>
<figure markdown>
![Luogo da un link condiviso](screens/shared_place_mobile.png#only-light){ .screen }
![Luogo da un link condiviso](screens/dark_shared_place_mobile.png#only-dark){ .screen }
<figcaption>Luogo da un link condiviso</figcaption>
</figure>
<figure markdown>
![Scelta del viaggio](screens/incoming_trip_mobile.png){ .screen }
<figcaption>In quale viaggio mettere un documento</figcaption>
</figure>
</div>

## Viaggi e giornate

Le sezioni del viaggio (Programma, Spese, Liste, Proposte, Documenti e, quando servono, Oggi e Foto) stanno in una
barra sotto il titolo. Sul telefono si legge il nome di quella aperta, le altre sono icone: tenendo premuta un'icona
appare il nome.

Un viaggio ha una giornata per ogni data. Cambiando la data d'inizio le giornate si spostano insieme, con tutto
quello che hanno. Accorciando il viaggio si tolgono le ultime: una giornata con tappe non si toglie (prima vanno
spostate o eliminate); se ha diario, titolo o note, o se con lei se ne vanno pernottamenti e spostamenti, l'app dice
prima cosa si elimina e cosa resta senza giornata (spese, documenti, proposte, foto) e chiede di confermare. Il cambio
di date richiede la connessione. Le tappe nascono dai luoghi salvati o da una ricerca, si riordinano
trascinandole e si spostano tra giornate: spese, documenti e proposte collegati a una tappa la seguono. Gli orari si calcolano dall'ora di partenza: durata della visita più
tempo della tratta. L'app segnala:

- le tappe con **orario fisso** (visite prenotate) che non si riescono a rispettare. Un'ora prima delle 5 in fondo alla
  giornata (il concerto delle 00:30 dopo la cena) è quella della notte dopo;
- quelle in cui si arriva **fuori dall'orario di apertura** (formato OpenStreetMap, es. `Tu-Su 09:00-19:00`).

Con i **pernottamenti** la giornata parte dall'alloggio della notte prima e torna a quello della sera; si può
scegliere un altro punto o nessuno. Il primo giorno, senza la notte prima, parte dall'alloggio della sera, tranne se
quel giorno uno spostamento parte da un altro posto (casa, un'altra città): allora la giornata comincia dallo
spostamento.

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

## Spostamenti porta a porta

Uno **spostamento** porta il gruppo da una porta all'altra: dall'alloggio (o da casa) fino all'alloggio della
destinazione, con tutte le tratte in mezzo. Si aggiungono dal menu del viaggio, **Spostamenti**, o con **Aggiungi
spostamento** in fondo a una giornata. Un viaggio può averne quanti ne servono: l'andata, i trasferimenti tra città,
il ritorno, anche diversi tra loro.

**Tratte.** Ogni spostamento è un elenco di tratte, in ordine, di tre tipi:

- **con biglietto**: volo, treno, bus, traghetto. Si indicano luoghi, giorno e ora di partenza e di arrivo come sul
  biglietto e, se servono, compagnia, numero, terminal, prenotazione, posti, bagaglio da stiva, **franchigia
  bagagli** (come testo) e **check-in online** (quante ore prima apre e il link, che deve cominciare con `https://`).
  L'arrivo può essere anche il giorno prima, attraversando la linea del cambio di data verso est;
- **libere**: a piedi, in auto, in taxi, con i mezzi pubblici, in bici, "ci accompagnano". La durata si calcola dal
  percorso (o si scrive a mano); in auto si può dire chi guida. Si può fissare un'ora di partenza;
- **soste**: lasciare o riprendere l'auto al parcheggio (con la navetta per il terminal), ritirare o riconsegnare
  l'auto a noleggio, controlli di sicurezza, ritiro bagagli, altro. Hanno una durata.

**Come ci vai?** Per uno spostamento nuovo l'editor propone tre **modelli rapidi** ("Auto + parcheggio + volo",
"Treno + volo", "Volo + navetta") e una **procedura in tre domande**: con cosa si viaggia (volo, treno, bus, traghetto
o tutto in auto), tra quali aeroporti o stazioni e, se si sanno già, giorno e ora di partenza e di arrivo (orari
locali, come sul biglietto) e numero; come si arriva alla partenza (auto e parcheggio, ci accompagnano,
taxi, mezzi pubblici, a piedi, treno, già lì) e da dove; come si prosegue dall'arrivo (taxi, mezzi, navetta, auto a
noleggio, a piedi, ci vengono a prendere) e fino a dove. Le tratte proposte si completano poi nell'editor: senza
orari il biglietto resta "da completare", con una durata stimata dalla distanza, finché non si scrivono; con gli orari
nasce già completo e lo spostamento va nel giorno della partenza. Partendo dalla propria
Casa le tratte prima del biglietto sono solo proprie (il ritrovo è al biglietto); con il treno né la Casa né l'alloggio si
propongono, perché si parte da una stazione da scegliere. Il telefono ricorda l'ultima scelta e la propone la volta dopo.

Nell'editor dello spostamento le tratte si aggiungono **prima** o **dopo** una tratta, si riordinano trascinandole
e si cambia il tipo. Una tratta nuova propone come luoghi l'arrivo della tratta prima, la partenza di quella dopo,
l'alloggio della notte prima e quello della sera e, per il primo spostamento del viaggio, la propria
[Casa](#casa). I documenti (biglietti, carte d'imbarco) si collegano a una tratta dalla scheda Documenti.

**Orari.** Gli orari dei biglietti sono quelli locali di ciascun luogo: il server ricava il fuso dalla posizione, e un
volo Roma 18:00 → Lisbona 19:35 dura 2 h 35 min (l'app dice "orari locali" quando i fusi cambiano). Il resto si
calcola dai biglietti:

- prima di un biglietto si va **all'indietro**: si deve essere alla partenza con l'**anticipo** (2 ore per un volo,
  3 per un volo intercontinentale oltre 3500 km, 45 minuti per un traghetto, 10 per treno e bus) e le tratte
  libere partono il più tardi possibile per arrivarci. Con OpenTripPlanner i mezzi pubblici si cercano con "arrivo
  entro"; senza servizi di percorso la durata è stimata;
- dopo un biglietto si va **in avanti**: arrivo più il tempo per **uscire** (30 minuti dall'aeroporto, 15 in più con
  il bagaglio da stiva, 20 dal porto), poi le tratte libere;
- tra due biglietti conta la **coincidenza minima** (60 minuti tra voli, 10 tra treni): sotto, l'app avvisa. Avvisa
  anche se dalla tratta prima non si arriva in tempo;
- controlli di sicurezza e ritiro bagagli stanno dentro l'anticipo o l'uscita del biglietto accanto;
- senza biglietti (un viaggio in auto) si parte all'ora fissata o, se manca, quando finiscono le tappe prima nella
  giornata dello spostamento;
- un **ritardo** annunciato su una tratta con biglietto sposta partenza e arrivo, e con loro le tratte collegate.
  Se poi si cambiano gli orari del biglietto (volo riprogrammato) il ritardo di prima si toglie.

**Ritardo.** Dal menu di una tratta con biglietto, **Indica un ritardo** (+15, +30, +60 minuti o un valore a scelta;
negativo se si è in anticipo; **In orario** lo toglie). Il resto dello spostamento e le tappe dopo nella giornata si
spostano, e chi fa la tratta riceve una notifica con la sua ora d'arrivo a destinazione ("IB 1234 in ritardo di 50
min: arrivo a Hotel Prado alle 21:50") al posto di "ha modificato il programma"; un nuovo ritardo sostituisce
l'avviso non ancora letto. È diverso da **Siamo in ritardo** di Oggi, che sposta le tappe della giornata.

**Parcheggi e noleggi.** Lasciare o riprendere l'auto, ritirarla o riconsegnarla a noleggio hanno **tariffa** e
**orari** come testo (es. "12 € al giorno"): il costo non si calcola. Lasciando l'auto si segna **dove l'ho
lasciata**: piano, fila o posto, numero del ticket, indicazioni e le **foto** (sul telefono con la fotocamera, nel
browser scegliendo un file; partono anche senza rete). La sosta per riprendere l'auto rimanda a quella dell'andata,
anche in un altro spostamento (se ce n'è una sola è già scelta), e ne mostra dati e foto; lo stesso per riconsegnare
il noleggio.

**Crea il ritorno.** Nell'editor, **Crea il ritorno** chiede il giorno (di base l'ultimo del viaggio) e crea uno
spostamento con le tratte rovesciate: partenza e arrivo scambiati, la Casa diventa la destinazione, lasciare l'auto
diventa riprenderla, i controlli diventano il ritiro bagagli. Se il ritorno ha un solo biglietto, nello stesso
passo se ne possono scrivere già orari (partenza nel giorno scelto) e numero; altrimenti i biglietti restano da
completare con orari, numero e prenotazione. Chi viaggia e chi guida restano.

**Spesa da una tratta.** Dal menu di un biglietto, un parcheggio, un noleggio o un taxi, **Aggiungi come spesa**
apre una spesa nuova già compilata (descrizione, categoria Trasporti, giornata, chi fa la tratta) e collegata alla
tratta: l'importo si scrive a mano. Nell'editor la tratta mostra la spesa segnata; eliminando lo spostamento la spesa
resta.

Gli anticipi del viaggio si cambiano da **Spostamenti** → **Anticipi** (chi può modificare il viaggio; gli altri li
vedono) e, tratta per tratta, nella tratta stessa.

**Percorsi diversi fino al ritrovo.** Ogni tratta ha chi la fa (nessuno indicato = tutti). Prima del **ritrovo**
ognuno ha le sue tratte: Anna in auto da casa, Bruno in treno; il ritrovo è la prima tratta di tutti, con l'ora
calcolata (o scelta a mano) e le indicazioni ("al banco della compagnia"). Dopo il ritrovo si può anche tornare a
dividersi. Ognuno vede i propri orari: "Uscire alle 15:15".

**Nel programma** lo spostamento è un blocco nella giornata in cui si parte: chiuso mostra percorso e biglietti
("Roma Fiumicino – Lisbona · Volo TP 841 18:00–19:35"), quando uscire, il ritrovo e l'arrivo; aperto mostra tutti i
passi, quelli di chi usa l'app in evidenza. Di base:

- il giorno della partenza il blocco sta **dopo l'ultima tappa**: le tappe finiscono all'origine dello spostamento
  e l'app avvisa se ci si arriva dopo l'ora in cui uscire;
- uno spostamento che parte e arriva lo stesso giorno **prima dell'ora d'inizio** apre la giornata, che comincia
  dalla sua destinazione dopo l'arrivo (l'ora d'inizio scelta resta, se viene dopo);
- uno spostamento che arriva il **giorno dopo** (treno notte) chiude una giornata e apre la successiva.

Il blocco si **trascina** tra le tappe: le tappe prima finiscono all'origine, quelle dopo partono dalla destinazione
dopo l'arrivo, anche in un altro fuso (gli orari delle tappe dopo sono quelli del luogo d'arrivo). Dal menu del
blocco **Rimetti al posto predefinito**. Se partenza e arrivo della giornata sono scelti a mano comanda la scelta.
Con uno spostamento tra le tappe l'ordine non si ottimizza: prima va messo all'inizio o alla fine.

### Dalla carta d'imbarco

Le compagnie danno la carta d'imbarco anche come file `.pkpass`, quello che si aggiunge al Wallet. Da uno spostamento
nuovo con **Da una carta d'imbarco**, dalla scheda Documenti o condividendola da un'altra app, Travel Planner legge
aeroporti, volo, giorno, prenotazione, posto e terminal, e lascia scegliere dove salvarli: uno **spostamento nuovo**, uno
che c'è già, oppure un **biglietto da completare**, proposto da solo quando il numero del volo e il giorno coincidono.

- **Orari.** Molte carte non dicono quando si arriva: l'ora si scrive a mano, altrimenti il biglietto resta da
  completare con la partenza nelle note. A volte l'unica ora scritta è quella dell'**imbarco**: l'app la propone come
  partenza e chiede di controllarla.
- **Biglietti già scritti.** Completando un biglietto si riempiono solo i campi vuoti; quelli diversi cambiano solo con
  **Sostituisci i dati già scritti**. I posti si aggiungono: ognuno può leggere la propria carta.
- **Il file** resta sul dispositivo. Entra tra i documenti del viaggio solo con la sua spunta: contiene il nome del
  passeggero e il codice a barre, e lo vedrebbe tutto il gruppo.
- Treni, bus e traghetti si leggono solo se il file indica la posizione delle stazioni; altrimenti si scelgono a mano.
  Le carte in PDF non si leggono, ma si possono tenere tra i documenti.

![Dalla carta d'imbarco](screens/boarding_pass_desktop.png#only-light){ .screen }
![Dalla carta d'imbarco](screens/dark_boarding_pass_desktop.png#only-dark){ .screen }

### Casa

In **Account** → **Casa** ognuno indica da dove parte (un luogo salvato o una ricerca). La posizione la vedono
solo la persona e il server: negli spostamenti gli altri leggono "Casa di Anna" e "Anna parte da casa alle 13:35",
senza indirizzo, linea sulla mappa, fermate né vie. La Casa si può scegliere solo come propria. In una tratta che
passa dalla Casa di un altro si possono cambiare gli orari, le note e chi viaggia, ma partenza, arrivo e mezzo li
cambia solo chi ci abita: dalla durata, provando altre destinazioni, si ricaverebbe la posizione. Togliendo la Casa le
tratte restano, con la durata scritta a mano o 30 minuti.

Chi esce dal viaggio sparisce anche dagli spostamenti: le tratte che faceva da solo si tolgono, dalle altre si toglie
la persona, e la sua Casa non si usa più.

### Documenti per viaggiare

In **Account** → **Documenti** ognuno segna i propri documenti: tipo (carta d'identità, passaporto, visto,
autorizzazione come ESTA o eTA, patente), paese e scadenza. Il numero non serve e non si salva, e nessun altro li vede.
Nei viaggi (elenco degli Spostamenti e lista Bagagli) l'app avvisa:

- se il viaggio passa da un paese dove la carta d'identità non basta (fuori da Unione europea, SEE, Svizzera,
  microstati e dai paesi dei Balcani che la accettano) e non c'è un passaporto valido fino alla fine del viaggio:
  "Per London Heathrow (Regno Unito) serve il passaporto". I paesi si ricavano dal fuso dei luoghi di spostamenti,
  alloggi e tappe, senza servizi esterni;
- se un documento scade prima della fine del viaggio (o è già scaduto): la patente solo se ci sono tratte in auto o
  un noleggio, visti e autorizzazioni solo per i paesi del viaggio.

Le regole sono indicative: per un viaggio fuori dall'Europa conviene controllare sul sito del ministero.

### In viaggio, passo per passo

In **Oggi** lo spostamento si segue **passo per passo**: ognuno vede i propri passi e li spunta come **fatti** (anche
senza rete). Il primo non fatto è il passo attuale, con **Naviga** (verso la destinazione di una tratta libera, verso
la partenza di biglietti e soste) e, per un biglietto, **Indica un ritardo** (chi può modificare). Prima di
cominciare resta l'indicazione per il punto di partenza. Il **check-in online** compare quando è aperto, con il link e il sito a cui porta;
sotto il biglietto c'è la franchigia bagagli. Lo **stato del ritrovo** dice chi è già arrivato ("Anna: al ritrovo
dalle 15:40") e chi è in arrivo, dai passi spuntati.

Nella giornata in cui l'ora cambia, programma e Oggi mostrano il **fuso orario** rispetto al giorno prima (la prima
giornata rispetto alla Casa): "Fuso orario: −1 h"; da 3 ore in su anche un consiglio per il **jet lag**.

Nella lista **Bagagli** compaiono le franchigie dei biglietti e, con un volo, la proposta "Liquidi in busta
trasparente (max 100 ml ciascuno)" da aggiungere con un tocco.

<div class="phones" markdown>
<figure markdown>
![Passo per passo](screens/today_steps_mobile.png){ .screen }
<figcaption>Oggi: passi fatti, check-in e ritrovo</figcaption>
</figure>
<figure markdown>
![Documenti](screens/travel_document_mobile.png){ .screen }
<figcaption>Un documento per viaggiare</figcaption>
</figure>
</div>

Gli spostamenti compaiono anche in **Oggi** (i propri passi con quando uscire, prenotazioni e indicazioni), nei
**promemoria** sul telefono (per uscire in tempo, solo a chi fa lo spostamento; sui propri passi anche per la navetta
dal parcheggio, l'imbarco del volo 40 minuti prima della partenza e l'apertura del check-in online), nel **widget**
(durante lo spostamento il passo in corso con il suo arrivo),
nel **PDF** (nella giornata e, tratta per tratta, in un elenco con prenotazioni e posti) e nel **calendario** (un
evento porta a porta, da quando uscire a quando si è liberi a destinazione, con le tratte nella descrizione; nel
calendario in abbonamento con il proprio percorso). Cambiando le date del viaggio si spostano con lui; uno che
partirebbe dopo la fine del viaggio viene tolto. Copiando il viaggio restano le tratte di tutti, senza
prenotazioni, posti, guidatore né Case. Senza rete si cambiano i dettagli delle tratte (compagnia, numero,
prenotazione, posti, terminal, note, tariffa, orari, dove è rimasta l'auto e la sosta dell'andata) e titolo, note e
indicazioni del ritrovo; le foto dell'auto e le spese entrano in coda; tipi, luoghi, orari, durate, anticipi,
chi viaggia, aggiunte ed eliminazioni richiedono la connessione.

<div class="phones" markdown>
<figure markdown>
![Arrivo in treno](screens/trip_day_journey_arrival_mobile.png){ .screen }
<figcaption>Il treno apre la giornata, che comincia dall'hotel</figcaption>
</figure>
<figure markdown>
![Partenza in aereo](screens/trip_day_journey_departure_mobile.png){ .screen }
<figcaption>Il volo dopo le tappe, con l'avviso se finiscono tardi</figcaption>
</figure>
<figure markdown>
![Spostamenti](screens/journeys_mobile.png){ .screen }
<figcaption>Spostamenti del viaggio</figcaption>
</figure>
<figure markdown>
![Editor dello spostamento](screens/journey_editor_mobile.png){ .screen }
<figcaption>Tratte e ritrovo</figcaption>
</figure>
<figure markdown>
![Tratta](screens/journey_leg_mobile.png){ .screen }
<figcaption>Una tratta con biglietto</figcaption>
</figure>
<figure markdown>
![Procedura](screens/journey_wizard_mobile.png){ .screen }
<figcaption>Nuovo spostamento in tre domande</figcaption>
</figure>
<figure markdown>
![Ritiro dell'auto](screens/journey_leg_pickup_mobile.png){ .screen }
<figcaption>Riprendendo l'auto: dove la si è lasciata</figcaption>
</figure>
<figure markdown>
![Oggi con un volo](screens/today_journey_mobile.png){ .screen }
<figcaption>Lo spostamento di oggi</figcaption>
</figure>
</div>

## In viaggio

Nei giorni del viaggio (secondo l'ora dei luoghi in cui siete, non quella del telefono) la schermata del viaggio si apre
sulla scheda **Oggi**, e nell'elenco dei viaggi quello in corso è segnato **In corso**. "Adesso" è l'ora del luogo
in cui si è quel giorno (dopo un volo per Lisbona, quella di Lisbona). La scheda mostra:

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
![In viaggio](screens/today_mobile.png#only-light){ .screen }
![In viaggio](screens/dark_today_mobile.png#only-dark){ .screen }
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
![Qui vicino](screens/nearby_mobile.png#only-light){ .screen }
![Qui vicino](screens/dark_nearby_mobile.png#only-dark){ .screen }
<figcaption>Ristoranti intorno al Colosseo alle 9:30</figcaption>
</figure>
</div>

### Widget sulla schermata principale

Su Android il widget **Travel Planner** mostra la stessa cosa della scheda Oggi senza aprire l'app: durante il
viaggio la prossima tappa con l'ora in cui partire e la tratta (o la tappa in cui siete e la successiva), gli
spostamenti del giorno con l'ora in cui essere alla partenza e, durante lo spostamento, l'ora d'arrivo; fuori dalle
date del viaggio il prossimo viaggio con i giorni che mancano. Il ritardo del gruppo sposta anche gli orari del
widget. Toccandolo si apre il viaggio. Se due viaggi si sovrappongono conta quello con qualcosa in programma oggi.

Si aggiunge tenendo premuto sulla schermata principale → **Widget** → **Travel Planner**. Di base occupa 4×2
celle; si può restringere fino a una sola riga (2×1), dove restano viaggio, tappa e ora. I testi sono nella
lingua dell'app, i colori seguono il tema chiaro o scuro del telefono.

Il widget si aggiorna quando si esce dall'app, quando un altro partecipante cambia il viaggio mentre l'app è
aperta e, con l'app chiusa, con il controllo periodico dei promemoria (ogni 15 minuti o più, vedi
[Notifiche sul telefono](#notifiche-sul-telefono)), che con un widget resta attivo anche con i promemoria spenti.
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
  Tutti possono scrivere e leggere; ognuno modifica o elimina solo le proprie voci (al massimo 50 al giorno a testa).
  Le voci di chi è uscito dal viaggio restano, e il proprietario può eliminarle.

Spunte, voti e diario funzionano anche senza rete e compaiono subito agli altri. Copiando un viaggio o una giornata
non vengono copiati. Nel PDF del programma le tappe riportano "Ci siamo stati" e la media dei voti.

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
pernottamenti e spostamenti (le tratte di tutti, senza prenotazioni, posti, guidatore e Case, che sono di quel viaggio), a partire da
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

Una tratta oltre 30 km a piedi o 150 km in bici (per esempio tra tappe in città diverse) è segnata in rosso, nella
tratta e nell'intestazione della giornata: conviene cambiare mezzo o aggiungere uno spostamento tra le due città.

![Tratta a piedi troppo lunga](screens/trip_day_too_far_leg_mobile.png){ .screen }

Se l'installazione dichiara le sue [zone coperte](mappe-e-percorsi.md#zone-coperte) e un viaggio ne esce, sopra
il programma compare un avviso con i luoghi fuori zona: lì i tempi sono stimati e la mappa è meno dettagliata.

![Avviso per i luoghi fuori dalle zone coperte](screens/trip_day_outside_desktop.png){ .screen }

## Ottimizzazione dell'ordine

"Ottimizza l'ordine" propone l'ordine di visita che riduce gli spostamenti, rispettando l'ora del treno o del volo con cui finisce la giornata, orari fissi, orari di
apertura e punti di partenza e arrivo. Mostra il confronto con l'ordine attuale e cambia il viaggio solo se si
applica.

![Proposta di un nuovo ordine](screens/optimize_hotel_desktop.png){ .screen }

## Insieme, in tempo reale

I partecipanti hanno un ruolo: proprietario, può modificare, può vedere (cosa può fare ciascuno in
[Ruoli e visibilità](ruoli.md)). Chi ha il viaggio aperto vede subito le
modifiche degli altri e dove si trovano (anello giallo, iniziali accanto alla giornata). Se due persone cambiano
la stessa tappa, la seconda viene avvisata e vede i dati aggiornati prima di salvare di nuovo.

![Altri partecipanti collegati](screens/trip_live_desktop.png){ .screen }

### Cronologia e tappe eliminate

Dal menu del viaggio, **Cronologia** mostra a tutti i partecipanti chi ha cambiato che cosa e quando, dalla modifica
più recente: dati del viaggio, giornate, tappe, pernottamenti, spostamenti, spese, budget, documenti, liste, proposte e
partecipanti. Dice *che cosa* è cambiato, non i valori di prima e di dopo; il nome è quello di adesso, e di una spesa
eliminata resta solo "Spesa eliminata". Non ci sono le cose personali: diario, voti, spunte, promemoria. Le modifiche
restano nella cronologia per un anno.

Una tappa eliminata per sbaglio si riprende in due modi:

- subito, con **Annulla** nel messaggio che appare dopo l'eliminazione;
- entro **30 giorni** da **Cronologia → Tappe eliminate**, con **Recupera**, se si può modificare il viaggio.

La tappa torna nella sua giornata, al posto di prima se possibile, con note, orari, voti e i collegamenti a spese,
documenti, proposte e foto che nel frattempo non sono stati eliminati o collegati ad altro. Se la giornata non c'è più
si sceglie in quale metterla. Si recuperano solo le tappe, e serve la connessione: senza rete si vede l'ultima cronologia
letta, e un'eliminazione ancora in coda si toglie con **Rinuncia** (vedi [Senza rete](#senza-rete)).

<div class="phones" markdown>
<figure markdown>
![Cronologia](screens/history_mobile.png#only-light){ .screen }
![Cronologia](screens/dark_history_mobile.png#only-dark){ .screen }
<figcaption>Chi ha cambiato che cosa</figcaption>
</figure>
<figure markdown>
![Tappe eliminate](screens/history_deleted_mobile.png#only-light){ .screen }
![Tappe eliminate](screens/dark_history_deleted_mobile.png#only-dark){ .screen }
<figcaption>Tappe che si possono recuperare</figcaption>
</figure>
</div>

## Notifiche

La voce **Notifiche** della navigazione, con il numero delle non lette, raccoglie quello che fanno gli altri:

- modifiche al programma di un viaggio a cui partecipi (una sola notifica per persona, che conta le modifiche
  finché non la leggi);
- spese nuove, modificate o eliminate che ti riguardano (le hai pagate o le dividi; la notifica apre le Spese).
  Arrivano anche dopo essere usciti dal viaggio, finché una spesa ti cita: i tuoi conti possono cambiare;
- documenti caricati (la notifica apre i Documenti);
- voci delle liste che ti affidano (la notifica apre le Liste);
- proposte nuove e proposte chiuse, con l'opzione scelta (la notifica apre le Proposte);
- voci nuove del diario (una sola notifica per persona, che conta le voci finché non la leggi; apre il programma).
  Voti e "ci siamo stati" non generano notifiche;
- spese che arrivano al 90% del budget previsto o superano il budget intero (una volta per soglia, apre le Spese);
- conti ancora aperti a viaggio finito, finché non tornano (vedi [Promemoria dei conti](#promemoria-dei-conti));
- ritardo di una tratta che fai, con la tua ora d'arrivo (una per tratta, aggiornata finché non la leggi; apre il
  programma; vedi [Spostamenti porta a porta](#spostamenti-porta-a-porta));
- pioggia prevista sulle tappe all'aperto, la sera prima o la mattina (una volta per giornata, apre la giornata;
  vedi [Avviso pioggia](#avviso-pioggia));
- quando ti aggiungono a un viaggio, cambiano il tuo ruolo o ti tolgono, e quando un viaggio viene eliminato.

Toccando una notifica si apre il viaggio; aprendo un viaggio le sue notifiche diventano lette. Le notifiche
restano 90 giorni. Niente email. Il numero si aggiorna subito mentre hai un viaggio aperto, altrimenti entro un
minuto.

![Notifiche](screens/notifications_mobile.png#only-light){ .screen }
![Notifiche](screens/dark_notifications_mobile.png#only-dark){ .screen }

### Notifiche sul telefono

In **Account → Notifiche sul telefono** (nell'app per Android) si possono accendere due cose, ognuna per conto suo:

- **Notifiche del gruppo**: le stesse notifiche qui sopra arrivano anche come notifiche del telefono, appena
  succede qualcosa, anche con l'app chiusa, raggruppate per viaggio. Con l'app aperta davanti a te non compaiono
  (sono già nell'elenco); quelle del programma che si aggiornano sostituiscono la precedente. Riaprendo l'app
  spariscono dalla tendina e restano nella voce Notifiche. Servono i servizi Google del telefono e un server
  configurato ([Notifiche push](notifiche-push.md)); altrimenti l'interruttore resta spento.
- **Promemoria di tappe e spostamenti**: un avviso prima della partenza di ogni giornata con tappe e prima di
  partire per ogni tappa a orario fisso (contando la tratta), e prima dell'ora in cui uscire per uno
  [spostamento](#spostamenti-porta-a-porta) con biglietti o un'ora fissa che si fa (il primo passo del proprio percorso),
  con 15, 30 o 60 minuti di anticipo; durante lo spostamento anche navetta, imbarco e apertura del check-in. Gli orari sono quelli
  del luogo in cui si è quel giorno (dopo un volo per Lisbona, l'ora di Lisbona), anche se il telefono è ancora
  sull'ora di casa e nei giorni del cambio dell'ora. Si preparano per i 7 giorni successivi e si aggiornano quando
  il programma cambia (anche per il ritardo indicato prima della partenza), a ogni apertura dell'app e dopo il
  riavvio del telefono.

Nel browser, in **Account → Notifiche nel browser**, ci sono solo le notifiche del gruppo: arrivano anche con la
scheda chiusa, finché il browser è aperto. Al primo tocco il browser chiede il permesso; se lo si nega, l'app spiega
che si ridà dalle impostazioni del sito.

Toccando una notifica si apre il viaggio, già sulla scheda giusta (Spese, Liste, Proposte, Documenti; le
modifiche al programma aprono il programma); un promemoria apre la scheda Oggi.
Le notifiche sono nella lingua dell'app e i canali (*Notifiche del gruppo*, *Promemoria di tappe e spostamenti*) si possono
regolare anche dalle impostazioni di Android. Al primo uso l'app chiede il permesso per le notifiche; per i
promemoria all'ora precisa Android 14 e successivi chiedono un secondo permesso (**Sveglie e promemoria**):
senza, arrivano con qualche minuto di tolleranza. Uscendo dall'account le notifiche si spengono, sul telefono e
nel browser.

Le notifiche del gruppo passano da Google (Firebase Cloud Messaging) o dal servizio push del browser **cifrate**:
chi le trasporta non vede né il viaggio né il testo ([Notifiche push](notifiche-push.md)).

## Senza rete

L'app conserva sul dispositivo i viaggi aperti e quelli in programma. Senza rete:

- viaggi, luoghi e tratte già calcolate restano consultabili;
- i dettagli di tappe, giornate, spostamenti e tratte, il ritardo del gruppo, spese e budget si modificano e partono al
  ritorno della rete; i conflitti con le modifiche degli altri vengono elencati. Se la stessa cosa l'hai cambiata anche
  dal web o da un altro dispositivo, resta la modifica fatta per ultima, e l'app avvisa di quella scartata;
- liste (anche da una [lista modello](#liste-modello) già aperta una volta), proposte e voti, "ci siamo stati",
  voti alle tappe e voci del diario si aggiungono e si cambiano anche offline;
- le foto scelte restano in coda sul telefono e si caricano al ritorno della rete;
- su Android la **mappa offline** del viaggio (vie intorno a tappe e alloggi) si scarica dal menu del viaggio;
- la foto di uno scontrino resta sul telefono e si allega alla spesa al ritorno della rete.

Se il server di casa si riavvia o si sta aggiornando, l'app si comporta come senza rete: si continua con i dati sul
dispositivo e le modifiche restano in coda finché il server non torna. Toccando la barra della coda si vede che cosa
aspetta e perché; una modifica che non riesce a partire si può scartare con **Rinuncia**.

Uscendo dall'account si cancellano viaggi e mappe salvati sul dispositivo, con le modifiche o foto ancora da inviare:
l'app chiede prima conferma. Se invece la **sessione scade** da sola, quello che aspettava resta sul telefono, nascosto
a chi entra con un altro account, e parte quando rientri tu.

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
![Modifica di una lista modello](screens/template_editor_mobile.png#only-light){ .screen }
![Modifica di una lista modello](screens/dark_template_editor_mobile.png#only-dark){ .screen }

## Proposte e voti

Quando il gruppo deve decidere (dove cenare, cosa vedere la domenica, a che ora partire) qualcuno apre una
**proposta** nella sezione **Proposte** del viaggio: una domanda, almeno due opzioni e, se serve, la giornata a
cui si riferisce, un giorno entro cui votare e la possibilità di votare più opzioni. Un'opzione è un testo libero
oppure un **luogo**, scelto tra i propri o cercato, con una nota facoltativa (es. "prenotare una settimana prima").

Ognuno vota toccando un'opzione e cambia idea quando vuole; sotto ogni opzione si vedono i voti e chi li ha dati.
Finché la proposta è aperta chiunque può aggiungere un'opzione. Nel programma, la giornata con proposte aperte
mostra un avviso che porta a votare; nella sezione il numero accanto al nome (sul telefono, sull'icona) dice
quante sono aperte.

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
pagamenti che pareggiano i conti, anche offline.

**Cambio proposto.** Scegliendo una valuta diversa da quella del viaggio, il cambio si compila da solo con quello
di riferimento della **Banca Centrale Europea** per la data della spesa (la giornata scelta, altrimenti il giorno
in cui è stata segnata o oggi; per sabati e festivi l'ultimo giorno lavorativo prima), con sotto "Cambio BCE del 9 apr:
pari a 26,49 €". Si può correggere: un cambio scritto a mano non viene più toccato, e quello salvato con la spesa
non cambia anche se la BCE lo aggiorna. Cambiando valuta o giornata il suggerimento si aggiorna. Senza rete si usa
l'ultimo cambio ricevuto per la stessa coppia di valute, segnalato come tale; se non c'è, il cambio si scrive a
mano. La BCE pubblica circa 30 valute (dollaro, sterlina, franco svizzero, yen, corone, zloty, fiorino…): per le
altre il cambio resta da scrivere. Chi installa può spegnere i suggerimenti (`EXCHANGE_RATES_ENABLED=false`).
Il cambio tiene tutte le cifre che servono anche per le valute "piccole" (1 rupia indonesiana = 0,000058399446 €),
con fino a 12 decimali. La valuta del viaggio non cambia più una volta che ci sono spese o un budget (l'API
rifiuta il cambio): le cifre già scritte non si riconvertono.

Una spesa si divide in tre modi, scelti sotto *Divisa tra*:

- **Parti uguali**: la stessa cifra per ognuno (predefinito).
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
anche offline; quando le spese arrivano al 90% o superano il budget intero, anche perché il budget è stato abbassato,
gli altri ricevono una notifica, una volta per soglia (di nuovo se poi si cambia il budget). Copiando il
viaggio il budget resta.

![Budget previsto](screens/budget_plan_mobile.png){ .screen }

Quando qualcuno restituisce i soldi, il pagamento si **segna come pagato** (uno alla volta o *Segna tutti*): diventa
un rimborso che conta nei saldi ma non nel totale speso, compare tra i *Rimborsi segnati* e si può annullare.
Per ogni persona i conti mostrano quanto ha pagato, la sua quota delle spese e, a parte, i rimborsi dati o
ricevuti: la somma delle quote resta il totale speso.
Se due persone segnano insieme lo stesso pagamento (chi paga e chi riceve) vale il primo: al secondo l'app dice di
controllare i conti aggiornati.
Quando nessuno deve più niente il riepilogo mostra **Conti chiusi**. Chi riceve o fa il rimborso riceve una notifica.
Chi esce dal viaggio (o elimina l'account) resta nei conti, segnato come ex partecipante, e i rimborsi con lui si
possono ancora segnare come pagati, anche offline.

### Promemoria dei conti

A viaggio finito, chi deve ancora dare o ricevere soldi riceve un **promemoria**: il giorno dopo l'ultima giornata e
poi ogni 7 giorni, tra le 10 e le 20 (ora del viaggio), finché i suoi conti non tornano. Dice chi deve a chi, come
la scheda Spese ("devi 30,00 € a Bea", "2 persone ti devono 60,00 €") e la notifica apre le Spese. Ognuno sceglie
per sé, viaggio per viaggio, sotto *Per pareggiare*: **ogni 3, 7 o 14 giorni** oppure **mai** (anche offline). La
scelta non cambia niente per gli altri. I rimborsi con chi non partecipa più al viaggio restano nella scheda Spese
ma non fanno arrivare promemoria. I promemoria arrivano nell'elenco delle notifiche e, se sono accese, sul
telefono.

![Promemoria dei conti](screens/budget_reminders_mobile.png){ .screen }
Biglietti e prenotazioni (PDF, immagini, testo, carte d'imbarco `.pkpass`, fino a 20 MB) si caricano e si collegano a giornate, tappe,
pernottamenti o spese.

### Foto degli scontrini

Nell'app Android il pulsante **Scontrino** (in Spese) scatta la foto di uno scontrino e apre la nuova spesa, in
cui si scrivono descrizione e importo; chi paga è chi scatta, divisa tra tutti, nella giornata di oggi se fa parte
del viaggio. Salvando, la foto si allega alla spesa (si può anche non allegarla) e va nella cartella `Receipt/` del
viaggio. Il testo dello scontrino non viene letto: la foto arriva solo al tuo server. Senza rete la spesa e la foto
restano sul telefono e partono al ritorno della connessione. Sul web lo scontrino si allega come documento collegato
alla spesa.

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
<figcaption>Spesa con la foto dello scontrino</figcaption>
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
  ogni spostamento (porta a porta, con le tratte nella descrizione); si importa in Google Calendar, Outlook o Apple Calendar. Gli orari delle tappe sono quelli del
  luogo in cui si è quel giorno, come nell'app (dopo un volo per Lisbona, l'ora di Lisbona), quelli degli
  spostamenti l'ora esatta di partenza e arrivo; il calendario li mostra nel fuso del dispositivo.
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
tuo account, con il nome del viaggio nella descrizione. Degli spostamenti ci sono solo quelli di cui fai almeno una
tratta, con le tue tratte.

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

![Calendario in abbonamento](screens/calendar_feed_mobile.png#only-light){ .screen }
![Calendario in abbonamento](screens/dark_calendar_feed_mobile.png#only-dark){ .screen }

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

Anche il widget Android segue il tema del dispositivo; il PDF esportato resta chiaro, pensato per la stampa.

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
