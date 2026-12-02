# Collaudi da fare insieme

Prove sul campo di tutto quello che i test automatici non coprono: installazione vera, email vere, telefoni veri,
due persone sullo stesso viaggio, rete che va e viene. I test automatici (`dotnet test backend`, `flutter test`)
restano il primo controllo; qui si verifica che l'insieme funzioni per chi lo usa.

**Come si usa.** Ogni prova ha un codice, i passi e il risultato atteso. Si segna l'esito nella casella
(`[x]` riuscita, `[!]` problema) con una nota e la data; i problemi diventano correzioni con il codice della prova
nel messaggio di commit (es. `fix C-31: ...`). Le prove con 👥 richiedono due persone o due dispositivi.

**Ordine consigliato.** Le sezioni 1–2 preparano tutto il resto; poi 3–13 nell'ordine, 14–16 alla fine.

---

## 1. Installazione sulla VPS

Prerequisiti: VPS con Docker e homelab-edge installato accanto a Travel Planner (dominio con record A/AAAA, anche
`auth.` e `utenti.`, porta 443 aperta, SMTP con SPF e DKIM: sua guida). Riferimento:
[docs/produzione.md](docs/produzione.md), [docs/accesso.md](docs/accesso.md).

- [ ] **C-01 Prima installazione.** `infra/.env.production` da `.env.production.example` (segreti generati con
  `openssl rand -base64 48`), `kit/setup.sh` e `database/database.py setup` in homelab-edge, poi
  `infra/scripts/deploy.sh`.
  Atteso: lo script termina con `/health/ready` raggiungibile; certificati HTTPS validi sul dominio, su `auth.` e
  su `utenti.`.
- [ ] **C-02 Configurazione sbagliata.** Lasciare un segreto di sviluppo, o togliere il file del segreto del client
  (`HOMELAB_EDGE_DIR` verso una cartella sbagliata), e riavviare l'API.
  Atteso: l'API non parte e nei log c'è il motivo in chiaro. Poi ripristinare.
- [ ] **C-03 Controlli di salute.** Aprire `/health/live`, `/health/ready`, `/health`.
  Atteso: `Healthy`; `/health` `Degraded` se i servizi di percorso sono spenti, non un errore.
- [ ] **C-04 Immagini da GHCR.** Pacchetti `travel-planner-api`, `-web`, `-photon` pubblici (o `docker login
  ghcr.io` sulla VPS). Atteso: `deploy.sh` scarica le immagini senza compilare; amd64 o arm64 secondo la VPS.
- [ ] **C-05 Servizi facoltativi.** `deploy.sh --routing --geocoding` con `REGIONS=torino`, dopo
  `build-region.sh torino` e `build-geocoding.sh`. Atteso: `/health` tutto `Healthy`; RAM e disco annotati
  (`docker stats`, `du -sh infra/data/*`) per confrontarli con le stime della documentazione.
- [ ] **C-06 Spegnere i servizi di percorso.** Fermare Valhalla e OTP. Atteso: l'app continua a funzionare, le
  tratte sono stimate e l'app lo dice; riaccesi, le tratte tornano reali.

## 2. App Android

Riferimento: [docs/android.md](docs/android.md).

- [ ] **C-07 Build firmata.** `key.properties` con la chiave di rilascio, poi
  `flutter build apk --release --split-per-abi --dart-define=API_BASE_URL=https://<dominio>`.
  Atteso: APK arm64 intorno a 22 MB, installabile da file sul telefono.
- [ ] **C-08 Aggiornamento dell'APK.** Installare una build successiva sopra la precedente.
  Atteso: si aggiorna senza disinstallare; sessione e viaggi salvati restano.

## 3. Accesso e utenti

Riferimento: [docs/accesso.md](docs/accesso.md). Le prove di dettaglio su Authelia sono nella sezione 38.

- [ ] **C-10 Primo amministratore.** Entrare con l'utente `FIRST_ADMIN_USER` creato da `kit/setup.sh` di homelab-edge (se la
  password non è stata data, prima *Reimposta la password?*: email entro un minuto, non in spam), poi registrare la
  passkey con il codice via email. Atteso: accesso riuscito e pagina **Utenti** visibile.
- [ ] **C-11 Nuovo utente.** In lldap (**Utenti** → **Gestisci utenti**) creare l'altra persona con email, nel
  gruppo `travel-planner`. 👥 Atteso: imposta la password con *Reimposta la password?*, registra la passkey, entra,
  compare nella pagina **Utenti** e si può aggiungere ai viaggi.
- [ ] **C-12 Senza gruppo e password sbagliata.** Una persona in lldap fuori dal gruppo, poi una password sbagliata.
  Atteso: senza gruppo "non è abilitato a Travel Planner"; con la password sbagliata si resta sulla pagina di
  Authelia, che dopo 5 tentativi blocca per 15 minuti.
- [ ] **C-13 Sessione.** Chiudere e riaprire browser e app dopo un giorno. Atteso: si resta dentro (cookie
  HttpOnly sul web, archivio sicuro su Android). Uscita dall'account: i dati salvati sul telefono spariscono.

## 4. Luoghi e collezioni

- [ ] **C-20 Ricerca self-hosted.** Cercare "Mole Antonelliana", un ristorante di Torino, un indirizzo.
  Atteso: risultati rapidi e pertinenti, con orari, sito e telefono quando OpenStreetMap li ha.
- [!] **C-21 Riserva.** Cercare un luogo fuori dal dump (es. "Tour Eiffel"). Atteso: risultati dall'istanza di
  riserva. Annotare i casi in cui l'istanza locale risponde con risultati poco pertinenti al posto della riserva
  (limite noto).
- [ ] **C-22 Collezioni e tag.** Creare due collezioni, assegnare tag, filtrare. Atteso: i luoghi sono solo
  dell'utente che li ha salvati.
- [x] **C-23 Lingua dei nomi.** Con l'app in inglese cercare "Turin". Atteso: nomi in inglese dove esistono.

## 5. Viaggi, giornate, pernottamenti

- [x] **C-30 Viaggio a Torino.** Creare un viaggio di 3 giorni. Atteso: una giornata per data.
- [ ] **C-31 Tappe.** Aggiungerle da luoghi salvati e da ricerca, riordinare trascinando (anche dal telefono),
  spostarne una in un'altra giornata. Atteso: orari ricalcolati a cascata.
- [x] **C-32 Avvisi.** Una tappa con orario fisso irraggiungibile e una fuori orario di apertura.
  Atteso: entrambe segnalate.
- [x] **C-33 Pernottamenti.** Aggiungere un alloggio per due notti. Atteso: le giornate partono e tornano
  all'alloggio; si può scegliere un altro punto.
- [!] **C-34 Zone coperte.** Aggiungere una tappa fuori da Torino (es. Milano). Atteso: avviso sopra il programma
  con il nome del luogo; si può nascondere.

## 6. Tratte

- [ ] **C-40 A piedi, bici, auto.** Su tappe a Torino. Atteso: percorsi sulle strade, tempi credibili confrontati
  con un'app di navigazione.
- [ ] **C-41 Strade scelte.** Toccare la mappa per far passare un percorso da una via. Atteso: il percorso cambia
  e resta salvato.
- [x] **C-42 Mezzi pubblici GTT.** Tratta con metro o tram in un giorno feriale. Atteso: linee, fermate, cambi e
  orari coerenti con l'orario GTT; alternative selezionabili.
- [x] **C-43 Mezzo predefinito.** Cambiare il mezzo della giornata. Atteso: le tratte senza scelta propria si
  ricalcolano.

## 7. Ottimizzazione

- [x] **C-50 Ordine migliore.** 6–8 tappe sparse, una con orario fisso. "Ottimizza l'ordine".
  Atteso: proposta con il confronto e il tempo risparmiato; orario fisso rispettato; nulla cambia finché non
  si applica.
- [x] **C-51 Con i mezzi pubblici.** Stessa prova con la giornata in mezzi pubblici. Atteso: risposta in pochi
  secondi, proposta sensata.

## 8. Insieme, in tempo reale 👥

- [ ] **C-60 Modifiche dal vivo.** Stesso viaggio aperto su web e telefono da due persone. Atteso: tappe,
  riordini e spese dell'uno compaiono subito all'altro; presenza visibile (anello e iniziali sulla giornata).
- [ ] **C-61 Conflitto.** Modificare la stessa tappa insieme. Atteso: chi salva per secondo viene avvisato e vede
  i dati aggiornati.
- [x] **C-62 Ruoli.** Dare all'altra persona "può vedere". Atteso: niente pulsanti di modifica, nemmeno per spese
  e documenti; tornando "può modificare" ricompaiono.

## 9. Senza rete (Android)

- [x] **C-70 Consultazione.** Aprire il viaggio, attivare la modalità aereo, chiudere e riaprire l'app.
  Atteso: barra offline, viaggio, luoghi e tratte consultabili.
- [ ] **C-71 Modifiche in coda.** Offline: cambiare una tappa, aggiungere una spesa. Riattivare la rete.
  Atteso: le modifiche partono da sole, messaggio di invio.
- [ ] **C-72 Conflitto offline.** 👥 Mentre il telefono è offline, l'altra persona modifica la stessa tappa.
  Atteso: al ritorno della rete la modifica rifiutata viene elencata con il motivo.
- [ ] **C-73 Mappa offline.** Scaricare la mappa del viaggio dal menu, poi modalità aereo. Atteso: vie leggibili
  intorno a tappe e alloggi; dimensione e data mostrate.

## 10. Spese e documenti

- [!] **C-80 Conti.** 4–5 spese con pagatori e divisioni diverse, una in CHF con cambio. 👥 Atteso: saldi e
  pagamenti per pareggiare corretti fatti a mano; uguali sui due dispositivi.
- [ ] **C-81 Tricount.** Collegare il link del tricount del gruppo. Atteso: si apre dal pulsante.
- [ ] **C-82 Documenti.** Caricare un PDF e una foto collegati a tappa e spesa; aprirli dal telefono e dal web.
  Atteso: link temporaneo funzionante; file oltre 20 MB fermato prima del caricamento.

## 11. Spese dagli scontrini (Android)

Raccogliere scontrini veri: ristorante, bar, museo, supermercato, carburante, uno estero, uno sbiadito o
stropicciato. Per ogni lettura sbagliata: icona **Copia il testo letto** e incollare il testo nella sessione,
diventa un caso di test in `app/test/fixtures/receipts/`.

- [ ] **C-90 Primo avvio.** Appena installata l'app, pulsante **Scontrino**. Atteso: lo scanner si apre (il
  modello di Play services può richiedere qualche istante la prima volta).
- [ ] **C-91 Scontrino italiano pulito.** Atteso: nome, totale, data → giornata, categoria corretti; nota "Letto
  dallo scontrino" sotto i campi; divisa tra tutti, pagata da chi scatta.
- [ ] **C-92 Campione completo.** Tutti gli scontrini raccolti. Annotare per ciascuno: totale giusto?
  esercizio giusto? data? categoria? Atteso minimo: totale giusto sugli scontrini italiani leggibili.
- [ ] **C-93 Campi incerti.** Uno scontrino senza "TOTALE" o con ragione sociale. Atteso: campo segnato "da
  controllare".
- [ ] **C-94 Foto allegata.** Salvare con e senza "Allega la foto". Atteso: la foto compare tra i documenti
  collegata alla spesa solo nel primo caso.
- [ ] **C-95 Offline.** Modalità aereo, scontrino, salvare; riattivare la rete. Atteso: spesa e poi foto arrivano
  sul server, collegate.
- [ ] **C-96 Annullare.** Aprire lo scanner e tornare indietro. Atteso: nessun errore, nessuna spesa.
- [ ] **C-97 Senza Play services** (se c'è un telefono così). Atteso: si scatta con la fotocamera normale, la
  foto si allega, importo da scrivere.

## 12. Lingue

- [!] **C-100 Inglese.** Telefono in inglese (o scelta fissa dall'account). Atteso: app, importi `1,234.50`,
  date, messaggi del server ed email del codice in inglese.
- [ ] **C-101 Altra lingua del dispositivo** (es. tedesco). Atteso: app in inglese.

## 13. Web

- [ ] **C-110 Browser.** Chrome, Firefox e Safari (iPhone) per le funzioni principali.
  Atteso: impaginazione corretta su desktop e mobile; nessun pulsante Scontrino.

## 14. Aggiornamenti automatici

- [ ] **C-120 Watchtower.** Con `IMAGE_TAG=latest`, pubblicare una modifica su `main` (la pipeline `images` deve
  passare) e attendere le 4:00 (o, per non aspettare, impostare `UPDATES_SCHEDULE` di homelab-edge a pochi minuti
  dopo e riavviare il suo `watchtower`).
  Atteso: API e web aggiornati, database intatto, immagini vecchie eliminate.
- [ ] **C-121 Versione fissa.** `IMAGE_TAG=1.0.0` dopo un tag `v1.0.0`. Atteso: Watchtower non aggiorna più.

## 15. Backup e ripristino

- [ ] **C-130 Backup notturno.** Il mattino dopo: `db-*.dump` e `attachments-*.tar.gz` in `BACKUP_DIR`.
- [ ] **C-131 Ripristino.** Backup immediato, poi una modifica di prova, poi `infra/scripts/restore.sh` con i file.
  Atteso: dati e allegati tornano al momento del backup; l'API riparte da sola.
- [ ] **C-132 Copia esterna.** Copia fuori dal server di homelab-edge attiva (offsite). Atteso: un `db-*.dump` di
  `infra/backups` si recupera dalla copia (`restic restore`, sua guida).

## 16. Pipeline e documentazione

- [ ] **C-140 CI sui rami.** Push di un ramo con una modifica all'app e al backend. Atteso: workflow `app` e
  `backend` verdi.
- [ ] **C-141 Sito.** <https://denisferrero.github.io/Travel-planner/> aggiornato dopo un push su `main`;
  screenshot presenti.

## 17. Esportazione

- [ ] **C-150 PDF.** Dal menu del viaggio, Esporta → Programma in PDF, dal web e dal telefono. Atteso: si apre o si
  scarica `nome-viaggio.pdf`; giornate, orari, tratte e pernottamenti come nell'app; accenti e simboli corretti.
- [ ] **C-151 Calendario.** Importare il `.ics` in Google Calendar (e, se c'è, in Outlook o sul calendario del
  telefono). Atteso: eventi negli orari giusti del fuso del viaggio, pernottamenti come eventi di più giorni,
  luogo e note presenti.
- [ ] **C-152 GPX.** Aprire il `.gpx` in OsmAnd o Organic Maps. Atteso: punti delle tappe e tracce per giornata
  che seguono le strade (o in linea retta dove la tratta è stimata).
- [x] **C-153 Inglese.** Con l'app in inglese esportare il PDF. Atteso: testi e date in inglese.
- [ ] **C-154 Link scaduto.** Copiare il link aperto e riaprirlo dopo 15 minuti. Atteso: accesso negato.
- [ ] **C-155 Liste e budget nel PDF.** Viaggio con voci da fare (una affidata con scadenza, una fatta), bagagli
  "per ognuno" e un budget per categorie con una categoria sforata. Atteso: dopo i pernottamenti "Da fare",
  "Bagagli" e "Budget previsto"; caselle vuote o spuntate e barrate, "per ognuno (1/3)", "sforato di …" in ocra.

## 18. Notifiche 👥

- [ ] **C-160 Modifiche al programma.** A aggiunge e sposta tappe mentre B ha l'app aperta sui Viaggi.
  Atteso: entro un minuto B vede il numero sulla voce Notifiche e una sola notifica "ha fatto N modifiche".
- [ ] **C-161 Subito con un viaggio aperto.** B tiene aperto un viaggio qualsiasi; A aggiunge una spesa divisa
  con B. Atteso: il numero di B si aggiorna in pochi secondi; la notifica riporta descrizione e importo.
- [ ] **C-162 Spesa che non mi riguarda.** A aggiunge una spesa divisa solo con sé. Atteso: B non riceve nulla.
- [ ] **C-163 Aprire.** B tocca una notifica. Atteso: si apre il viaggio e tutte le sue notifiche diventano lette.
- [ ] **C-164 Partecipanti.** A aggiunge B a un viaggio, cambia il suo ruolo, poi lo toglie; infine elimina un
  altro viaggio condiviso. Atteso: B riceve le quattro notifiche; quelle del viaggio eliminato non aprono nulla.
- [ ] **C-165 Offline.** B in modalità aereo. Atteso: nessun errore; al ritorno della rete il numero si aggiorna.

## 19. Saldi e rimborsi 👥

- [x] **C-170 Segnare un rimborso.** Con conti da pareggiare, A segna "B dà X a A" come pagato.
  Atteso: il pagamento sparisce da "Per pareggiare", compare in "Rimborsi segnati"; totale e categorie invariati;
  B riceve la notifica.
- [x] **C-171 Segna tutti.** Atteso: tutti i saldi a zero e "Conti chiusi".
- [ ] **C-172 Annullare.** Annullare un rimborso. Atteso: il pagamento torna da pareggiare.
- [x] **C-173 Offline.** Segnare un rimborso in modalità aereo e riattivare la rete. Atteso: parte con la coda e
  gli altri lo vedono.
- [ ] **C-174 Ex partecipante.** Con un debito di chi ha lasciato il viaggio. Atteso: il pagamento resta indicato
  ma senza pulsante per segnarlo.

## 20. Meteo

- [x] **C-180 Previsione.** Un viaggio che inizia nei prossimi giorni. Atteso: ogni giornata entro 16 giorni mostra
  tempo e temperature coerenti con un sito meteo per quel luogo; le giornate oltre non mostrano nulla.
- [ ] **C-181 Luogo giusto.** Spostare la prima tappa in un'altra città e riaprire il viaggio. Atteso: tenendo il
  dito sulla previsione compare la nuova città.
- [ ] **C-182 Pioggia.** Una giornata con pioggia prevista e un parco o un panorama tra le tappe. Atteso: l'avviso
  di pioggia per le tappe all'aperto.
- [x] **C-183 Offline.** Aprire il viaggio, mettere il telefono in modalità aereo e riaprirlo. Atteso: la previsione
  resta.
- [ ] **C-184 Spento.** Con `WEATHER_ENABLED=false`. Atteso: nessuna previsione e nessun errore.

## 21. Copia di viaggi e giornate 👥

- [x] **C-190 Duplica.** Duplicare un viaggio con pernottamenti e partenze scelte a mano, da una data diversa.
  Atteso: stesse giornate, tappe, tratte e pernottamenti spostati alle nuove date; si apre la copia con solo
  te come partecipante, senza spese né documenti; l'originale non cambia.
- [x] **C-191 Duplica da ospite.** B, in sola lettura nel viaggio di A, lo duplica. Atteso: la copia è di B e
  modificabile; A non vede la copia.
- [x] **C-192 Giornata nel viaggio.** Copiare il giorno 1 nel giorno 3 vuoto. Atteso: tappe, titolo e ora di
  partenza copiati; il giorno 1 resta com'era; gli altri partecipanti lo vedono in tempo reale.
- [ ] **C-193 Giornata in un altro viaggio.** Copiare una giornata in un viaggio con tappe già presenti.
  Atteso: tappe aggiunte in fondo; titolo e orario della destinazione invariati.
- [x] **C-194 Senza rete.** Provare a duplicare offline. Atteso: messaggio che serve la connessione.

## 22. Foto con Immich 👥

- [x] **C-200 Primo caricamento.** Da Android aggiungere 3 foto a un viaggio. Atteso: in Immich nasce l'album con il
  nome del viaggio, condiviso con i partecipanti che hanno un account Immich; nell'app le foto compaiono nella
  giornata dello scatto.
- [x] **C-201 Tappa.** Foto scattate davanti a una tappa, aggiunte all'album dall'app Immich (backup). Atteso: in
  Travel Planner compaiono sotto quella tappa.
- [x] **C-202 Nuovo partecipante.** Aggiungere al viaggio qualcuno con account Immich. Atteso: aperte le foto,
  l'album compare subito anche nel suo Immich.
- [x] **C-203 Galleria.** Aprire una foto, scorrere, aprire l'originale e un video. Atteso: tutto si apre; da web
  le miniature si caricano velocemente anche riaprendo la scheda.
- [x] **C-204 Riservatezza.** Copiare l'indirizzo di una miniatura, cambiare l'id del viaggio e aprirlo. Atteso:
  non trovato. Un non partecipante non vede la scheda del viaggio.
- [x] **C-205 Immich fermo.** Fermare Immich e aprire le foto. Atteso: messaggio che il servizio non risponde;
  programma e spese funzionano.
- [ ] **C-230 Posizione da Android.** Su un telefono vero, scegliere dalla galleria una foto scattata davanti a una
  tappa e concedere il permesso. Atteso: la foto va sotto la tappa. Rifiutando il permesso: solo nella giornata.
- [ ] **C-231 Foto senza rete.** In modalità aereo aggiungere 2 foto e un video. Atteso: "in coda", miniature in
  cima alla scheda; tornata la rete partono da sole e compaiono nell'album.
- [ ] **C-232 Immich fermo con foto in coda.** Fermare Immich, aggiungere una foto (va in coda), riaccendere
  Immich e toccare *Invia ora*. Atteso: la foto parte.
- [ ] **C-233 Mappa delle foto.** Aprire la mappa nella scheda Foto. Atteso: le foto con posizione nei punti
  giusti, toccandone una si apre; sotto quante foto non hanno posizione.

## 23. Divisione per quote e importi 👥

- [ ] **C-210 Quote.** Una spesa di alloggio con quota 2 per chi è in coppia e 1 per gli altri. Atteso: accanto
  alle quote gli importi giusti, saldi coerenti sul telefono dell'altra persona.
- [ ] **C-211 Importi.** Una cena con importi diversi per persona. Atteso: "mancano"/"superano" finché la somma
  non torna; dopo il salvataggio la riga dice "per importi".
- [ ] **C-212 Valuta estera.** Importi in CHF con il cambio. Atteso: saldi in euro in proporzione, totale giusto.
- [ ] **C-213 Offline.** Una spesa per quote in modalità aereo. Atteso: subito nei conti, inviata al ritorno
  della rete con le stesse quote.
- [ ] **C-214 Tricount.** Le stesse spese in un tricount. Atteso: saldi uguali (al centesimo, salvo
  arrotondamenti).

## 24. Spagnolo 🇪🇸

- [ ] **C-220 Lingua del telefono.** Telefono in spagnolo, app appena installata. Atteso: tutto in spagnolo, date
  "sáb 10 abr", importi "1.234,50 €".
- [ ] **C-221 Scelta dall'account.** Account → Español, poi chiedere un nuovo codice. Atteso: interfaccia ed email
  del codice in spagnolo.
- [ ] **C-222 Messaggi del server.** Salvare una spesa con importi che non fanno il totale o un viaggio senza nome.
  Atteso: errori in spagnolo.
- [ ] **C-223 Esportazione e ricerca.** PDF del viaggio e ricerca di un luogo (es. "Coliseo"). Atteso: PDF in
  spagnolo; il luogo si trova.

## 25. Liste da fare e bagagli 👥

- [ ] **C-240 Voce e incarico.** Aggiungere "Prenotare il Colosseo" e affidarla a un'altra persona con una
  scadenza. Atteso: compare subito sul telefono dell'altra persona, che riceve la notifica e la apre sulle Liste.
- [ ] **C-241 Bagagli per ognuno.** Una voce "Documento d'identità" per ognuno, spuntata da due persone.
  Atteso: ognuno vede la propria spunta, la riga dice "2 di N".
- [ ] **C-242 Sola lettura.** Con un partecipante in sola lettura. Atteso: non aggiunge né modifica; spunta solo
  le voci per ognuno e quelle di cui si occupa.
- [ ] **C-243 Offline.** In modalità aereo aggiungere, spuntare e riordinare voci. Atteso: subito sul telefono,
  inviate al ritorno della rete nello stesso ordine.
- [ ] **C-244 Copia del viaggio.** Copiare un viaggio con voci fatte e non. Atteso: restano quelle da fare e
  quelle per ognuno, senza spunte né incaricati, scadenze spostate.

## 26. Budget previsto 👥

- [ ] **C-250 Prima di partire.** Fissare 300 € a persona con 150 per l'alloggio, senza spese. Atteso: la scheda
  mostra 0 di 900 € (3 persone) e la barra dell'alloggio; sull'altro telefono compare subito.
- [ ] **C-251 Soglie.** Aggiungere spese fino a superare il 90% e poi il budget. Atteso: barra arancione e poi
  rossa, "Sforato di…"; gli altri ricevono una notifica per soglia, che apre le Spese, e non a ogni spesa.
- [ ] **C-252 A viaggio in corso.** Il secondo giorno di un viaggio di tre con qualche spesa. Atteso: la riga
  "A questo ritmo" con la stima a fine viaggio, arancione se supera il budget.
- [ ] **C-253 Offline e ruoli.** Cambiare il budget in modalità aereo; provarlo da un partecipante in sola lettura.
  Atteso: offline subito e inviato al ritorno della rete; in sola lettura si vede ma non si cambia.
- [ ] **C-254 Copia.** Copiare il viaggio. Atteso: il budget passa alla copia.

## 27. Proposte e voti 👥

- [ ] **C-260 Proposta e voti.** Da un telefono proporre "Dove ceniamo sabato?" sulla prima giornata con due
  ristoranti scelti tra i luoghi e una scadenza; votare da due telefoni. Atteso: gli altri ricevono la notifica,
  che apre le Proposte; i voti e i nomi compaiono subito su tutti; nel programma l'avviso sulla giornata.
- [ ] **C-261 Cambiare voto e opzioni.** Cambiare il proprio voto, aggiungere un'opzione da un altro telefono,
  provare il voto multiplo. Atteso: un solo voto a testa con il voto singolo; la nuova opzione si vota subito.
- [ ] **C-262 Chiusura.** Chiudere con la più votata e, in un'altra proposta, a parità. Atteso: la più votata già
  scelta, a parità nessuna; gli altri ricevono "ha chiuso … : opzione"; dopo la scadenza solo "Scaduta: da chiudere".
- [ ] **C-263 Aggiungi come tappa.** Dalla proposta chiusa su un ristorante. Atteso: la tappa compare in fondo
  alla giornata con la nota e le tratte; la proposta mostra "Nel programma".
- [ ] **C-264 Sola lettura.** Con un partecipante in sola lettura. Atteso: propone, aggiunge opzioni e vota; chiude
  solo le sue proposte; non vede "Aggiungi come tappa".
- [ ] **C-265 Offline.** In modalità aereo votare e creare una proposta. Atteso: subito sul telefono, inviati al
  ritorno della rete; "Aggiungi come tappa" senza rete spiega che serve la connessione.

## 28. Pagina ricordo 👥

- [ ] **C-270 Creare e mandare.** Dal telefono creare la pagina ricordo di un viaggio con foto, 30 giorni, con
  mappa, foto e nomi; copiare il link e mandarlo in chat a qualcuno senza account. Atteso: la pagina si apre sul
  suo telefono senza accesso, con mappa, programma e foto per giornata; nessun indirizzo di albergo.
- [ ] **C-271 Opzioni e lingua.** Accendere il totale speso e le note, cambiare lingua in inglese; dalla pagina
  passare allo spagnolo. Atteso: totale e categorie senza i conti tra le persone; testi nella lingua scelta.
- [ ] **C-272 Nuovo link e ritiro.** Generare un nuovo link, aprire il vecchio; poi ritirarlo. Atteso: il vecchio
  e poi quello ritirato mostrano "Pagina non trovata"; la scadenza mostra "Il link è scaduto" (provare con 7
  giorni e la data del telefono avanti, o a fine periodo).
- [ ] **C-273 Ruoli e anteprima.** Da un partecipante in sola lettura e incollando il link in WhatsApp/Telegram.
  Atteso: in sola lettura la voce non c'è; l'anteprima del link mostra solo il titolo, e la pagina non compare
  cercandola su Google dopo qualche giorno.
- [ ] **C-274 Condividi.** Dal telefono, nella pagina ricordo con il link già creato, toccare l'icona Condividi.
  Atteso: il menu di Android con le app installate; scegliendo WhatsApp o Telegram il messaggio contiene il link
  (e Gmail ha il nome del viaggio come oggetto). Sul web l'icona non c'è.

## 29. Notifiche sul telefono 👥

- [ ] **C-280 Accensione e permessi.** Su Android 14+ appena installata, Account → accendere le notifiche del
  gruppo e i promemoria. Atteso: Android chiede il permesso; compare "Orari precisi" che porta a Sveglie e
  promemoria; dopo averlo concesso l'avviso sparisce.
- [ ] **C-281 App in background.** App aperta e poi Home; un altro partecipante aggiunge una spesa. Atteso: entro
  un minuto una notifica del viaggio, nella lingua dell'app; toccandola si aprono le Spese del viaggio.
- [ ] **C-282 App chiusa.** Chiudere l'app scorrendola via e lasciare il telefono per mezz'ora; intanto un altro
  partecipante cambia il programma più volte e affida una voce delle Liste. Atteso: le notifiche arrivano (con il
  ritardo di Android), una sola per le modifiche al programma, raggruppate per viaggio; riaprendo l'app spariscono
  dalla tendina.
- [ ] **C-283 Promemoria.** Viaggio di oggi con la partenza tra 40 minuti e una tappa a orario fisso. Atteso:
  promemoria 30 minuti prima della partenza e della partenza per la tappa (tratta compresa); cambiando l'anticipo
  a 15 o spostando l'orario, arriva all'ora nuova.
- [ ] **C-284 Fuso e riavvio.** Un viaggio in un altro fuso (es. Lisbona) e poi riavviare il telefono senza aprire
  l'app. Atteso: promemoria all'ora del luogo; arrivano anche dopo il riavvio.
- [ ] **C-285 Spegnere e uscire.** Spegnere tutto, poi riaccendere e uscire dall'account. Atteso: nessuna notifica
  né promemoria; la sessione `android-background` risulta ritirata sul server.
- [ ] **C-287 Contatore dopo il tocco.** Con l'app chiusa, un altro partecipante aggiunge due spese; toccare la
  notifica sul telefono. Atteso: si aprono le Spese del viaggio e il numero sulla voce Notifiche non compare (le
  notifiche del viaggio sono lette), anche dopo un minuto.
- [ ] **C-286 Telefono vero.** Su un telefono Xiaomi/Samsung con l'ottimizzazione della batteria attiva, lasciare
  l'app chiusa per una notte. Annotare se e quando arrivano le notifiche.

## 30. In viaggio 👥

- [ ] **C-290 Scheda Oggi.** Durante un viaggio (o spostando le date di un viaggio di prova su oggi) aprire il
  viaggio dal telefono. Atteso: si apre su "Oggi" con la tappa attuale o la prossima, l'ora in cui partire e il
  conto alla rovescia che scende da solo; nell'elenco dei viaggi c'è "In corso".
- [ ] **C-291 Fuso del viaggio.** Viaggio a Lisbona (o New York) con il telefono sull'ora italiana. Atteso: la
  giornata e gli orari di "Oggi" seguono l'ora del luogo; il giorno dopo la mezzanotte locale cambia giornata.
- [ ] **C-292 Naviga su Android.** Toccare "Naviga" con Google Maps e OsmAnd (o Organic Maps) installati.
  Atteso: Android propone le app; quella scelta apre la tappa giusta con il suo nome.
- [ ] **C-293 Naviga sul web.** Dal browser del computer e del telefono. Atteso: si aprono le indicazioni di Google
  Maps verso la tappa, con il mezzo della tratta (a piedi, bici, auto, mezzi).
- [ ] **C-294 Siamo in ritardo.** A indica +20 min; B ha il viaggio aperto. Atteso: in pochi secondi B vede
  l'avviso e gli orari spostati, in "Oggi" e nel programma; una tappa a orario fisso resta alla sua ora (attesa
  ridotta o avviso di ritardo).
- [ ] **C-295 Partiamo adesso e Siamo in orario.** Restare in una tappa oltre l'orario, poi "Partiamo adesso";
  infine "Siamo in orario". Atteso: gli orari ripartono da quel momento, poi tornano quelli del programma.
- [ ] **C-296 Offline.** In modalità aereo indicare un ritardo. Atteso: orari spostati subito sul telefono, la
  modifica in coda; al ritorno della rete arriva agli altri.
- [ ] **C-297 Promemoria.** Con i promemoria accesi, prima della partenza indicare +30 min dalla prima tappa.
  Atteso: il promemoria della partenza arriva 30 minuti più tardi.
- [ ] **C-298 Sola lettura.** Da un partecipante in sola lettura. Atteso: "Oggi" e "Naviga" ci sono, "Siamo in
  ritardo" e "Partiamo adesso" no; nel menu delle tappe c'è solo "Naviga".

## 31. Spostamenti lunghi 👥

- [ ] **C-300 Treno all'arrivo.** Aggiungere un treno che arriva la mattina del primo giorno (stazione cercata
  su OpenStreetMap). Atteso: la giornata comincia dalla stazione all'ora d'arrivo ("Si comincia alle…, dopo
  l'arrivo") e la prima tratta parte da lì; nell'elenco a sinistra compare "Spostamenti".
- [ ] **C-301 Volo alla partenza.** Volo il pomeriggio dell'ultimo giorno. Atteso: la giornata finisce
  all'aeroporto con "Essere lì entro" due ore prima; aggiungendo tappe fino a sforare compare l'avviso rosso.
- [ ] **C-302 Fusi diversi.** Volo Roma 18:00 → Lisbona 19:35 (o verso Londra/New York). Atteso: durata 2 h 35
  min, "orari locali"; il giorno dopo a Lisbona gli orari sono quelli di Lisbona.
- [ ] **C-303 Treno notte.** Partenza alle 21 e arrivo alle 8 del giorno dopo. Atteso: la sera la giornata
  finisce alla stazione, la mattina dopo comincia dalla stazione d'arrivo.
- [ ] **C-304 Due persone.** A aggiunge un volo con B tra chi viaggia. Atteso: B lo vede subito nel programma e
  riceve la notifica di modifica; B modifica i posti mentre A cambia la prenotazione: il secondo che salva vede
  il conflitto.
- [ ] **C-305 Sola lettura.** Da un partecipante in sola lettura. Atteso: vede spostamenti, prenotazioni e
  posti, ma non "Aggiungi spostamento" né la modifica.
- [ ] **C-306 Offline.** In modalità aereo cambiare posti e prenotazione di un volo, poi provare a cambiare
  l'orario. Atteso: la prima modifica va in coda e parte al ritorno della rete; la seconda chiede la rete.
- [ ] **C-307 Oggi e promemoria.** Il giorno di un volo, con i promemoria accesi. Atteso: in "Oggi" la scheda
  del volo con l'ora in cui essere all'aeroporto e "Indicazioni per…" che apre la navigazione; il promemoria
  arriva prima dell'ora dei controlli, e non arriva a chi non è tra i passeggeri.
- [ ] **C-308 Esportazioni.** Esportare PDF e calendario, e aprire la pagina ricordo. Atteso: il PDF ha il volo
  nella giornata e nella sezione "Spostamenti"; nel calendario l'evento è all'ora giusta anche con fusi diversi;
  la pagina ricordo mostra il volo senza codice di prenotazione né posti.
- [ ] **C-309 Date e copia.** Spostare le date del viaggio di un giorno, poi duplicarlo. Atteso: gli spostamenti
  si spostano con le date; nella copia ci sono senza prenotazioni, posti e chi viaggia. Allegare un biglietto
  allo spostamento dalla scheda Documenti: l'etichetta lo nomina.

## 32. Cambi delle valute

- [ ] **C-310 Cambio proposto.** In un viaggio in euro, nuova spesa in CHF senza giornata. Atteso: il cambio si
  compila da solo con "Cambio BCE del …" (l'ultimo giorno lavorativo, dopo le 16 quello di oggi) e l'importo in
  euro; il valore coincide con quello sul sito della BCE (1 / cambio CHF).
- [ ] **C-311 Giornata e fine settimana.** Scegliere come giornata un sabato del viaggio. Atteso: il cambio diventa
  quello del venerdì prima; scegliendo una giornata futura, quello più recente.
- [ ] **C-312 Valuta incrociata.** Viaggio in CHF, spesa in USD. Atteso: cambio USD→CHF calcolato passando
  dall'euro (USD e CHF della stessa data).
- [ ] **C-313 Correggere.** Scrivere a mano un altro cambio, poi cambiare giornata. Atteso: il cambio scritto
  resta; la spesa salvata tiene il cambio scritto e, riaperta, non viene ricompilata.
- [ ] **C-314 Valuta non pubblicata.** Spesa in ARS o VND. Atteso: nessun suggerimento, il campo resta da
  compilare come prima, nessun errore.
- [ ] **C-315 Senza rete.** Dopo aver fatto almeno una spesa in CHF, modalità aereo e nuova spesa in CHF. Atteso:
  il cambio di prima con "Ultimo cambio BCE noto … (senza rete)" in ocra; in una valuta mai usata il campo
  resta vuoto.
- [ ] **C-316 Scontrino.** Leggere uno scontrino in franchi svizzeri. Atteso: valuta CHF riconosciuta e cambio
  della data dello scontrino già compilato.
- [ ] **C-317 Spento.** Con `EXCHANGE_RATES_ENABLED=false` (o la BCE irraggiungibile). Atteso: nessun
  suggerimento, le spese si salvano come prima.
- [ ] **C-318 Data vecchia.** Spesa di un viaggio di più di tre mesi fa, giornata scelta. Atteso: il cambio di
  quel giorno (lo storico si scarica una volta, qualche secondo in più la prima volta).

## 33. Importare i luoghi

- [ ] **C-320 Luoghi salvati di Google.** Da Google Takeout esportare "Maps (I tuoi luoghi)" e importare
  `Luoghi salvati.json` dal web. Atteso: tutti i luoghi con la stella, con nome e indirizzo, sulla mappa nel punto
  giusto; collezione proposta "Luoghi salvati" (o il nome del file).
- [ ] **C-321 Elenchi di Google.** Importare un CSV di `Takeout/Salvati/` (es. "Da visitare"). Atteso: i luoghi
  senza coordinate sono "Da controllare", con la posizione trovata cercando il nome; controllarne qualcuno sulla
  mappa e annotare quanti sono sbagliati. Le note dell'elenco finiscono nelle note.
- [ ] **C-322 Google My Maps.** Esportare una mappa con più livelli in KMZ e importarla. Atteso: i livelli
  diventano tag; un livello "Ristoranti" dà la categoria ristorante; linee e percorsi sono "ignorati".
- [ ] **C-323 Organic Maps.** Dal telefono, esportare un elenco di preferiti (KMZ) e importarlo dall'app
  Android. Atteso: il file si sceglie anche se Android non conosce il tipo; descrizioni senza HTML.
- [ ] **C-324 OsmAnd.** Esportare i preferiti in GPX e importarli. Atteso: le categorie dei preferiti diventano
  tag; indirizzi presenti se OsmAnd li ha salvati.
- [ ] **C-325 Doppioni.** Importare due volte lo stesso file. Atteso: la seconda volta tutti "Già salvato" e non
  scelti; scegliendo la stessa collezione nuova, finiscono in quella esistente e non se ne crea un'altra.
- [ ] **C-326 Collezione e tag.** Scegliere una collezione esistente e i tag "amici, 2027". Atteso: dopo
  l'importazione l'elenco Luoghi mostra quella collezione con i luoghi nuovi, ciascuno con i due tag.
- [ ] **C-327 File sbagliati.** Provare un PDF, un CSV qualsiasi e un file di più di 10 MB. Atteso: messaggio
  chiaro ("Formato non riconosciuto…", "troppo grande"), nessun luogo salvato.
- [ ] **C-328 Senza ricerca.** Senza Photon raggiungibile (o con l'istanza di riserva irraggiungibile) importare
  un CSV di Google. Atteso: avviso che la ricerca non risponde; si importano solo i luoghi con le coordinate.
- [ ] **C-329 Offline.** In modalità aereo toccare Importa luoghi. Atteso: "Serve la connessione…", il selettore
  dei file non si apre.

## 34. Diario e ci siamo stati 👥

Servono due persone nello stesso viaggio: Giulia (modifica) e Marco (sola lettura), su due dispositivi.

- [ ] **C-330 Ci siamo stati.** Giulia apre "Voti e commenti" di una tappa e attiva "Ci siamo stati". Atteso: sul
  dispositivo di Marco la tappa mostra "Ci siamo stati" senza ricaricare; nella scheda di Marco non c'è
  l'interruttore, solo la spunta.
- [ ] **C-331 Da Oggi.** Durante il viaggio, in Oggi, Giulia tocca "Ci siamo stati" sulla tappa in cui si trova.
  Atteso: il pulsante diventa "Togli “ci siamo stati”"; nel programma la tappa è spuntata. Marco non vede il
  pulsante ma può aprire "Voti e commenti".
- [ ] **C-332 Voti di più persone.** Giulia dà 5 stelle con una frase, Marco 4 senza frase. Atteso: entrambi
  vedono i due voti con il nome e la media "4,5 su 5 · 2 voti"; nella riga della tappa "4,5 (2)".
- [ ] **C-333 Voto cambiato e tolto.** Marco cambia il suo voto in 2 e poi lo toglie. Atteso: la media segue
  (3,5, poi 5,0 con 1 voto); Giulia non può cambiare né togliere il voto di Marco.
- [ ] **C-334 Diario.** Entrambi scrivono una voce nel diario della stessa giornata. Atteso: le voci sono in ordine
  di ora con nome di battesimo e ora; ognuno ha il menu (Modifica, Elimina) solo sulle proprie; una voce modificata
  dice "modificata".
- [ ] **C-335 Notifica del diario.** Marco scrive tre voci mentre Giulia non ha il viaggio aperto. Atteso: una sola
  notifica "Marco ha scritto 3 voci nel diario" (anche sul telefono Android, entro il controllo periodico) che apre
  il programma.
- [ ] **C-336 Offline.** In modalità aereo Marco vota una tappa e scrive una voce nel diario; Giulia intanto
  segna "Ci siamo stati". Atteso: le modifiche di Marco compaiono subito sul suo telefono e arrivano al ritorno
  della rete senza doppioni; nessun conflitto segnalato.
- [ ] **C-337 Luoghi.** Giulia ha il Colosseo tra i luoghi salvati e la tappa è votata. Atteso: in Luoghi e in
  "Aggiungi tappa" il Colosseo mostra la media e "Ci siete stati: <mese anno>, <viaggio>". Una persona che non
  partecipa al viaggio, con lo stesso luogo salvato, non vede né voti né viaggio.
- [ ] **C-338 Pagina ricordo.** Creare la pagina ricordo senza "Diario e voti", poi attivarlo. Atteso: prima niente
  spunte, voti né diario; dopo, spunte, stelle e media, frasi con il nome di battesimo e il diario sotto ogni
  giornata con nome e ora nel fuso del viaggio. Mai cognomi né email.
- [ ] **C-339 PDF e copia.** Esportare il PDF del programma e duplicare il viaggio. Atteso: nel PDF le tappe segnate
  riportano "Ci siamo stati – 4,5 su 5 (2 voti)" in piccolo; la copia del viaggio non ha spunte, voti né diario.

## 35. Widget Android

Su un telefono Android con l'app installata e un viaggio di prova con la giornata di oggi.

- [ ] **C-340 Aggiungere.** Tenere premuto sulla schermata principale → Widget → Travel Planner. Atteso: nel
  selettore il nome e la descrizione nella lingua del telefono; aggiunto, mostra subito la prossima tappa con l'ora
  di partenza (non "Apri Travel Planner").
- [ ] **C-341 Prossima tappa.** Durante la giornata guardare il widget prima della partenza, in una tappa e dopo
  l'ultima. Atteso: come la scheda Oggi — "Colosseo · partenza 10:35" con la tratta, poi "Siete qui"/"Poi …",
  infine "Tappe di oggi finite"; il passaggio avviene da solo entro pochi minuti, anche in modalità aereo.
- [ ] **C-342 Ritardo.** Indicare "Siamo in ritardo +20" dalla scheda Oggi e tornare alla schermata principale.
  Atteso: il widget mostra subito gli orari spostati.
- [ ] **C-343 Modifica di un altro.** Con l'app chiusa (scorsa via) un altro partecipante sposta una tappa. Atteso:
  il widget si aggiorna entro il controllo periodico più 30 minuti al massimo (annotare il ritardo reale).
- [ ] **C-344 Spostamento.** Giornata con un volo o un treno. Atteso: prima della partenza "Volo …: Roma Fiumicino –
  Lisbona", "Essere lì entro le …" e l'ora di partenza in evidenza; durante il viaggio l'ora d'arrivo nell'ora del
  luogo d'arrivo.
- [ ] **C-345 Prossimo viaggio.** Fuori dalle date dei viaggi. Atteso: "Prossimo viaggio", il nome e "tra N
  giorni"; il giorno prima "domani"; senza viaggi "Nessun viaggio in programma".
- [ ] **C-346 Tocco.** Toccare il widget con l'app chiusa e poi con l'app aperta su un'altra pagina. Atteso: in
  entrambi i casi si apre il viaggio (sulla scheda Oggi durante il viaggio).
- [ ] **C-347 Dimensioni e tema.** Restringere il widget a una riga e allargarlo; passare il telefono al tema
  scuro. Atteso: in una riga viaggio, tappa e ora senza testo tagliato a metà; con il tema scuro sfondo scuro e
  testi leggibili.
- [ ] **C-348 Lingua.** Cambiare la lingua dell'app in inglese e tornare alla schermata principale. Atteso: testi
  del widget in inglese ("Next trip", "leave").
- [ ] **C-349 Uscire.** Uscire dall'account. Atteso: il widget dice "Accedi per vedere i tuoi viaggi"; togliendo
  l'ultimo widget con le notifiche spente, la sessione `android-background` risulta ritirata alla riapertura
  dell'app.

## 36. Tema scuro

Sul web e su un telefono Android, con un viaggio di prova completo (giornate con tappe e tratte, spese, documenti,
diario, una mappa offline scaricata).

- [ ] **C-350 Tema del dispositivo.** Con il tema *Dispositivo* (predefinito) passare il telefono, o il sistema
  operativo per il web, da chiaro a scuro e viceversa con l'app aperta. Atteso: l'app cambia subito, senza
  riavvio, e resta sulla stessa pagina.
- [ ] **C-351 Scelta fissa.** Account → Tema → *Scuro* con il dispositivo in chiaro, chiudere e riaprire l'app.
  Atteso: l'app riparte scura; con *Chiaro* resta chiara anche col dispositivo scuro.
- [ ] **C-352 Leggibilità.** Nel tema scuro scorrere accesso, elenco dei viaggi, giornata, spese, budget,
  documenti, liste, proposte, notifiche e account. Atteso: nessun testo scuro su fondo scuro, nessun riquadro
  bianco abbagliante; pulsanti e campi riconoscibili (annotare le schermate da ritoccare).
- [ ] **C-353 Dialoghi e fogli.** Aprire nuova spesa, modifica tappa, ottimizzazione, spostamenti, pernottamenti
  e la conferma di un'eliminazione. Atteso: fondi scuri, numeri delle tappe e pulsanti pieni con testo bianco,
  il pulsante rosso di conferma leggibile.
- [ ] **C-354 Colori delle categorie.** Spese di categorie diverse e tratte a piedi, in bici e con i mezzi.
  Atteso: icone e linee colorate distinguibili sul fondo scuro.
- [ ] **C-355 Mappa vettoriale.** Con il basemap PMTiles del server aprire la mappa della giornata nel tema scuro.
  Atteso: strade, acqua, parchi ed etichette dei luoghi leggibili; tappe e percorsi ben visibili sopra.
- [ ] **C-356 Mappa offline.** In modalità aereo aprire la giornata con la mappa scaricata, nel tema scuro e poi
  nel chiaro. Atteso: la mappa si vede in entrambi i temi senza riscaricarla.
- [ ] **C-357 Tile raster.** Su un server configurato con tile raster (es. OpenStreetMap) aprire la mappa nel tema
  scuro. Atteso: tile invertiti scuri, nomi leggibili; nel chiaro come prima.
- [ ] **C-358 Pagina ricordo.** Aprire il link della pagina ricordo su un telefono col tema scuro e su un computer
  col tema chiaro. Atteso: pagina scura (mappa compresa) nel primo caso e chiara nel secondo; il PDF esportato
  dall'app resta chiaro.
- [ ] **C-359 Lingua e tema insieme.** Cambiare lingua dall'account mentre l'app è scura, poi il tema mentre è
  in inglese. Atteso: ogni cambio mantiene l'altra scelta; il widget Android segue il tema del telefono.

## 37. Cosa c'è qui vicino

Sul web e su un telefono Android, con un viaggio in corso in una città (tappe e pernottamento), prima con la sola
istanza pubblica di Photon, poi (dove indicato) con `NEARBY_OVERPASS_URL` impostata e con Photon self-hosted.

- [ ] **C-360 Dalla tappa.** Menu di una tappa → *Qui vicino*. Atteso: "Intorno a …" con giorno e ora in cui si
  lascia la tappa; ristoranti dal più vicino, con metri e minuti a piedi plausibili (confrontare un risultato con
  la mappa).
- [ ] **C-361 Categorie.** Provare tutte le categorie. Atteso: risultati coerenti (niente bar tra le farmacie);
  bagni, bancomat e parcheggi pochi o assenti con il solo Photon (annotare quanti).
- [ ] **C-362 Overpass.** Con `NEARBY_OVERPASS_URL` ripetere bagni, bancomat e parcheggi. Atteso: compaiono anche
  quelli senza nome ("Bagno pubblico", "Bancomat"), senza doppioni di quelli già trovati da Photon.
- [ ] **C-363 Overpass lenta o ferma.** Con un indirizzo Overpass sbagliato o saturo cercare i bagni. Atteso:
  entro una quindicina di secondi i risultati di Photon, nessun errore.
- [ ] **C-364 Aperto o chiuso.** Con Photon self-hosted (o Overpass) cercare ristoranti la sera e la mattina presto.
  Atteso: "Aperto fino alle…", "Apre alle…", "Chiuso" corrispondenti agli orari su OpenStreetMap; *Solo aperti*
  lascia solo gli aperti. Con il solo Photon pubblico: "Orari non noti" e il filtro spiega perché è vuoto.
- [ ] **C-365 Aggiungi come tappa.** Da una tappa a metà giornata *Aggiungi dopo …* un bar. Atteso: il bar
  compare subito dopo quella tappa per tutti i partecipanti, con le tratte ricalcolate, ed è anche tra i Luoghi.
  Dalla partenza della giornata (hotel) diventa la prima tappa. Chi può solo vedere non ha l'azione.
- [ ] **C-366 Oggi e Naviga.** Durante il viaggio, *Oggi* → *Qui vicino*. Atteso: intorno alla tappa attuale,
  all'ora attuale del viaggio; *Naviga* apre le indicazioni a piedi verso il risultato.
- [ ] **C-367 La mia posizione.** Sul telefono scegliere *La mia posizione*: la prima volta Android chiede il
  permesso. Concedendo solo la posizione approssimativa: risultati comunque sensati? Negando: messaggio chiaro e
  ricerca intorno alla tappa ancora possibile. Atteso: nessuna icona di posizione attiva dopo la ricerca
  (nessun tracciamento) e niente posizione visibile agli altri partecipanti.
- [ ] **C-368 Dai Luoghi.** Pagina *Luoghi* → *Qui vicino* (telefono e browser). Atteso: intorno a dove si è,
  adesso; *Salva nei luoghi* aggiunge il luogo all'elenco; nessuna azione per le tappe.
- [ ] **C-369 Offline.** In modalità aereo aprire *Qui vicino*. Atteso: "Sei offline: la ricerca dei luoghi vicini
  richiede la connessione"; al ritorno della rete la ricerca parte da sola.

## 38. Accesso con Authelia

Riferimento: [docs/accesso.md](docs/accesso.md). Servono la VPS con Authelia e lldap (C-01) e, per C-376–C-377,
Immich con l'accesso OAuth configurato ([docs/foto.md](docs/foto.md)).

- [ ] **C-370 Web.** Dal browser **Accedi**. Atteso: la scheda passa ad `auth.<dominio>`, dopo password e passkey
  torna all'app già dentro; nell'indirizzo non resta `login_code`.
- [ ] **C-371 Android.** Dall'app **Accedi**. Atteso: si apre una scheda del browser sopra l'app, dopo password e
  passkey si torna nell'app già dentro; chiudendo la scheda senza entrare si resta sul login senza errori.
- [ ] **C-372 Account esistente.** Un account delle versioni con il codice via email: creare in lldap l'utente
  con la stessa email ed entrare. Atteso: stessi viaggi, spese e foto di prima; le vecchie sessioni chiedono di
  entrare di nuovo.
- [ ] **C-373 Amministratori.** Aggiungere e togliere una persona da `travel-planner-admin`, poi uscire ed
  entrare. Atteso: la pagina **Utenti** compare e sparisce; la pagina di lldap si apre solo agli amministratori.
- [ ] **C-374 Blocco immediato.** 👥 Bloccare un account dalla pagina **Utenti** mentre l'altra persona usa l'app.
  Atteso: entro 15 minuti l'app torna al login; rientrando "bloccato dall'amministratore", anche se è ancora nel
  gruppo. Riattivato, entra.
- [ ] **C-375 Tolto dal gruppo.** Togliere una persona dal gruppo in lldap senza bloccarla. Atteso: resta dentro
  fino al prossimo passaggio da Authelia (al più 30 giorni); entrando di nuovo "non è abilitato".
- [ ] **C-376 Un solo accesso.** Entrare in Travel Planner, poi aprire Immich (*Apri in Immich*) e scegliere
  *Accedi con Authelia*. Atteso: in Immich si entra senza rimettere la password; si vedono gli album dei viaggi a
  cui si partecipa e le proprie foto.
- [ ] **C-377 App Immich.** Nell'app Immich del telefono, server `https://foto.<dominio>`, accesso OAuth. Atteso:
  si entra con l'account di Authelia e si torna nell'app Immich.
- [ ] **C-378 Authelia ferma.** `docker compose ... stop authelia`, poi **Accedi**. Atteso: "Il servizio di
  accesso non risponde"; chi è già dentro continua a usare l'app. Riaccesa, l'accesso torna.
- [ ] **C-379 Backup e ripristino.** `run --rm backup now` qui e `run --rm edge-backup now` in homelab-edge, poi su
  una VPS di prova `restore.sh` con database e allegati e `kit/restore.sh` di homelab-edge con l'archivio dell'accesso. Atteso: stessi utenti,
  gruppi, password e passkey; i token emessi prima del ripristino restano validi (stessa chiave).

## 39. Avviso pioggia

Con il meteo acceso e un viaggio nei prossimi giorni in una città dove è prevista pioggia (guardare la previsione
oraria su open-meteo.com o un'app meteo). Per C-386–C-388 servono due persone, un telefono Android con le notifiche
del gruppo accese e un giorno di pioggia vero (oppure `Weather__RainProbability` bassa, es. 10, sul server di prova).

- [ ] **C-380 Segno sulla tappa.** Una giornata piovosa con un parco nel pomeriggio e un museo la mattina. Atteso:
  il parco mostra "Pioggia NN% dalle HH:MM" coerente con la previsione oraria; il museo niente; l'intestazione dice
  da che ora piove e su quante tappe.
- [ ] **C-381 All'aperto a mano.** Accendere *All'aperto* su una piazza (categoria "Da vedere") e spegnerlo su un
  panorama. Atteso: dopo il salvataggio il segno compare sulla piazza e sparisce dal panorama; gli altri
  partecipanti vedono lo stesso.
- [ ] **C-382 Orari che cambiano.** Spostare il parco alla mattina (o cambiare l'ora di partenza) in un'ora senza
  pioggia. Atteso: il segno sparisce subito dopo la modifica.
- [ ] **C-383 Giornate vicine.** *Giornate vicine senza pioggia*. Atteso: solo giornate entro tre giorni con una
  previsione asciutta, dalla più vicina; se non ce ne sono il messaggio lo dice.
- [ ] **C-384 Scambia.** 👥 *Scambia* con una giornata asciutta. Atteso: con tappe a orario fisso l'avviso delle
  prenotazioni; dopo la conferma tappe, titolo, note e ora di partenza passano all'altra giornata e viceversa,
  pernottamenti, spostamenti, diario e spese restano alla loro data; l'altra persona vede lo scambio e riceve la
  notifica delle modifiche. Lo stesso dall'icona ⇄ dell'intestazione, anche senza meteo.
- [ ] **C-385 Offline e sola lettura.** In modalità aereo: segni e avvisi restano (ultima previsione), *Scambia*
  spiega che serve la connessione. Con il ruolo "può vedere" nessun pulsante *Scambia*.
- [ ] **C-386 Notifica la sera prima.** Lasciare il server acceso il giorno prima di una giornata piovosa. Atteso:
  tra le 18 e le 22 (ora del viaggio) una notifica "Pioggia prevista domani dalle …" per tutti i partecipanti,
  nell'app e sul telefono; toccandola si apre quella giornata. Nessuna seconda notifica la mattina dopo.
- [ ] **C-387 Notifica la mattina.** Una giornata la cui pioggia compare solo nella previsione del mattino (o
  aggiungere un parco la mattina stessa). Atteso: tra le 6 e le 11 "Pioggia prevista oggi dalle …", solo se la
  pioggia deve ancora arrivare.
- [ ] **C-388 Niente avvisi inutili.** Giornate solo al chiuso, oppure `WEATHER_ENABLED=false`, oppure
  `Weather__RainAlerts=false`. Atteso: nessuna notifica di pioggia; con `RainAlerts=false` i segni sulle tappe
  restano.

## 40. Calendario in abbonamento

Server raggiungibile da Internet (per Google e Outlook), un account Google, se possibile un Mac o un iPhone e
Thunderbird. Un viaggio con tappe, un pernottamento e uno spostamento; per C-394 due persone.

- [ ] **C-390 Crea e aggiungi a Google.** *Account* > *Calendario in abbonamento* > *Crea il link* > *Aggiungi a
  Google Calendar*. Atteso: Google propone il calendario "Travel Planner"; dopo averlo aggiunto compaiono le tappe
  agli orari giusti (fuso del viaggio), i pernottamenti come eventi di più giorni, gli spostamenti con gli orari di
  partenza e arrivo; nella descrizione il nome del viaggio. Lo stesso calendario compare nell'app Google Calendar
  del telefono.
- [ ] **C-391 Si aggiorna da solo.** Spostare una tappa di un'ora e aggiungerne un'altra. Atteso: entro qualche ora
  (Google) o al successivo aggiornamento (Apple, Thunderbird: forzarlo) l'evento si sposta e il nuovo compare,
  senza doppioni.
- [ ] **C-392 Apple, Outlook, Thunderbird.** Dal Mac *Apri nel calendario*; poi il link incollato in Outlook
  (*Sottoscrivi dal Web*) e in Thunderbird (*Sulla rete*). Atteso: stessi eventi; con la lingua dell'account in
  inglese testi in inglese ("Stay: ...").
- [ ] **C-393 Copia e Condividi.** Sul telefono Android *Copia il link* e *Condividi*. Atteso: il link `https://...ics`
  è negli appunti o nel menu di condivisione; aperto nel browser scarica il file.
- [ ] **C-394 Viaggi di altri.** Una seconda persona aggiunge il primo utente a un suo viaggio come "può vedere",
  e ne ha un altro tutto suo. Atteso: nel calendario del primo compare il viaggio condiviso, non l'altro.
- [ ] **C-395 Nuovo link e ritiro.** *Nuovo link* (con conferma), poi *Ritira il link*. Atteso: dopo il nuovo link
  il calendario con quello vecchio smette di aggiornarsi (il vecchio link dà "non trovato"); dopo il ritiro
  nessuno dei due funziona e la finestra propone di nuovo *Crea il link*.
- [ ] **C-396 Account bloccato.** Bloccare l'utente dalla pagina *Utenti*, poi riattivarlo. Atteso: bloccato, il
  link dà "non trovato"; riattivato, funziona di nuovo lo stesso link.
- [ ] **C-397 Proxy e cache.** `curl -I https://<dominio>/api/calendar/...ics` e poi la stessa richiesta con
  `If-None-Match` uguale all'`ETag` ricevuto. Atteso: `200` con `text/calendar`, poi `304`; dietro un proxy diverso
  da Caddy il link risponde lo stesso.

## 41. Liste modello

Un viaggio con liste da fare e bagagli (qualche voce con scadenza, incaricato e "per ognuno"), un secondo viaggio
nuovo, il telefono Android; per C-405 una seconda persona.

- [ ] **C-400 Salva come lista modello.** Liste del viaggio > *Liste modello* > *Salva come lista modello*, nome
  "Montagna", tutte e due le liste. Atteso: messaggio di conferma; in *Account* > *Gestisci le liste modello* c'è
  "Montagna" con il numero giusto di voci; una scadenza di una settimana prima della partenza è "Scadenza 7 giorni
  prima della partenza"; niente incaricati.
- [ ] **C-401 Usa nel viaggio nuovo.** Nel secondo viaggio, lista vuota > *Usa una lista modello* > "Montagna".
  Atteso: le voci entrano in tutte e due le liste, nell'ordine di prima; le scadenze sono calcolate dalla partenza
  del nuovo viaggio (anche a cavallo del cambio dell'ora legale, es. partenza a inizio aprile); "per ognuno" resta.
- [ ] **C-402 Niente doppioni.** Usare di nuovo "Montagna", poi una lista con alcune voci uguali scritte con
  maiuscole diverse. Atteso: la prima volta "già tutte nelle liste" e nessuna voce in più; la seconda entrano solo
  quelle che mancano.
- [ ] **C-403 Sostituisci.** Salvare di nuovo come "montagna" con solo i bagagli. Atteso: la finestra avvisa che la
  lista sarà sostituita e il pulsante dice *Sostituisci*; dopo, "Montagna" ha solo i bagagli.
- [ ] **C-404 Modifica ed elimina.** Da *Account*: nuova lista "Volo con bagaglio a mano" con una cosa da fare a 1
  giorno prima e un bagaglio per ognuno; poi modificarla e infine eliminarla (con conferma). Atteso: i viaggi in
  cui era stata usata non cambiano.
- [ ] **C-405 Offline e tempo reale.** Con la seconda persona che guarda le Liste: telefono in modalità aereo, usare
  una lista modello (già aperta una volta con la rete), poi riattivare la rete. Atteso: offline le voci compaiono
  subito e la modifica è in coda; tornata la rete arrivano al server una volta sola e compaiono sull'altro
  telefono. Le liste modello di una persona non si vedono nell'account dell'altra.
- [ ] **C-406 Sola lettura.** Con il ruolo "può vedere". Atteso: nel menu manca *Usa una lista modello*, ma si
  possono salvare le liste del viaggio come lista modello propria.

## 42. Foto organizzate e metadati 👥

Immich in produzione con il modello di archiviazione attivo e un'etichetta di archiviazione per l'utente di servizio
(vedi [docs/foto.md](docs/foto.md#cartella-dellalbum-nella-libreria-di-immich)), un viaggio con giornate e tappe e
già qualche foto e documento caricati prima dell'aggiornamento, due telefoni Android (uno con il ruolo "può
vedere" per C-416), accesso alla cartella della libreria di Immich e a quella degli allegati sul server.

- [ ] **C-410 Aggiornamento.** Installare la versione con la M37. Atteso: entro un minuto dall'avvio gli album dei
  viaggi si chiamano `<numero> - <nome>` (numeri in ordine di creazione dei viaggi); entro qualche minuto i file
  delle foto sono in `library/<etichetta>/<numero> - <nome>/` e hanno descrizione e tag (le foto caricate prima
  stanno sotto *Altre foto* nella divisione per persona); i documenti già caricati sono passati da
  `trips/<id>/` a `<numero> - <nome>/Receipt|Documents/` e si aprono ancora.
- [ ] **C-411 Utente di servizio senza diritti.** Verificare che l'utente di servizio non sia amministratore di
  Immich e caricare una foto. Atteso: caricamento, tag, descrizione e spostamento nella cartella dell'album
  funzionano lo stesso; nei log dell'API nessun 403 da Immich.
- [ ] **C-412 Metadati di una foto.** Caricare dall'app una foto con il GPS, scattata durante una tappa. Atteso: in
  Immich la descrizione è `<viaggio> · <data> · <tappa>`, i tag `Travel Planner/<numero> - <viaggio>/<data>/<tappa>`
  e `Caricato da/<nome>`; data, ora e posizione sono quelle dello scatto; accanto al file c'è il `.xmp` con gli id
  del viaggio. Il partecipante, aprendo la foto nell'album condiviso, vede tag e descrizione.
- [ ] **C-413 Foto senza GPS.** Una foto senza posizione (es. screenshot rinominato o foto con il GPS tolto) con
  data durante la visita a una tappa, e una fuori da ogni visita. Atteso: la prima è sulla mappa di Immich alla
  tappa, con l'ora giusta (non spostata di un'ora), e l'app dice "posizione della tappa"; la seconda è solo nella
  giornata, senza posizione.
- [ ] **C-414 Rinomina del viaggio.** Rinominare un viaggio con foto e documenti, con un apostrofo e un `&` nel nome
  (es. "Langhe & Roero d'autunno"). Atteso: entro qualche secondo la cartella dei documenti è
  `<numero> - Langhe + Roero d’autunno`; entro 3 minuti l'album ha il nome nuovo, i file sono nella cartella
  nuova (senza `&#x27;`), tag e descrizioni hanno il nome nuovo e i tag del nome vecchio non ci sono più. Guardando
  ogni 30 secondi, nessuna foto resta senza descrizione, tag, data o posizione.
- [ ] **C-415 Rinomina di una tappa e foto spostate di giorno.** Rinominare una tappa con foto. Atteso: entro 3
  minuti tag e descrizione delle sue foto hanno il nome nuovo e il tag vecchio è tolto dalle foto.
- [ ] **C-416 Divisione per persona.** Caricare foto da entrambi i telefoni, poi chi organizza sceglie *Per
  persona*. Atteso: sull'altro telefono la galleria si divide allo stesso modo (una sezione per persona, nell'ordine
  dei partecipanti, divisa per giornate); chi può solo vedere non può cambiare la scelta (suggerimento "Lo sceglie
  chi può modificare il viaggio"); sul telefono il pulsante sta accanto ad *Aggiungi foto*.
- [ ] **C-417 Scontrini e documenti.** Allegare uno scontrino a una spesa, un biglietto a uno spostamento, un file
  con `:` e `?` nel nome; poi scollegare lo scontrino dalla spesa. Atteso: sul server
  `<numero> - <nome>/Receipt/scontrino (xxxxxxxx).jpg` e `Documents/...` con i nomi puliti; scollegato, lo scontrino
  passa in `Documents/`; eliminando il viaggio la cartella sparisce.
- [ ] **C-418 Backup e ripristino.** Backup immediato, poi ripristino su un'installazione di prova. Atteso: documenti
  e scontrini si aprono, nelle cartelle dei viaggi; nessun file rimesso a posto al primo avvio.
- [ ] **C-419 Foto dall'app Immich.** Il partecipante aggiunge all'album una foto dall'app Immich. Atteso: in Travel
  Planner compare sotto il suo nome nella divisione per persona; in Immich resta senza descrizione né tag di Travel
  Planner, nella sua cartella.

## 43. Stato del sistema

Installazione di produzione con il compose aggiornato (API con `/backups` montata), un amministratore e un utente
normale, accesso SSH alla VPS per spegnere i servizi e riempire una cartella di prova.

- [ ] **C-420 Riquadro e pagina.** Entrare come amministratore, pagina **Utenti**. Atteso: in cima il riquadro
  "Stato del sistema" con il riepilogo; toccandolo si apre la pagina, con la voce Utenti ancora selezionata nella
  navigazione; versione e commit dell'API sono quelli dell'immagine (non `0.0.0-locale`). Un utente normale non ha la
  pagina e `GET /api/admin/status` gli risponde 403.
- [ ] **C-421 Tutto verde.** Con tutti i servizi accesi. Atteso: Authelia, lldap, database (nessuna migrazione in
  attesa), Photon e i servizi configurati in verde con i millisecondi; quelli spenti (es. OTP senza profilo
  `routing`, Overpass senza indirizzo) con il pallino vuoto e "Disattivato" o "Non configurato".
- [ ] **C-422 Un servizio si ferma.** `docker compose stop valhalla` (o Immich), poi **Ricontrolla**. Atteso: in
  pochi secondi la voce è rossa, "Non raggiungibile" con il dettaglio; il riepilogo dice "1 problema". Riacceso il
  servizio e ricontrollato, torna verde. Con Immich spento, entro 30 minuti anche "Cartelle e foto dei viaggi" è
  gialla con l'errore.
- [ ] **C-423 Backup.** `docker compose run --rm backup now`, poi ricontrollare. Atteso: "Ultimo backup" di pochi
  minuti fa con la dimensione; con `PGPASSWORD` sbagliata nel comando (`-e PGPASSWORD=x`) il backup esce con
  errore e la voce diventa rossa "L'ultimo backup non è riuscito" con il messaggio di `pg_dump`; il backup notturno
  successivo la rimette verde.
- [ ] **C-424 Disco quasi pieno.** Su una VPS di prova riempire il disco (es. `fallocate -l <GB> /var/tmp/pieno`)
  sotto il 10% libero. Atteso: "Spazio per i file" gialla "Spazio quasi esaurito"; tolto il file, verde.
- [ ] **C-425 Lavori periodici.** Il giorno prima di un viaggio con tappe all'aperto, dopo le 18. Atteso: "Avvisi di
  pioggia" con l'ultimo giro di pochi minuti fa e gli avvisi inviati; una spesa in dollari fa comparire l'ultimo
  scaricamento dei cambi. Dopo un riavvio dell'API i lavori dicono "Non ancora eseguito dall'avvio" finché non
  girano.
- [ ] **C-426 Niente segreti.** Aprire `GET /api/admin/status` (es. dagli strumenti del browser). Atteso: nessuna
  chiave di Immich, password o segreto OIDC; gli indirizzi senza credenziali né query.
- [ ] **C-427 Telefono e tema scuro.** La pagina su Android, in tema scuro. Atteso: voci una sotto l'altra,
  leggibili, pulsante Ricontrolla come icona in alto; niente testi tagliati.

---

## 44. Esportare i dati ed eliminare l'account

Installazione con Authelia, Immich attivo e tre persone (Anna, Bea, Carlo) nel gruppo `travel-planner`, più un
amministratore. Anna ha un viaggio da sola e due viaggi con Bea e Carlo: "Lisbona" di cui è l'unica proprietaria e
"Porto" di Bea, con spese divise non ancora saldate, documenti, scontrini, foto caricate da lei, diario e voti alle
tappe. Ha il calendario in abbonamento in un calendario e il widget Android sul telefono.

- [ ] **C-430 Esporta i miei dati.** Anna, pagina **Account** → **Esporta i miei dati** → **Scarica**, sul web e su
  Android. Atteso: il browser scarica `travel-planner-anna-<data>.zip`; dentro `LEGGIMI.txt` nella lingua
  dell'account, `account.json`, `places.json`, `checklist-templates.json`, `notifications.json` e una cartella
  `<numero> - <nome>` per viaggio con `trip.json`, `Receipt/` e `Documents/` (solo i file caricati da Anna) e
  `Album/` con gli originali e i `.xmp`. I JSON si leggono in un editor (accenti giusti, rientri).
- [ ] **C-431 Link dell'archivio.** Copiare il link dell'esportazione e aprirlo da un'altra finestra in incognito:
  funziona senza accesso; dopo 30 minuti, o cambiando un carattere della firma o della scadenza, risponde 404.
  Con Immich spento l'archivio arriva senza `Album/` e `LEGGIMI.txt` lo dice.
- [ ] **C-432 Anteprima dell'eliminazione.** Anna, **Elimina l'account**. Atteso: elenca il viaggio da sola tra
  quelli eliminati, "Lisbona" tra quelli che passano a un altro proprietario (proposto chi può modificare), "Porto"
  tra quelli da lasciare, il saldo aperto in rosso, il numero delle foto caricate, i luoghi; dice che l'utente di
  Authelia non si elimina. Il pulsante resta spento finché il nome non è scritto giusto (maiuscole e spazi non
  contano). Senza rete dice che serve la connessione.
- [ ] **C-433 Eliminazione con le foto che restano.** Scegliere Carlo come nuovo proprietario di "Lisbona", casella
  delle foto spenta, confermare. Atteso: l'app torna alla pagina di accesso; Carlo è proprietario di "Lisbona";
  Bea e Carlo vedono le spese di Anna come "Account eliminato" e i saldi con quel nome, il diario e i voti di Anna
  spariti, le sue notifiche passate con "Account eliminato"; le foto restano nell'album Immich senza il tag
  `Caricato da/Anna`; il viaggio da sola è sparito (cartella degli allegati e album compresi).
- [ ] **C-434 Sessioni chiuse.** Prima di confermare tenere Anna aperta anche su un secondo dispositivo e sul
  telefono con il widget. Atteso: dopo l'eliminazione il secondo dispositivo torna alla pagina di accesso alla prima
  richiesta; il controllo in background non scrive più notifiche né aggiorna il widget; il calendario in
  abbonamento risponde 404 e al successivo aggiornamento i viaggi spariscono dal calendario.
- [ ] **C-435 Nuovo accesso.** Anna entra di nuovo con lo stesso utente di Authelia. Atteso: account vuoto, nessun
  viaggio né luogo; nella pagina **Utenti** l'amministratore vede un solo "Anna", senza l'account eliminato.
- [ ] **C-436 Foto nel cestino.** Ripetere con un'altra persona e la casella **Elimina anche le foto** accesa.
  Atteso: le foto spariscono dall'album e sono nel cestino di Immich (utente di servizio). Con Immich spento
  l'eliminazione risponde che il servizio delle foto non risponde e non cambia niente (la persona è ancora nei
  viaggi).
- [ ] **C-437 L'amministratore elimina un account.** Pagina **Utenti**, icona del cestino su una persona. Atteso:
  stessa anteprima con il nome nel titolo, l'email e il consiglio di toglierla dal gruppo `travel-planner`; dopo la
  conferma il messaggio "Account di ... eliminato" e la persona sparisce dall'elenco. Sulla propria riga il cestino
  non c'è.
- [ ] **C-438 Account bloccato.** Bloccare una persona dalla pagina **Utenti**, poi eliminarla. Atteso: l'anteprima
  dice che il blocco resta; dopo l'eliminazione, con lo stesso utente di Authelia (ancora nel gruppo) l'accesso
  risponde "account bloccato" e non nasce un account nuovo.
- [ ] **C-439 Lingue e tema scuro.** Le finestre di esportazione ed eliminazione in inglese e spagnolo (anche
  `README.txt` / `LEEME.txt` nell'archivio) e in tema scuro sul telefono. Atteso: testi tradotti, niente testi
  tagliati, il saldo leggibile sul fondo scuro.

## 45. Accesso con homelab-edge

Riferimento: [docs/accesso.md](docs/accesso.md), [docs/produzione.md](docs/produzione.md#homelab-edge),
[docs/backup.md](docs/backup.md#accesso). Dalla M45 la modalità standalone e il kit in `infra/edge` non ci sono più:
C-440, C-441, C-445 e C-449 sono superate dalla sezione 47; le altre valgono dietro homelab-edge.
Servono la VPS di produzione (con i dati della M42 per C-441), un telefono e, per C-444–C-445, homelab-edge
scaricato accanto a Travel Planner (`Projects/homelab-edge` e `Projects/Travel-planner`).

- [ ] **C-440 Standalone da zero.** Su una VPS di prova `.env.production` con `COMPOSE_PROFILES=standalone`, poi
  `infra/scripts/authelia-setup.sh` e `infra/scripts/deploy.sh`. Atteso: certificati validi su dominio, `auth.` e
  `utenti.`; `docker compose ps` mostra le porte 80/443 solo su Traefik (Caddy senza porte); `http://` rimanda a
  `https://`; il primo amministratore entra.
- [ ] **C-441 Migrazione dalla M42.** Sulla VPS di produzione: backup (`run --rm backup now`), `git pull`,
  `.env.production` allineato all'esempio (`AUTH_HOST`/`USERS_HOST`, modalità, `LDAP_BASE_DN` invariata), poi
  `infra/scripts/authelia-setup.sh` e `deploy.sh`. Atteso: lo script dice "Sposto l'accesso di prima..."; le persone
  entrano con la password di prima e trovano i loro viaggi (stesso `sub`, nessun nuovo collegamento per email nei
  log); Immich entra con il segreto di prima; `infra/data/authelia` è ancora lì. Rilanciato lo script, non sposta
  più niente.
- [ ] **C-442 Passkey e password.** Primo accesso dopo C-440 o C-441, dal telefono (web e app Android). Atteso:
  dopo la password **Registra dispositivo**, codice via email entro un minuto, passkey creata con impronta o PIN,
  ritorno nell'app già dentro. Accessi successivi: **Accedi con una passkey** e poi la password, oppure password e
  poi passkey; in entrambi i casi si torna nell'app.
- [ ] **C-443 Persona senza gruppo.** Una persona in lldap fuori da `travel-planner`. Atteso: dopo password e
  passkey Authelia la rimanda all'app, che dice "Il tuo account non è abilitato a Travel Planner" (web e Android),
  senza errori generici.
- [ ] **C-444 Dietro homelab-edge.** homelab-edge avviato sul server con `services.toml` che include
  `../Travel-planner/infra/edge/service.toml`; in Travel Planner `COMPOSE_PROFILES=` vuoto, `EDGE_EXTERNAL=true`,
  `OIDC_CLIENT_SECRET_FILE` e `ACCESS_BACKUP_DIR` verso i file di homelab-edge, poi `deploy.sh`. Atteso: un solo
  Traefik e una sola Authelia sul server (`docker ps`); Travel Planner e Immich con lo stesso accesso; la pagina
  **Stato del sistema** con Authelia e lldap verdi.
- [ ] **C-445 Da standalone a homelab-edge.** `run --rm edge-backup now`, poi l'archivio ripristinato in
  homelab-edge (`kit/restore.sh`) e Travel Planner passato a `EDGE_EXTERNAL=true`. Atteso: stesse persone, password
  e passkey (stesso `AUTH_HOST`); nessuno deve registrarsi di nuovo.
- [ ] **C-446 Indirizzo vero del client.** Da una rete, ripetere l'accesso finché l'API risponde 429 (limite delle
  richieste di accesso); subito dopo, da un'altra rete (telefono in 4G). Atteso: il secondo dispositivo entra
  normalmente: il limite vale per l'indirizzo di chi fa le richieste, non per Traefik.
- [ ] **C-447 Tutto dietro Traefik.** 👥 Due dispositivi sullo stesso viaggio; caricare un PDF di 20 MB e una foto
  grande; aprire un link della pagina ricordo da una finestra in incognito; aggiornare il calendario in abbonamento
  da Google Calendar. Atteso: modifiche in tempo reale (WebSocket di SignalR), caricamenti riusciti, pagina ricordo
  e calendario raggiungibili senza accesso; intestazioni HSTS e `Permissions-Policy` presenti (strumenti del
  browser).
- [ ] **C-448 Backup dell'accesso nello stato.** `run --rm edge-backup now`, poi **Stato del sistema** →
  **Ricontrolla**. Atteso: voce "Backup dell'accesso" verde con l'ora di pochi minuti fa; con la cartella vuota
  rossa "Nessun backup trovato"; dietro homelab-edge legge i backup di homelab-edge.
- [ ] **C-449 Ripristino dell'accesso.** Su una VPS di prova `infra/edge/restore.sh` con un `edge-*.tar.gz`.
  Atteso: i dati di prima finiscono in `infra/edge/data/prod.prima-del-ripristino-<data>`; utenti, password e
  passkey dell'archivio tornano; i token emessi prima restano validi (stessa chiave).

## 46. Database con account dedicato e app con Obtainium

Riferimento: [docs/produzione.md](docs/produzione.md#database), [docs/backup.md](docs/backup.md),
[docs/obtainium.md](docs/obtainium.md). Servono la VPS (anche quella di C-440), per C-452 homelab-edge con il suo
database (`database/database.py`) e per C-455–C-456 un telefono Android e il repository GitHub con segreti e
variabile della pipeline `android`. Dalla M45 il database è sempre quello di homelab-edge: C-450 e C-451 sono
superate dalla sezione 47, C-453 vale solo dietro homelab-edge.

- [ ] **C-450 Account dedicato da zero.** Standalone su volume vuoto: `deploy.sh`, poi
  `docker compose ... exec postgres psql -U postgres -c '\du'`. Atteso: `travelplanner` senza Superuser, Create
  role, Create DB; database `travelplanner` suo; l'API applica le migrazioni e il primo amministratore entra.
- [ ] **C-451 Passaggio all'account dedicato.** Sulla VPS di produzione i passi di
  [Passare all'account dedicato](docs/produzione.md#passare-all-account-dedicato). Atteso: viaggi, spese e allegati
  di prima; nessun errore di permessi nei log dell'API dopo un giorno (backup notturno compreso).
- [ ] **C-452 Database condiviso di homelab-edge.** `DATABASE_EXTERNAL=true` e le variabili della documentazione,
  poi `deploy.sh`. Atteso: il Postgres di Travel Planner non parte (`docker ps`); l'API usa `travelplanner` del
  PostgreSQL di homelab-edge; con la password di Travel Planner `psql -d car_tracking` è rifiutato.
- [ ] **C-453 Ripristino con l'account dedicato.** `restore.sh` con un `db-*.dump`, in standalone e dietro
  homelab-edge. Atteso: nessun errore di `pg_restore`, dati del dump, l'API ripartita.
- [ ] **C-454 Backup non riuscito.** Dietro homelab-edge, fermare il database a mano prima di
  `run --rm backup now`. Atteso: `last-backup.json` con `"ok":false`; il container `backup` diventa `unhealthy`
  entro mezz'ora e il monitoraggio di homelab-edge scrive ai membri di `travel-planner-admin`.
- [ ] **C-455 Prima versione con Obtainium.** Tag `v…` pubblicato. Atteso: pipeline `android` verde, release con
  `travel-planner-<versione>.apk`; dal telefono Obtainium la aggiunge con l'URL del repository, installa l'app, si
  entra.
- [ ] **C-456 Aggiornamento con Obtainium.** Un secondo tag. Atteso: notifica di Obtainium, **Aggiorna** installa
  sopra senza conflitto di firma; accesso, mappe scaricate e coda offline restano.

## 47. Solo homelab-edge

Riferimento: [docs/produzione.md](docs/produzione.md#passare-a-homelab-edge), [docs/accesso.md](docs/accesso.md),
[docs/sviluppo.md](docs/sviluppo.md). Travel Planner non ha più Traefik, Authelia, lldap, database e Watchtower suoi:
sono di homelab-edge (2.0), in produzione e in sviluppo. Servono la VPS, una VPS di prova e homelab-edge accanto a
Travel Planner (`/srv/homelab-edge`, `/srv/Travel-planner`).

- [ ] **C-460 Installazione da zero.** Su una VPS di prova i passi di
  [Prima installazione](docs/produzione.md#prima-installazione). Atteso: `deploy.sh` trova reti e segreto e arriva a
  `/health/ready`; un solo Traefik, una sola Authelia, un solo PostgreSQL e un solo Watchtower (`docker ps`); il
  primo amministratore di homelab-edge entra e vede la pagina **Utenti**.
- [ ] **C-461 Senza homelab-edge.** Sulla VPS di prova, homelab-edge fermo (`docker compose down` lì) o
  `HOMELAB_EDGE_DIR` sbagliata, poi `deploy.sh`. Atteso: si ferma prima di avviare con "La rete edge non c'è",
  "La rete homelab-db non c'è" o "Manca il segreto del client", con il comando da lanciare.
- [ ] **C-462 Dalla M43–M44 standalone.** Sulla VPS di produzione (se era in standalone) i passi di
  [Passare a homelab-edge](docs/produzione.md#passare-a-homelab-edge). Atteso: stesse persone, password e passkey
  (stesso `AUTH_HOST`), nessuno si registra di nuovo; viaggi, spese, allegati e foto di prima; nessun errore di
  permessi nei log dell'API dopo un giorno (backup notturno compreso); voce "Backup dell'accesso" verde.
- [ ] **C-463 Dalla M44 dietro homelab-edge.** Se la VPS era già dietro homelab-edge: `git pull` in entrambi,
  `.env.production` senza le variabili tolte, `deploy.sh`. Atteso: nessun container di Travel Planner ricreato oltre
  a quelli aggiornati; accesso e dati invariati.
- [ ] **C-464 Dalla M42.** Su una VPS di prova con un backup della M42 (`authelia-*.tar.gz` e `db-*.dump`): dati
  dell'accesso copiati in homelab-edge come nella sua guida, poi i passi del database. Atteso: le persone entrano con
  la password di prima e trovano i loro viaggi (stesso `sub`), registrano la passkey con il codice via email.
- [ ] **C-465 Sviluppo con homelab-edge.** Su un PC pulito: clonare Travel Planner e homelab-edge uno accanto
  all'altro, `infra/scripts/auth-dev.sh`, poi API e app. Atteso: `bea` entra, `ospite` vede "account non abilitato";
  senza homelab-edge accanto lo script dice dove clonarlo; senza car-tracking accanto homelab-edge lo salta con un
  avviso.

---

## Esiti

| Data | Prove | Esito | Note |
|---|---|---|---|
| 2026-11-30 | Sviluppo locale: emulatore Android (Pixel, Android 15, app in inglese) e API via script; un solo telefono, la seconda persona simulata dall'API | | Prove ripetute in produzione dove servono server, email o telefoni veri. |
| 2026-11-30 | C-11, C-12 | ok | Utente creato dalla pagina Utenti ed entrato con il codice (Mailpit); dopo 5 codici sbagliati anche quello giusto è rifiutato. Email del codice rifatta in HTML (`fix/email-formattate`). |
| 2026-11-30 | C-20, C-21, C-23 | corretto | Senza Photon self-hosted la ricerca in italiano falliva sempre: l'istanza pubblica rifiuta `lang=it` con 400. Ora si riprova senza lingua (`fix/c-21-ricerca-riserva`). In inglese era già ok. |
| 2026-11-30 | C-30–C-33 | ok | 3 giornate, 6 tappe con tratte Valhalla, ritardo sull'orario fisso e "fuori orario" segnalati, partenze e rientri dall'alloggio. Riordino trascinando non provato. |
| 2026-11-30 | C-34 | corretto | Senza zone configurate in sviluppo nessun avviso (atteso). La giornata con Milano a piedi (stima 36 h) diceva "arrivo 10:32 (giorno dopo)" e il PDF "10:32": ora "dopo 3 giorni" e "10:32 (+3)" (`fix/c-34-arrivo-giorni`). |
| 2026-11-30 | C-42, C-43, C-50, C-51 | ok | Linee GTT da OTP (alcune con nomi strani come "79/", dai dati GTT); ottimizzazione in 0,8 s a piedi e 2,5 s con i mezzi. |
| 2026-11-30 | C-62 | ok | Chi può vedere riceve 403 provando a modificare una tappa. |
| 2026-12-01 | C-370, C-372 (parziali) | ok | Sviluppo, Authelia 4.39 e lldap 0.6 veri, browser simulato da script: `bea` e `amministratore` collegati per email agli account esistenti (ruolo dai gruppi), `ospite` senza gruppo rifiutato, password sbagliata ferma su Authelia, codice monouso rifiutato al secondo uso, `returnUrl` esterno rifiutato. Da ripetere con browser e telefono veri. |
| 2026-12-01 | C-370 (sviluppo) | corretto | Chrome vero (Playwright, senza mani) sull'app web compilata, Authelia e lldap di sviluppo: `bea` e `amministratore` (con Utenti) entrano, `ospite` vede "non è abilitato", password sbagliata ferma su Authelia. Il `login_code` restava nell'indirizzo e **ricaricando la pagina si usciva** con "L'accesso è scaduto": l'indirizzo pulito era ricostruito con `Uri.replace(queryParameters: null)`, che conserva la query. Ora si toglie davvero e un codice già usato non fa uscire chi ha ancora la sessione (`fix/c370-indirizzo-accesso-web`). Da ripetere in produzione su `auth.<dominio>`. |
| 2026-12-01 | C-440, C-441, C-443 (prova locale), C-447 (parziale) | corretto | Prima del server, su Windows con Docker Desktop: copia del compose di produzione standalone su `*.edge.localhost` (certificato di prova dato a Traefik), dati di accesso "della M42" (quelli di sviluppo di prima) in `infra/data/authelia`. `authelia-setup.sh` li ha spostati nel kit (segreti e database di Authelia identici); `bea` entra con la password di prima e registra la passkey (codice da Mailpit), `ospite` vede "non è abilitato"; Traefik → Caddy → API: HSTS, `Permissions-Policy`, zstd, fallback dell'app, 404 dell'API, `/r/`, calendario, WebSocket di SignalR (handshake riuscito); `X-Forwarded-For` falso scartato da Traefik. Trovato: il kit 1.1.0 chiudeva a 600 il segreto del client, illeggibile per l'API sul server: kit 1.1.1 (644 in cartella 700). Su Docker Desktop un file montato dalla cartella dei segreti non si legge da un utente non root: nella prova `OIDC_CLIENT_SECRET_FILE` su una copia (sul server Linux non serve). Da ripetere sulla VPS. |
| 2026-12-01 | C-442 (sviluppo) | ok | Chrome vero con autenticatore virtuale, `DEV_POLICY=two_factor`, Authelia su `auth.edge.localhost:9091`, app web compilata: registrazione della passkey con il codice email, poi da un browser nuovo **Accedi con una passkey** e password, ritorno nell'app. Da ripetere con un telefono vero. |
| 2026-11-30 | C-70, C-71, C-183 | ok | Modalità aereo, app chiusa e riaperta: viaggio, spese e meteo leggibili. |
| 2026-11-30 | C-80 | corretto | Saldi giusti (60 + 50 CHF × 1,05 + 30, rimborso di 10). Una spesa con categoria inesistente nel JSON dava 500 in sviluppo e 400 vuoto in produzione: ora 400 con il motivo (`fix/c-80-richieste-malformate`). |
| 2026-11-30 | C-100 | corretto | Con l'app in inglese i giorni del viaggio erano "sab" e le tratte con i mezzi "A piedi", "Bus 11, poi Tram 13" (`fix/c-100-inglese`). Il calendario di Android resta nel formato USA ("Wed, Dec 2", settimana da domenica). |
| 2026-11-30 | C-150–C-154 | ok | PDF, .ics e .gpx dal link firmato; PDF inglese corretto; firma alterata → 403. Scadenza dopo 15 minuti non provata. |
| 2026-11-30 | C-170, C-171, C-173 | corretto | Rimborso segnato da offline: in coda, "Conti chiusi" subito, arrivato al server al ritorno della rete. I rimborsi finivano in "pagato" e "quota" (a conti chiusi quota = pagato): ora sono a parte (`fix/c-170-pagato-quota`). |
| 2026-11-30 | C-180 | ok | Previsione Open-Meteo per le tre giornate (la seconda per Milano, la sua prima tappa). |
| 2026-11-30 | C-190–C-192, C-194 | ok | Copia con alloggio e partenze, copia da ospite, giornata nel giorno 3 vuoto; offline il dialogo spiega che serve la connessione. |
| 2026-11-30 | C-205 | corretto | Riaprendo l'app offline compariva la scheda Foto (spente sul server) con una rotella infinita: l'elenco foto ora si salva per l'offline e l'errore si vede anche durante i tentativi (`fix/c-205-foto-offline`). |
| 2026-11-30 | C-73 | da fare | In sviluppo la mappa di base non è configurata: la voce "Scarica la mappa" non compare (atteso). |
| 2026-11-30 | C-200, C-201, C-203, C-204 | ok | Con Immich 3.4.2 di sviluppo: album creato al primo caricamento e condiviso con i partecipanti, foto con GPS sotto la tappa, senza GPS nella giornata dello scatto; miniatura, anteprima e originale si aprono (anche dall'emulatore); link con altro viaggio o firma falsa: 404. Video non provato. |
| 2026-11-30 | C-202 | corretto | Il nuovo partecipante riceveva l'album solo dopo fino a 10 minuti: ora la condivisione si ripete appena cambiano i partecipanti (`feature/m22-foto`). |
| 2026-11-30 | C-205 | ok | Immich vero fermato: le foto rispondono 503 con il messaggio, il viaggio si apre. |
| 2026-11-30 | C-230, C-231, C-233 | ok (emulatore) | Android 15: permesso concesso, foto scelta dal Photo Picker con il GPS, finita sotto il Colosseo; in modalità aereo in coda con la miniatura, partita da sola al ritorno della rete; mappa con le tessere reali. Da ripetere su un telefono vero. |
| 2026-11-30 | C-280 | ok (emulatore) | Android 15: permesso chiesto accendendo le notifiche del gruppo; "Orari precisi" porta a Sveglie e promemoria e, concesso, gli allarmi risultano esatti (`exactAllowReason=permission` in `dumpsys alarm`). |
| 2026-11-30 | C-281 | corretto | Con l'app in background la spesa di Bea arriva come notifica entro un minuto, in inglese come l'app. Toccandola si apriva il programma: ora le spese aprono le Spese e i documenti i Documenti (anche dall'elenco delle notifiche). |
| 2026-11-30 | C-282 | ok (emulatore) | Processo chiuso e segno di vita scaduto, lavoro forzato con `cmd jobscheduler run -f -n androidx.work.systemjobscheduler`: arriva solo la spesa nuova (quella già vista no); il tocco avvia l'app sulle Spese del viaggio. Ritardi reali di Android e telefono vero da provare. |
| 2026-11-30 | C-283 | ok (emulatore) | Partenza alle 18:55 e tappa a orario fisso alle 19:09 (12 min a piedi): promemoria alle 18:25 e 18:27 con anticipo 30, testi "Setting off in 30 min" e "Leave for Museo Egizio in 30 min". |
| 2026-12-01 | C-410 (sviluppo) | ok | Immich 3.4.2 di sviluppo, utente di servizio amministratore (solo in sviluppo): all'avvio gli album di due viaggi rinominati in `5 - …` e `7 - …`, foto adottate con descrizione e tag e spostate nella cartella dell'album; un file salvato in `trips/<id>/` spostato in `Documents/` e la cartella vecchia tolta. |
| 2026-12-01 | C-412, C-413 (sviluppo) | corretto | Descrizione, tag e posizione ricavata giuste, ora non spostata. Mettendo descrizione e tag anche via API subito dopo il caricamento Immich ne perdeva alcuni (due letture dei metadati insieme mentre sposta il file): ora al caricamento bastano il file XMP e un ricontrollo dopo un minuto. |
| 2026-12-01 | C-414, C-415 (sviluppo) | corretto | Con più modifiche per foto nello stesso giro (anche eliminare un tag riscrive l'XMP) Immich perdeva descrizione, tag, data e posizione di alcune foto e lasciava file `.xmp_exiftool_tmp`; l'apostrofo diventava `&#x27;` nel percorso. Ora una modifica per foto a giro e controllo dello stato reale: due rinomine del viaggio e una della tappa osservate ogni 15 s per 5 minuti, nessuna perdita; foto rovinate prima della correzione riparate (tranne l'ora di una foto senza GPS, persa con il suo XMP). |
| 2026-12-01 | C-417 (sviluppo) | ok | Viaggio "Prova M37: Torino": `11 - Prova M37 Torino/Receipt/scontrino bar (…).jpg` e `Documents/Biglietto treno (…).pdf`, seguiti in quattro rinomine (`d’inverno`, `+ dintorni`); eliminando il viaggio la cartella sparisce. |
| 2026-12-02 | C-450, C-453 (prova locale) | corretto | Compose di produzione standalone su Docker Desktop (progetto a parte, porta del database aperta solo nella prova perché la rete `db` è interna): `init.sh` crea `travelplanner` non superutente, proprietario del database chiuso agli altri, con PostGIS; l'API con quell'account applica le 26 migrazioni; backup, volume nuovo e `restore.sh` riportano i dati, tabelle dell'account dedicato. Controllo di salute del backup: sano, non sano con l'esito vecchio di due giorni o fallito. Trovato: `restore.sh` e `deploy.sh` leggevano `.env.production` con `source` e si fermavano su `WATCHTOWER_SCHEDULE=0 0 4 * * *` e `EDGE_NAME=Travel Planner` dell'esempio: ora `infra/scripts/lib/env.sh` lo legge come docker compose. Da ripetere sulla VPS. |
| 2026-12-02 | C-465 (prova locale) | ok | Su Windows con Travel Planner, homelab-edge e car-tracking clonati uno accanto all'altro: `auth-dev.sh` lancia `kit/dev.sh` di homelab-edge, che crea i client di Travel Planner, Immich e car-tracking; l'API di sviluppo legge certificato e segreto da `homelab-edge/kit/data/dev/secrets`; accesso simulato (password, senza browser): `bea` torna con `login_code`, `ospite` con `access_denied`. Compose di produzione validato con le reti esterne `edge` e `homelab-db`. Da ripetere su un PC pulito (senza car-tracking) e sulla VPS (C-460–C-463). |
