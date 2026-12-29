# Collaudi da fare insieme

Prove sul campo di tutto quello che i test automatici non coprono: installazione vera, email vere, telefoni veri,
due persone sullo stesso viaggio, rete che va e viene. I test automatici (`dotnet test backend`, `flutter test`)
restano il primo controllo; qui si verifica che l'insieme funzioni per chi lo usa.

**Come si usa.** Ogni prova ha un codice, i passi e il risultato atteso. Si segna l'esito nella casella
(`[x]` riuscita, `[!]` problema) con una nota e la data; i problemi diventano correzioni con il codice della prova
nel messaggio di commit (es. `fix C-31: ...`). Le prove con 👥 richiedono due persone o due dispositivi.

**Ordine consigliato.** Le sezioni 1–2 preparano tutto il resto; poi 3–13 nell'ordine, 14–16 alla fine.

---

## 1. Installazione sul server di casa

Prerequisiti: server di casa preparato come in `docs/server.md` di homelab-edge (Docker, firewall, router che
inoltra solo la 443) e homelab-edge installato accanto a Travel Planner (dominio con record A verso l'indirizzo
pubblico di casa, anche `auth.` e `utenti.`, SMTP con SPF e DKIM: sua guida). Riferimento:
[docs/produzione.md](docs/produzione.md), [docs/accesso.md](docs/accesso.md).

- [ ] **C-01 Prima installazione.** `infra/.env.production` da `.env.production.example` (nessun segreto: li genera
  `deploy.sh` in `infra/secrets`), `kit/setup.sh` e `database/database.py setup` in homelab-edge, poi
  `infra/scripts/deploy.sh`.
  Atteso: lo script termina con `/health/ready` raggiungibile; certificati HTTPS validi sul dominio, su `auth.` e
  su `utenti.`.
- [ ] **C-02 Configurazione sbagliata.** Lasciare un segreto di sviluppo, o togliere il file del segreto del client
  (`HOMELAB_EDGE_DIR` verso una cartella sbagliata), e riavviare l'API.
  Atteso: l'API non parte e nei log c'è il motivo in chiaro. Poi ripristinare.
- [ ] **C-03 Controlli di salute.** Aprire `/health/live`, `/health/ready`, `/health`.
  Atteso: `Healthy`; `/health` `Degraded` se i servizi di percorso sono spenti, non un errore.
- [ ] **C-04 Immagini da GHCR.** Pacchetti `travel-planner-api` e `-web` pubblici (o `docker login
  ghcr.io` sul server). Atteso: `deploy.sh` scarica le immagini senza compilare; amd64 o arm64 secondo il server.
- [ ] **C-05 Servizi facoltativi.** `deploy.sh --routing` con `REGIONS=torino`, dopo
  `build-region.sh torino`, e Photon di homelab-edge (profilo `geocoding`, `geocoding.sh import` là) con
  `GEOCODING_URL=http://homelab-photon:2322`. Atteso: `/health` tutto `Healthy`; RAM e disco annotati
  (`docker stats`, `du -sh infra/data/*`) per confrontarli con le stime della documentazione.
- [ ] **C-06 Spegnere i servizi di percorso.** Fermare Valhalla e OTP. Atteso: l'app continua a funzionare, le
  tratte sono stimate e l'app lo dice; riaccesi, le tratte tornano reali.

## 2. App Android

Riferimento: [docs/android.md](docs/android.md).

- [ ] **C-07 Build firmata.** `key.properties` con la chiave di rilascio, poi
  `flutter build apk --release --split-per-abi`.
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
- [ ] **C-82 Documenti.** Caricare un PDF e una foto collegati a tappa e spesa; aprirli dal telefono e dal web.
  Atteso: link temporaneo funzionante; file oltre 20 MB fermato prima del caricamento.

## 11. Foto degli scontrini (Android)

Dalla M46 lo scontrino si fotografa e basta: niente lettura del testo né Google Play services (C-91–C-93 e C-97
tolti).

- [ ] **C-90 Primo avvio.** Appena installata l'app, Spese → pulsante **Scontrino**. Atteso: Android chiede il
  permesso della fotocamera (se serve) e si apre la fotocamera.
- [ ] **C-94 Foto allegata.** Scattare, scrivere descrizione e importo, salvare con e senza "Allega la foto alla
  spesa". Atteso: spesa nella giornata di oggi se fa parte del viaggio, pagata da chi scatta e divisa tra tutti; la
  foto compare tra i documenti collegata alla spesa (cartella `Receipt/`) solo nel primo caso.
- [ ] **C-95 Offline.** Modalità aereo, scontrino, salvare; riattivare la rete. Atteso: spesa e poi foto arrivano
  sul server, collegate.
- [ ] **C-96 Annullare.** Aprire la fotocamera e tornare indietro. Atteso: nessun errore, nessuna spesa.

## 12. Lingue

- [!] **C-100 Inglese.** Telefono in inglese (o scelta fissa dall'account). Atteso: app, importi `1,234.50`,
  date, messaggi del server ed email del codice in inglese.
- [ ] **C-101 Altra lingua del dispositivo** (es. tedesco). Atteso: app in inglese.

## 13. Web

- [ ] **C-110 Browser.** Chrome, Firefox e Safari (iPhone) per le funzioni principali.
  Atteso: impaginazione corretta su desktop e mobile; nessun pulsante Scontrino.

## 14. Aggiornamenti automatici

- [ ] **C-120 Watchtower.** Con `IMAGE_TAG=latest`, pubblicare un rilascio (tag `v*`: la pipeline `images` deve
  passare; un push su `main` da solo non deve cambiare le immagini) e attendere le 4:00 (o, per non aspettare, impostare `UPDATES_SCHEDULE` di homelab-edge a pochi minuti
  dopo e riavviare il suo `watchtower`).
  Atteso: API e web aggiornati, database intatto, immagini vecchie eliminate.
- [ ] **C-121 Versione fissa.** `IMAGE_TAG=1.0.0` dopo un tag `v1.0.0`. Atteso: Watchtower non aggiorna più.

## 15. Backup e ripristino

- [ ] **C-130 Backup notturno.** Il mattino dopo: `attachments-*.tar.gz` in `BACKUP_DIR` e un dump in
  `database/backups/travelplanner/daily` di homelab-edge.
- [ ] **C-131 Ripristino.** Backup immediato (allegati qui, database in homelab-edge), poi una modifica di prova,
  poi `database.py restore travelplanner` e `infra/scripts/restore.sh` con l'archivio ([Backup](docs/backup.md)).
  Atteso: dati e allegati tornano al momento del backup; l'API riparte.
- [ ] **C-132 Copia esterna.** Copia fuori dal server di homelab-edge attiva (offsite). Atteso: un
  `attachments-*.tar.gz` di `infra/backups` e un dump del database si recuperano dalla copia (`restic restore`, sua
  guida).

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
- [ ] **C-233 Video grande.** Dal telefono vero, con la rete mobile, aggiungere un video di 2-3 minuti in Full HD
  (sotto `PHOTOS_MAX_VIDEO_MB`, 300 MB di base) e uno più grande. Atteso: il primo arriva nell'album con data e
  durata giuste, l'app non si chiude; per il secondo "è oltre ... MB e non è stato caricato".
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

## 28. Pagina ricordo

Tolta nella M46 (C-270–C-274).

## 29. Promemoria delle tappe

Le notifiche del gruppo sul telefono sono nella sezione 50 (notifiche push).

- [ ] **C-280 Accensione e permessi.** Su Android 14+ appena installata, Account → accendere i promemoria.
  Atteso: Android chiede il permesso; compare "Orari precisi" che porta a Sveglie e
  promemoria; dopo averlo concesso l'avviso sparisce.
- [ ] **C-283 Promemoria.** Viaggio di oggi con la partenza tra 40 minuti e una tappa a orario fisso. Atteso:
  promemoria 30 minuti prima della partenza e della partenza per la tappa (tratta compresa); cambiando l'anticipo
  a 15 o spostando l'orario, arriva all'ora nuova.
- [ ] **C-284 Fuso e riavvio.** Un viaggio in un altro fuso (es. Lisbona) e poi riavviare il telefono senza aprire
  l'app. Atteso: promemoria all'ora del luogo; arrivano anche dopo il riavvio.
- [ ] **C-285 Spegnere e uscire.** Spegnere i promemoria, poi riaccenderli e uscire dall'account. Atteso: nessun
  promemoria; la sessione `android-background` risulta ritirata sul server.
- [ ] **C-286 Telefono vero.** Su un telefono Xiaomi/Samsung con l'ottimizzazione della batteria attiva, lasciare
  l'app chiusa per una notte con un promemoria al mattino. Annotare se e quando arriva.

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
- [ ] **C-308 Esportazioni.** Esportare PDF e calendario. Atteso: il PDF ha il volo nella giornata e nella sezione
  "Spostamenti"; nel calendario l'evento è all'ora giusta anche con fusi diversi.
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
- [ ] **C-358 PDF nel tema scuro.** Con l'app scura esportare il PDF del programma. Atteso: il PDF resta chiaro.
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

Riferimento: [docs/accesso.md](docs/accesso.md). Serve il server con Authelia e lldap (C-01) e, per C-376–C-377,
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
  un computer di prova `database.py restore`, `restore.sh` con gli allegati e `kit/restore.sh` di homelab-edge con l'archivio dell'accesso. Atteso: stessi utenti,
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
normale, accesso SSH al server per spegnere i servizi e riempire una cartella di prova.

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
- [ ] **C-423 Backup.** `docker compose run --rm backup now`, poi ricontrollare. Atteso: in "Backup degli
  allegati" "Ultimo backup" di pochi minuti fa con la dimensione; con un valore sbagliato nel comando
  (`run --rm -e BACKUP_KEEP_DAYS=x backup now`) il backup esce con errore e la voce diventa rossa "L'ultimo backup
  non è riuscito" con il messaggio di `find`; il backup notturno successivo la rimette verde. Il backup del
  database è in C-492.
- [ ] **C-424 Disco quasi pieno.** Su un computer di prova riempire il disco (es. `fallocate -l <GB> /var/tmp/pieno`)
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
  `<numero> - <nome>` per viaggio con `trip.json`, `Receipt/` e `Documents/` (solo i file caricati da Anna);
  nessuna foto (dalla M46), e `LEGGIMI.txt` dice che restano negli album di Immich. I JSON si leggono in un editor
  (accenti giusti, rientri).
- [ ] **C-431 Link dell'archivio.** Copiare il link dell'esportazione e aprirlo da un'altra finestra in incognito:
  funziona senza accesso; dopo 30 minuti, o cambiando un carattere della firma o della scadenza, risponde 404.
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
  richiesta; non arrivano più notifiche push e il controllo in background non aggiorna il widget; il calendario in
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
[docs/backup.md](docs/backup.md#accesso). Le prove sulla modalità standalone e sul passaggio a homelab-edge sono
state tolte con la M45 (il server è già dietro homelab-edge). Servono il server di produzione e un telefono.

- [ ] **C-442 Passkey e password.** Primo accesso, dal telefono (web e app Android). Atteso:
  dopo la password **Registra dispositivo**, codice via email entro un minuto, passkey creata con impronta o PIN,
  ritorno nell'app già dentro. Accessi successivi: **Accedi con una passkey** e poi la password, oppure password e
  poi passkey; in entrambi i casi si torna nell'app.
- [ ] **C-443 Persona senza gruppo.** Una persona in lldap fuori da `travel-planner`. Atteso: dopo password e
  passkey Authelia la rimanda all'app, che dice "Il tuo account non è abilitato a Travel Planner" (web e Android),
  senza errori generici.
- [ ] **C-446 Indirizzo vero del client.** Da una rete, ripetere l'accesso finché l'API risponde 429 (limite delle
  richieste di accesso); subito dopo, da un'altra rete (telefono in 4G). Atteso: il secondo dispositivo entra
  normalmente: il limite vale per l'indirizzo di chi fa le richieste, non per Traefik.
- [ ] **C-447 Tutto dietro Traefik.** 👥 Due dispositivi sullo stesso viaggio; caricare un PDF di 20 MB e una foto
  grande; aggiornare il calendario in abbonamento da Google Calendar. Atteso: modifiche in tempo reale (WebSocket
  di SignalR), caricamenti riusciti, calendario raggiungibile senza accesso; intestazioni HSTS e `Permissions-Policy` presenti (strumenti del
  browser).
- [ ] **C-448 Backup dell'accesso nello stato.** In homelab-edge `docker compose run --rm edge-backup now`, poi
  **Stato del sistema** → **Ricontrolla**. Atteso: voce "Backup dell'accesso" verde con l'ora di pochi minuti fa;
  con la cartella vuota rossa "Nessun backup trovato".

## 46. Database con account dedicato e app con Obtainium

Riferimento: [docs/produzione.md](docs/produzione.md#database), [docs/backup.md](docs/backup.md),
[docs/obtainium.md](docs/obtainium.md). Servono il server e per C-455–C-456 un telefono Android e il repository
GitHub con segreti e variabile della pipeline `android`. Dalla M45 il database è sempre quello di homelab-edge.

- [ ] **C-455 Prima versione con Obtainium.** Tag `v…` pubblicato. Atteso: pipeline `android` verde, release con
  `travel-planner-<versione>.apk`; dal telefono Obtainium la aggiunge con l'URL del repository, installa l'app, si
  entra.
- [ ] **C-456 Aggiornamento con Obtainium.** Un secondo tag. Atteso: notifica di Obtainium, **Aggiorna** installa
  sopra senza conflitto di firma; accesso, mappe scaricate e coda offline restano.

## 47. Solo homelab-edge

Riferimento: [docs/produzione.md](docs/produzione.md#prima-installazione), [docs/accesso.md](docs/accesso.md),
[docs/sviluppo.md](docs/sviluppo.md). Travel Planner non ha più Traefik, Authelia, lldap, database e Watchtower suoi:
sono di homelab-edge (2.0), in produzione e in sviluppo. Servono il server, un computer di prova e homelab-edge accanto a
Travel Planner (`/srv/homelab-edge`, `/srv/Travel-planner`).

- [ ] **C-460 Installazione da zero.** Su un computer di prova i passi di
  [Prima installazione](docs/produzione.md#prima-installazione). Atteso: `deploy.sh` trova reti e segreto e arriva a
  `/health/ready`; un solo Traefik, una sola Authelia, un solo PostgreSQL e un solo Watchtower (`docker ps`); il
  primo amministratore di homelab-edge entra e vede la pagina **Utenti**.
- [ ] **C-461 Senza homelab-edge.** Sul computer di prova, homelab-edge fermo (`docker compose down` lì) o
  `HOMELAB_EDGE_DIR` sbagliata, poi `deploy.sh`. Atteso: si ferma prima di avviare con "La rete edge non c'è",
  "La rete homelab-db non c'è" o "Manca il segreto del client", con il comando da lanciare.
- [x] **C-465 Sviluppo con homelab-edge.** Su un PC pulito: clonare Travel Planner e homelab-edge uno accanto
  all'altro, `infra/scripts/auth-dev.sh`, poi API e app. Atteso: `bea` entra, `ospite` vede "account non abilitato";
  senza homelab-edge accanto lo script dice dove clonarlo; senza car-tracking accanto homelab-edge lo salta con un
  avviso.

## 48. Alleggerimento

Riferimento: [docs/funzionalita.md](docs/funzionalita.md#foto-degli-scontrini). Tolti il link a Tricount, la pagina
ricordo, la lettura degli scontrini (ML Kit) e le foto dall'esportazione dei dati.

- [ ] **C-471 App senza Play services.** Installare l'APK della release (Obtainium) su un telefono senza Google Play
  services, se c'è. Atteso: **Scontrino** apre la fotocamera e la foto si allega alla spesa come in C-94.

## 49. Segreti, backup del database e rilasci protetti

Riferimento: [docs/produzione.md](docs/produzione.md#segreti), [docs/backup.md](docs/backup.md#database),
[docs/ci-cd.md](docs/ci-cd.md#rilasci-protetti). Sul server con homelab-edge aggiornato (backup dei database e
controllo di integrità).

- [ ] **C-491 Niente segreti nell'ambiente.** Dopo la prima installazione con `deploy.sh`. Atteso: lo script crea
  `infra/secrets` (`700`, file `644`) con `jwt_signing_key` e `hash_pepper`; `docker inspect travelplanner-api-1
  --format '{{json .Config.Env}}'` non contiene password né chiavi (solo i percorsi `/run/secrets/...`); nei log
  dell'API nessun avviso "arriva dalla configurazione".
- [ ] **C-492 Backup del database.** Dopo la prima notte, pagina Stato del sistema. Atteso: "Backup del database"
  verde con ultimo backup, dimensione e dump conservati; "Backup degli allegati" verde; in `infra/backups` solo
  archivi degli allegati. Con un backup non riuscito in homelab-edge (es. database fermo durante il backup) la voce diventa
  rossa con il messaggio e arriva l'email del monitoraggio di homelab-edge.
- [ ] **C-493 Controllo di integrità.** Dopo il primo controllo settimanale di homelab-edge (o lanciato a mano, sua
  guida). Atteso: "Ultimo controllo di integrità" con la data; con un `last-check.json` finto vecchio di 9 giorni la
  voce è gialla, con `"ok":false` rossa con il messaggio.
- [ ] **C-494 Ripristino del database.** In homelab-edge `python3 database/database.py restore travelplanner <dump>
  --into travelplanner_prova`. Atteso: il database di prova ha i dati del dump, quello in uso non cambia. Poi il
  ripristino vero (API ferma, come in [Backup](docs/backup.md#ripristinare-il-database)): dati al momento del dump,
  l'API riparte.
- [ ] **C-495 Ripristino degli allegati.** `infra/scripts/restore.sh` con un `attachments-*.tar.gz`. Atteso: gli
  allegati tornano.
- [ ] **C-496 File mancante.** `SECRETS_DIR` verso una cartella senza `hash_pepper` (creata a mano, senza
  `deploy.sh`) e `docker compose up -d api`. Atteso: l'API non parte e nel log c'è
  "Security:HashPepperFile: il file /run/secrets/hash_pepper non esiste". Poi ripristinare.
- [ ] **C-498 Segreti nella copia fuori dal server.** In homelab-edge `python3 offsite/offsite.py setup`, poi dopo
  la copia notturna (o lanciata a mano, sua guida) `restic ls latest` nel container `offsite`. Atteso: l'elenco ha
  `infra/secrets/jwt_signing_key`, `hash_pepper` e `photos_api_key` oltre a `infra/backups`; ripristinati in una
  cartella di prova hanno lo stesso contenuto degli originali.
- [ ] **C-497 Rilascio protetto.** Impostazioni di [docs/ci-cd.md](docs/ci-cd.md#rilasci-protetti), poi un tag
  `v*` nuovo. Atteso: `images` e `android` si fermano dopo i test in attesa dell'approvazione; approvati, immagini e
  APK pubblicati. Spostare o cancellare il tag (`git push --force origin <tag>`, `git push origin :<tag>`) viene
  rifiutato; **Run workflow** su `main` ferma i job di pubblicazione; i segreti `ANDROID_*` non sono più tra quelli
  del repository.

## 50. Notifiche push 👥

Riferimento: [docs/notifiche-push.md](docs/notifiche-push.md), [docs/funzionalita.md](docs/funzionalita.md#notifiche-sul-telefono).
Server con un progetto Firebase configurato, due telefoni Android veri con i servizi Google (uno può essere un
browser), un viaggio con entrambi i partecipanti; un browser desktop (Chrome o Firefox) e, se c'è, un iPhone.

- [ ] **C-510 Firebase.** File di Firebase in `infra/secrets` come nella guida, `deploy.sh`. Atteso: nei log
  dell'API `Notifiche push su Android attive (progetto Firebase ...)`. Con un `google-services.json` di un altro
  pacchetto: avviso "Notifiche push su Android spente" e l'API parte lo stesso; sull'app l'interruttore è spento con
  *Non attive su questo server*.
- [ ] **C-511 Accensione su Android.** Nuova versione dell'app, Account → Notifiche del gruppo. Atteso: Android 13+
  chiede il permesso; concesso, in `push_targets` c'è una riga `Fcm` con la lingua dell'app.
- [ ] **C-512 Subito, app chiusa.** App chiusa (scorsa via), schermo spento da almeno 30 minuti; dall'altro
  telefono aggiungere una spesa. Atteso: la notifica arriva entro pochi secondi, sotto il nome del viaggio, nella
  lingua scelta; toccandola si aprono le Spese del viaggio. Tre modifiche di fila al programma: una sola notifica
  che diventa "ha fatto 3 modifiche".
- [ ] **C-513 Doze e rete persa.** Come C-512 dopo una notte con il telefono fermo (o `adb shell dumpsys deviceidle
  force-idle`), poi con 10 minuti di modalità aereo. Atteso: la notifica arriva (annotare il ritardo); dopo la
  modalità aereo arriva al ritorno della rete.
- [ ] **C-520 Contatore dopo il tocco.** Con l'app chiusa, un altro partecipante aggiunge due spese; toccare la
  notifica sul telefono. Atteso: si aprono le Spese del viaggio e il numero sulla voce Notifiche non compare (le
  notifiche del viaggio sono lette), anche dopo un minuto.
- [ ] **C-514 App aperta.** App aperta davanti agli occhi, spesa dall'altro telefono. Atteso: nessuna notifica nella
  tendina, il numero delle non lette sale; con l'app in background (tasto Home) la notifica arriva; riaprendo l'app
  sparisce dalla tendina.
- [ ] **C-515 Browser.** App web su HTTPS, Account → Notifiche nel browser. Atteso: il browser chiede il permesso;
  con la scheda chiusa (browser aperto) una spesa dall'altro telefono fa comparire la notifica di sistema; il clic
  apre l'app sulle Spese. Con la scheda in primo piano non compare. Permesso negato: sotto l'interruttore la
  spiegazione delle impostazioni del sito.
- [ ] **C-516 Lingua.** Cambiare la lingua dell'app in inglese e ripetere C-512. Atteso: notifica in inglese, importo
  "€86.40".
- [ ] **C-517 Spegnere e uscire.** Spegnere l'interruttore sul telefono, uscire dall'account nel browser, poi un
  terzo dispositivo: bloccare l'utente dalla pagina Utenti. Atteso: niente più notifiche su nessuno dei tre; in
  `push_targets` nessuna riga per loro. Uscendo dall'account in modalità aereo la riga resta finché il servizio push
  non risponde che l'iscrizione non esiste più (al primo invio).
- [ ] **C-518 Cosa vede Google.** Con `adb logcat` o un proxy sul server: il messaggio verso FCM contiene solo il
  campo cifrato `c`, nessun nome di viaggio o persona; nei log dell'API nessun token né indirizzo dei dispositivi.
- [ ] **C-519 Senza servizi Google.** Su un telefono senza Google Play services (o l'emulatore senza Play). Atteso:
  accendendo l'interruttore nessun errore bloccante; le notifiche restano nell'elenco dell'app; i promemoria
  funzionano.

## 51. Promemoria dei conti 👥

Riferimento: [docs/funzionalita.md](docs/funzionalita.md#promemoria-dei-conti). Un viaggio finito ieri con tre
partecipanti e una spesa pagata da uno solo, divisa tra tutti; notifiche del gruppo accese su almeno un telefono.

- [ ] **C-520 Primo promemoria.** Il giorno dopo la fine, dopo le 10 (ora del viaggio). Atteso: chi ha pagato riceve
  "Conti ancora aperti: 2 persone ti devono …", gli altri "devi … a …", con gli importi della scheda Spese; toccando
  la notifica si aprono le Spese. Prima delle 10 o il giorno stesso della fine niente.
- [ ] **C-521 Scelta personale.** Nella scheda Spese, sotto *Per pareggiare*, una persona sceglie *Ogni 3 giorni*,
  un'altra *Mai* (una delle due offline). Atteso: gli altri non vedono cambiare niente; dopo 3 giorni il promemoria
  arriva solo alla prima, dopo 7 anche a chi ha lasciato il predefinito, mai a chi l'ha spento.
- [ ] **C-522 Conti che tornano.** Segnare come pagato il rimborso di una persona. Atteso: lei e chi l'ha ricevuto
  (se non ha altri conti aperti) non ricevono più promemoria; a conti chiusi nessuno, e la riga dei promemoria
  sparisce dalla scheda Spese.
- [ ] **C-523 Stato del sistema.** Come amministratore. Atteso: "Promemoria dei conti" tra i lavori periodici, con
  intervallo di 30 minuti e i promemoria inviati nell'ultimo giro.

## 52. Spostamenti porta a porta 👥

Riferimento: [docs/funzionalita.md](docs/funzionalita.md#spostamenti-porta-a-porta). Viaggio di prova "Spagna" di
quattro giorni con tre partecipanti (Anna, Bruno, Carla): alloggi a Barcellona, Madrid e nelle Asturie, spostamenti
Barcellona → Madrid in treno, Madrid → Oviedo in auto, ritorno in aereo. L'andata da casa: Anna in auto con
parcheggio e navetta, Bruno in treno, ritrovo al volo. Servizi di percorso attivi dove indicato. (I codici C-520–C-523
sono già della §51: questa sezione parte da C-530.)

- [ ] **C-530 Andata porta a porta.** Anna imposta la Casa in Account; crea l'andata: auto da Casa al parcheggio
  (solo Anna), sosta "Lascia l'auto al parcheggio" con navetta, volo; Bruno aggiunge la sua tratta in treno fino
  all'aeroporto. Atteso: il volo è il ritrovo, ognuno vede "Uscire alle …" con il proprio orario, l'auto parte il
  più tardi possibile per essere in aeroporto 2 ore prima (navetta compresa).
- [ ] **C-531 Casa riservata.** Bruno e Carla aprono il viaggio (web e Android) e il calendario in abbonamento.
  Atteso: vedono "Casa di Anna" e "Anna parte da casa alle …", mai indirizzo, coordinate o la linea della tratta
  sulla mappa; Bruno non può scegliere la Casa di Anna per una tratta sua, ma può modificare le note della tratta
  di Anna lasciandola com'è.
- [ ] **C-532 Treno tra due città.** Giornata a Barcellona con tre tappe e il treno per Madrid del pomeriggio.
  Atteso: il blocco sta dopo l'ultima tappa, la tratta verso l'hotel (o la stazione) arriva entro l'ora in cui
  uscire; allungando una tappa compare l'avviso "Si arriva … dopo l'ora consigliata"; la sera la giornata finisce
  all'hotel di Madrid.
- [ ] **C-533 Spostamento tra le tappe.** Trascinare il blocco del treno dopo la prima tappa e aggiungere una tappa
  a Madrid dopo. Atteso: la tappa di Madrid parte dalla destinazione del treno dopo l'arrivo; spostando o
  eliminando la tappa prima il blocco resta al suo posto; *Rimetti al posto predefinito* lo riporta in fondo.
- [ ] **C-534 Viaggio in auto senza biglietti.** Madrid → Oviedo solo in auto con il giorno indicato, dopo due
  tappe. Atteso: si parte quando finisce l'ultima tappa; aggiungendo una partenza fissa alle 15 gli orari
  seguono quell'ora; con OpenTripPlanner/Valhalla spenti la durata è stimata e l'app lo dice.
- [ ] **C-535 Coincidenze e ritardo.** Ritorno con scalo: due voli a 45 minuti uno dall'altro. Atteso: avviso di
  coincidenza stretta; indicando 40 minuti di ritardo sul primo volo partenza e arrivo slittano e l'avviso
  peggiora; con i mezzi pubblici prima del volo OpenTripPlanner cerca "arrivo entro".
- [ ] **C-536 Anticipi del viaggio.** Da *Spostamenti* → *Anticipi* portare l'anticipo dei voli a 90 minuti; poi
  su una tratta l'anticipo a 60. Atteso: tutti gli orari prima dei voli si spostano subito per tutti (in tempo
  reale), quello della tratta vale solo lì; chi può solo vedere legge i valori ma non li cambia.
- [ ] **C-537 Treno notte.** Treno che parte alle 22 e arriva alle 8:30. Atteso: chiude la prima giornata, apre la
  seconda dalla stazione d'arrivo, con "Si comincia alle …, dopo l'arrivo".
- [ ] **C-538 Oggi, promemoria e widget.** Il giorno del ritorno, su Android con i promemoria accesi. Atteso: in
  *Oggi* i propri passi e "Uscire alle …"; promemoria prima dell'ora in cui uscire (solo a chi fa lo spostamento);
  il widget mostra l'ora in cui essere alla partenza e, durante il volo, l'ora d'arrivo nell'ora del luogo.
- [ ] **C-539 Offline.** In modalità aereo cambiare la prenotazione di un volo e il titolo dello spostamento, poi
  provare a cambiare l'orario. Atteso: i dettagli entrano in coda e arrivano al ritorno della rete; l'orario chiede
  la connessione.
- [ ] **C-540 PDF, calendario, copia e date.** Esportare PDF e .ics, copiare il viaggio all'anno dopo, spostare le
  date di una settimana. Atteso: nel PDF i blocchi nelle giornate e l'elenco delle tratte con prenotazioni; nel
  calendario un evento per spostamento da quando uscire a quando si è liberi; nella copia solo le tratte di tutti,
  senza prenotazioni; con le date nuove gli spostamenti restano agli stessi orari locali.
- [ ] **C-541 Dove ho lasciato l'auto.** All'andata, sulla sosta al parcheggio, Anna scrive tariffa, piano, posto,
  ticket e indicazioni e fa una foto con il telefono in modalità aereo. Atteso: i dati si salvano anche senza rete,
  la foto parte al ritorno della connessione; nella sosta per riprendere l'auto del ritorno (anche aggiunta da
  Bruno) si leggono piano, posto, indicazioni e la foto si apre; nel calendario il parcheggio ha tariffa e posto.
- [ ] **C-542 Noleggio.** All'arrivo a Oviedo ritiro dell'auto a noleggio con prenotazione e orari dello sportello;
  al ritorno la riconsegna. Atteso: la riconsegna propone il ritiro e ne mostra prenotazione e orari.
- [ ] **C-543 Crea il ritorno.** Dall'andata di Anna, *Crea il ritorno* l'ultimo giorno. Atteso: tratte rovesciate
  fino alla Casa di Anna (solo sua), il volo "Orari da completare" con una durata stimata, il ritiro dell'auto che
  rimanda al parcheggio dell'andata; completati orari e numero, il ritorno si mette alla fine della giornata. Poi un
  secondo ritorno scrivendo già ore e numero del volo nel dialogo: il volo nasce completo; con una sola ora il dialogo
  chiede l'altra; con treno e volo i campi non compaiono.
- [ ] **C-544 Procedura e modelli rapidi.** Carla crea Madrid → Oviedo con il modello "Treno + volo" e poi un nuovo
  spostamento con la procedura (volo, auto e parcheggio da casa, navetta all'arrivo), scrivendo già giorno, ore e
  numero del volo (arrivo il giorno dopo). Atteso: con il treno la Casa non si propone; con una sola ora la procedura
  chiede anche l'altra; le tratte proposte sono quelle scelte e il volo non è "da completare", con gli orari in ora
  locale e lo spostamento nel giorno della partenza; senza orari il volo resta da completare; la volta dopo la
  procedura riparte dall'ultima scelta (sul web e su Android separatamente).
- [ ] **C-545 Spesa da una tratta.** Dal biglietto del volo e dal parcheggio *Aggiungi come spesa*, importo a mano,
  anche offline. Atteso: descrizione, categoria Trasporti, giornata e chi viaggia già scritti; la spesa entra nei
  saldi e l'editor mostra "Spesa segnata"; eliminando lo spostamento la spesa resta.
- [ ] **C-546 Ritardo con avviso.** Il giorno del volo, dal telefono di Anna, *Indica un ritardo* di 30 minuti sul
  volo e poi di 50. Atteso: Bruno e Carla ricevono una sola notifica push aggiornata ("… in ritardo di 50 min:
  arrivo a … alle …", con la propria destinazione) e non "ha modificato il programma"; le tappe dopo si spostano;
  il treno personale di Bruno in ritardo avvisa solo Bruno; *In orario* manda "di nuovo in orario".
- [ ] **C-547 Passo per passo.** Il giorno del volo, su Android, Anna e Bruno seguono *Oggi*: spuntano i propri passi
  (Anna anche in modalità aereo). Atteso: il passo attuale ha *Naviga* verso il posto giusto (parcheggio, aeroporto);
  lo stato del ritrovo dice "Anna: al ritrovo dalle …" sul telefono di Bruno in tempo reale; nessuna notifica "ha
  modificato il programma"; la spunta fatta offline arriva al ritorno della rete con l'ora vera.
- [ ] **C-548 Check-in, imbarco e navetta.** Volo con check-in online 24 ore prima e link; parcheggio con navetta.
  Atteso: promemoria all'apertura del check-in, prima della navetta e prima dell'imbarco (nell'ora del luogo); in
  *Oggi* il pulsante del check-in compare solo quando è aperto e apre il sito della compagnia.
- [ ] **C-549 Bagagli.** Franchigia "1 bagaglio a mano 8 kg" sul volo. Atteso: si legge nella lista Bagagli e in
  *Oggi*; con un volo la proposta dei liquidi in busta, che sparisce una volta aggiunta.
- [ ] **C-550 Documenti.** In Account Carla segna una carta d'identità che scade a metà viaggio; si aggiunge una tappa
  a Londra. Atteso: negli Spostamenti e nei Bagagli gli avvisi della scadenza e del passaporto per Londra (solo a
  Carla); aggiunto un passaporto valido resta solo la carta; nessun numero richiesto; "Esporta i miei dati" contiene
  i documenti; eliminando l'account spariscono.
- [ ] **C-551 Fuso e jet lag.** Viaggio con una giornata a Lisbona e una a New York. Atteso: "Fuso orario: −1 h" a
  Lisbona, "−5 h" più il consiglio per il jet lag a New York, nel programma e in *Oggi*; la prima giornata rispetto
  alla Casa.
- [ ] **C-552 Widget passo per passo.** Durante il volo il widget mostra "Volo …" con l'arrivo nell'ora del luogo,
  poi il passo dopo (mezzi fino all'hotel).

## 53. Scelta del server

Riferimento: [docs/android.md](docs/android.md#scelta-del-server). Servono il telefono con l'APK della release e due
installazioni di Travel Planner (la seconda anche di sviluppo).

- [ ] **C-560 Primo avvio.** App appena installata. Atteso: chiede il server; un indirizzo inventato, uno di un altro
  sito e uno con `http://` danno tre messaggi diversi; con il dominio giusto (senza `https://`) si arriva all'accesso,
  che mostra il server, e si entra.
- [ ] **C-561 Cambio di server.** Dentro l'account, con notifiche del gruppo, promemoria, widget e una mappa scaricata:
  **Server → Cambia**. Atteso: l'app si riavvia sull'accesso del server nuovo; niente viaggi, mappe né promemoria del
  vecchio, il widget invita ad accedere, lingua e tema restano; sul vecchio server la sessione è chiusa e le notifiche
  non arrivano più; entrati nel nuovo, le notifiche del gruppo si accendono e arrivano (altro progetto Firebase).
- [ ] **C-562 Modifiche in coda.** In modalità aereo una modifica, poi rete e server attuale fermo, e si cambia server.
  Atteso: avviso delle modifiche che andranno perse, poi del server che non risponde; annullando non cambia niente.
- [ ] **C-563 App chiusa.** Con i promemoria accesi e l'app chiusa da mezz'ora. Atteso: promemoria e widget seguono le
  modifiche fatte dal web sul server scelto.
- [ ] **C-564 Uscita.** **Esci** con una mappa scaricata. Atteso: rientrando il viaggio la propone da scaricare; il
  server resta quello.
- [ ] **C-565 Komi Store.** Con la prima pre-release: incollare nella ricerca l'indirizzo del repository, scegliere
  **Pre-release** e installare; attivare **Include betas**. Atteso: la pre-release dopo viene proposta e si installa
  sopra la precedente; pubblicata la versione stabile, l'app esce cercando "Travel Planner" e propone l'aggiornamento.

## 54. Correzioni prima della 1.0.0

Quello che i test non possono provare: telefono vero, server vero, servizi esterni.

- [ ] **C-570 Uscita senza rete.** Telefono con le notifiche del gruppo accese: modalità aereo, **Esci**, rete di nuovo
  attiva, un altro partecipante modifica un viaggio. Atteso: nessuna notifica sul telefono; con l'app riaperta il
  dispositivo sparisce dal server.
- [ ] **C-571 Sessione scaduta con modifiche in coda.** 👥 Una spesa in modalità aereo, intanto l'amministratore blocca e
  sblocca l'account; rete di nuovo attiva. Atteso: l'app chiede di rientrare; rientrando la stessa persona la spesa
  parte, un'altra persona non la vede.
- [ ] **C-572 Promemoria con l'app chiusa.** Promemoria e notifiche del gruppo accesi, app chiusa: arrivano alcune push
  mentre passa il controllo dei 15 minuti. Atteso: niente promemoria persi né doppi; spenti, restano spenti.
- [ ] **C-573 Pioggia nei viaggi lunghi.** Viaggio di un mese che comincia oggi, con una tappa all'aperto tra 15 giorni.
  Atteso: previsioni e segni di pioggia ci sono in tutte le giornate previste.
- [ ] **C-574 Immich.** Foto e video dall'app con Immich vera; un SVG aggiunto all'album da Immich; un partecipante
  bloccato e uno tolto dal viaggio. Atteso: le foto stanno nella giornata giusta, l'SVG non esegue niente, l'album non è
  più condiviso con chi è bloccato o tolto.
- [ ] **C-575 Nome utente in lldap.** Entrati in lldap come utente normale, provare a cambiare il proprio nome utente.
  Atteso: non si può (Travel Planner lo usa per ricollegare l'account).
- [ ] **C-576 Indirizzo fisso di Traefik.** Sul server, aggiornato homelab-edge e rifatta la rete `edge` (sua guida,
  "Indirizzo fisso di Traefik"): `deploy.sh`, poi 21 tentativi di accesso in un minuto dalla rete mobile. Atteso:
  `deploy.sh` non si ferma sull'indirizzo; il telefono riceve 429, un computer su un'altra rete entra.
- [ ] **C-577 Segreto cambiato.** Riscrivere `infra/secrets/photos_api_key` e lanciare `deploy.sh`. Atteso: "I segreti
  sono cambiati dall'ultimo avvio: ricreo l'API"; rilanciandolo la scritta non c'è più.
- [ ] **C-578 Aggiornamento senza dump.** Fermare `database-backup` di homelab-edge per una notte in cui esce una
  versione. Atteso: l'API resta alla versione di prima e nel log di Watchtower l'aggiornamento è saltato; la notte dopo,
  con il dump, si aggiorna.
- [ ] **C-579 Rilascio.** Con il prossimo tag `-rc.N`. Atteso: `android` compila senza firma, chiede l'approvazione,
  firma e controlla il certificato; `images` pubblica solo il tag esatto.

## 55. Carte d'imbarco e condivisione da Android

Servono carte d'imbarco vere: i test usano file costruiti apposta.

- [ ] **C-580 Carte vere.** Il `.pkpass` di almeno tre compagnie diverse, da **Spostamenti → Da una carta d'imbarco**.
  Atteso: aeroporti, volo, giorno, prenotazione e posto giusti; l'ora di partenza giusta o segnalata come da
  controllare. Annotare compagnia e campi mancanti (mai allegare il file: contiene nome e codice a barre).
- [ ] **C-581 Completare un biglietto.** Con il volo già nel viaggio, senza orari. Atteso: "Completa Volo ..." già
  scelto; dopo il salvataggio luoghi e note di prima ci sono ancora.
- [ ] **C-582 Due persone, due posti.** 👥 Ognuno legge la propria carta dello stesso volo. Atteso: un solo biglietto
  con i due posti; il file è tra i documenti solo di chi ha acceso la spunta.
- [ ] **C-583 Condividere la carta.** Dal telefono, da email, File e app della compagnia. Atteso: Travel Planner è nel menu
  Condividi e apre il foglio, sia ad app chiusa sia aperta.
- [ ] **C-584 Condividere un luogo.** Da Google Maps: un ristorante, un punto tenuto premuto sulla mappa, un elenco.
  Atteso: il ristorante con nome (posizione o risultati della ricerca), il punto con la posizione, l'elenco con un
  messaggio che invita a cercare per nome.
- [ ] **C-585 Condividere senza accesso.** Uscire dall'account, condividere un link, entrare. Atteso: il foglio si apre
  dopo l'accesso. Uscire e rientrare con un altro account: non compare niente.
- [ ] **C-586 Link brevi spenti.** `RESOLVE_SHORT_LINKS=false` e `deploy.sh`. Atteso: un link breve con il nome accanto
  si cerca per nome, uno da solo dà il messaggio.

## 56. Cronologia e tappe eliminate

Riferimento: [docs/funzionalita.md](docs/funzionalita.md#cronologia-e-tappe-eliminate).

- [ ] **C-590 Annulla.** Sul telefono si elimina una tappa con note, un voto, una spesa e un documento collegati, poi
  **Annulla** nel messaggio. Atteso: la tappa torna al suo posto con tutto; il messaggio sparisce da solo dopo 8 secondi.
- [ ] **C-591 Recupero.** 👥 Una persona elimina una tappa, un'altra la recupera da **Cronologia → Tappe eliminate**.
  Atteso: torna subito anche sul telefono della prima; chi può solo vedere non ha il pulsante **Recupera**.
- [ ] **C-592 Cronologia.** 👥 In due: tappa aggiunta, spostata, giornate scambiate, spesa modificata, poi un voto e una
  voce di diario. Atteso: ogni modifica ha autore e ora giusti; voto e diario non ci sono.
- [ ] **C-593 Senza rete.** Cronologia già aperta una volta, poi modalità aereo; si elimina una tappa. Atteso: niente
  **Annulla** nel messaggio, la cronologia mostra l'ultima letta e **Recupera** è spento; tornata la rete la tappa
  eliminata compare nell'elenco.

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
| 2026-12-01 | C-440, C-441, C-443 (prova locale), C-447 (parziale) | corretto | Prima del server, su Windows con Docker Desktop: copia del compose di produzione standalone su `*.edge.localhost` (certificato di prova dato a Traefik), dati di accesso "della M42" (quelli di sviluppo di prima) in `infra/data/authelia`. `authelia-setup.sh` li ha spostati nel kit (segreti e database di Authelia identici); `bea` entra con la password di prima e registra la passkey (codice da Mailpit), `ospite` vede "non è abilitato"; Traefik → Caddy → API: HSTS, `Permissions-Policy`, zstd, fallback dell'app, 404 dell'API, `/r/`, calendario, WebSocket di SignalR (handshake riuscito); `X-Forwarded-For` falso scartato da Traefik. Trovato: il kit 1.1.0 chiudeva a 600 il segreto del client, illeggibile per l'API sul server: kit 1.1.1 (644 in cartella 700). Su Docker Desktop un file montato dalla cartella dei segreti non si legge da un utente non root: nella prova `OIDC_CLIENT_SECRET_FILE` su una copia (sul server Linux non serve). Da ripetere sul server. |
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
| 2026-11-30 | C-283 | ok (emulatore) | Partenza alle 18:55 e tappa a orario fisso alle 19:09 (12 min a piedi): promemoria alle 18:25 e 18:27 con anticipo 30, testi "Setting off in 30 min" e "Leave for Museo Egizio in 30 min". |
| 2026-12-01 | C-410 (sviluppo) | ok | Immich 3.4.2 di sviluppo, utente di servizio amministratore (solo in sviluppo): all'avvio gli album di due viaggi rinominati in `5 - …` e `7 - …`, foto adottate con descrizione e tag e spostate nella cartella dell'album; un file salvato in `trips/<id>/` spostato in `Documents/` e la cartella vecchia tolta. |
| 2026-12-01 | C-412, C-413 (sviluppo) | corretto | Descrizione, tag e posizione ricavata giuste, ora non spostata. Mettendo descrizione e tag anche via API subito dopo il caricamento Immich ne perdeva alcuni (due letture dei metadati insieme mentre sposta il file): ora al caricamento bastano il file XMP e un ricontrollo dopo un minuto. |
| 2026-12-01 | C-414, C-415 (sviluppo) | corretto | Con più modifiche per foto nello stesso giro (anche eliminare un tag riscrive l'XMP) Immich perdeva descrizione, tag, data e posizione di alcune foto e lasciava file `.xmp_exiftool_tmp`; l'apostrofo diventava `&#x27;` nel percorso. Ora una modifica per foto a giro e controllo dello stato reale: due rinomine del viaggio e una della tappa osservate ogni 15 s per 5 minuti, nessuna perdita; foto rovinate prima della correzione riparate (tranne l'ora di una foto senza GPS, persa con il suo XMP). |
| 2026-12-01 | C-417 (sviluppo) | ok | Viaggio "Prova M37: Torino": `11 - Prova M37 Torino/Receipt/scontrino bar (…).jpg` e `Documents/Biglietto treno (…).pdf`, seguiti in quattro rinomine (`d’inverno`, `+ dintorni`); eliminando il viaggio la cartella sparisce. |
| 2026-12-02 | C-450, C-453 (prova locale) | corretto | Compose di produzione standalone su Docker Desktop (progetto a parte, porta del database aperta solo nella prova perché la rete `db` è interna): `init.sh` crea `travelplanner` non superutente, proprietario del database chiuso agli altri, con PostGIS; l'API con quell'account applica le 26 migrazioni; backup, volume nuovo e `restore.sh` riportano i dati, tabelle dell'account dedicato. Controllo di salute del backup: sano, non sano con l'esito vecchio di due giorni o fallito. Trovato: `restore.sh` e `deploy.sh` leggevano `.env.production` con `source` e si fermavano su `WATCHTOWER_SCHEDULE=0 0 4 * * *` e `EDGE_NAME=Travel Planner` dell'esempio: ora `infra/scripts/lib/env.sh` lo legge come docker compose. Da ripetere sul server. |
| 2026-12-02 | C-465 (prova locale) | ok | Su Windows con Travel Planner, homelab-edge e car-tracking clonati uno accanto all'altro: `auth-dev.sh` lancia `kit/dev.sh` di homelab-edge, che crea i client di Travel Planner, Immich e car-tracking; l'API di sviluppo legge certificato e segreto da `homelab-edge/kit/data/dev/secrets`; accesso simulato (password, senza browser): `bea` torna con `login_code`, `ospite` con `access_denied`. Compose di produzione validato con le reti esterne `edge` e `homelab-db`. Da ripetere su un PC pulito (senza car-tracking) e sul server (C-460–C-463). |
| 2026-12-02 | C-465 | ok | Cloni nuovi di Travel Planner (ramo della M45) e homelab-edge in una cartella a parte, senza car-tracking: senza homelab-edge `auth-dev.sh` si ferma con "homelab-edge non trovato in ...: clonalo accanto a Travel-planner"; con homelab-edge crea configurazione, segreti, gruppi e utenti da zero e salta car-tracking con "Non trovato, saltato" (ripetuto a ogni passo di `edge.py`, solo estetico); l'API del clone legge certificato e segreto dal clone di homelab-edge, `bea` torna con `login_code`, `ospite` con `access_denied`. Immagini Docker già scaricate; app non avviata (C-442/C-443 la provano). |
| 2026-12-05 | C-370, C-371 (sviluppo) | ok | Dopo il codice monouso legato all'app (`app_challenge`): app di `main` con Authelia 4.39 e lldap 0.6 di sviluppo. Web: Chrome guidato da Playwright, build web servita a parte, `oidc/start` con `challenge`, password, `exchange` 200, dentro su *I tuoi viaggi*, nessun `login_code` nell'indirizzo, verificatore tolto da `sessionStorage`, cookie `tp_refresh` `HttpOnly`/`Secure`/`SameSite=Strict` su `/api/auth`; ricaricando si resta dentro; `ospite` torna al login con "non è abilitato"; nel log dell'API nessun codice né token. Android: APK di debug sull'emulatore (Android 15) con `adb reverse` di API e Authelia, scheda di Chrome con l'avviso del certificato autofirmato di sviluppo, password, ritorno con `travelplanner://auth`, dentro; dopo un riavvio forzato dell'app ancora dentro. Passkey non provata. Da ripetere sul server con il certificato vero. |
| 2026-12-06 | C-233 (emulatore) | corretto | Emulatore Android 15, API e Authelia di sviluppo, Immich 3.4.2 di sviluppo; video di prova di 268 MB (2 minuti, Full HD) e un file da 320 MB. Il primo invio è fallito per un difetto trovato qui: con Immich 3.4 l'allineamento dei partecipanti provava a togliere dall'album l'utente di servizio (proprietario), Immich rispondeva 400 e foto e caricamenti davano 503 (corretto, `94f20e3`). Il video era rimasto nella coda (spostato dalla cache, non letto in memoria) ed è partito da solo all'API riaccesa: in Immich 268.695.889 byte, 2 minuti, data dello scatto dai metadati. Secondo invio diretto: 200 in 8,8 s, Immich lo riconosce come doppione. Memoria dell'app piatta durante l'invio (heap Java ~12 MB), copie in `cache/picked` cancellate dopo l'invio; il file da 320 MB non parte, messaggio "1 video is over 300 MB and was not uploaded". Accesso vero: Authelia manda `preferred_username` (`bea` salvato); con l'identificativo cambiato a mano (Authelia persa) l'account si ricollega per nome utente. Nome del file in Immich dato dal selettore di Android (`1000000021.mp4`), non quello originale. Da ripetere sul telefono vero con la rete mobile. |
| 2026-12-06 | C-233 (emulatore) | corretto | Nome del file: il selettore di Android dà solo l'identificativo (`1000000021.mp4`); ora l'app lo sostituisce con un nome come quelli della fotocamera dalla data dello scatto. Video di 5 s scelto dall'emulatore: in Immich `VID_20270306_174210.mp4`, ora del telefono. |
| 2026-12-06 | C-530, C-531, C-550 (emulatore) | ok | Emulatore Android 15 (Bea, app in italiano), API e Authelia di sviluppo, l'amministratore simulato dall'API; viaggio di prova Roma → Lisbona (oggi) → New York. Bea imposta la Casa in Account (Piazza Bologna) e una carta d'identità che scade l'8 dicembre; l'amministratore non può creare una tratta dalla Casa di Bea ("Puoi scegliere solo la tua Casa"), Bea sì: auto da casa e parcheggio solo suoi, taxi da Termini solo dell'amministratore, ritrovo ai controlli. Nella risposta dell'amministratore la tratta parte da "Casa" senza nome del posto né coordinate. Negli Spostamenti e nei Bagagli di Bea: "Per New York JFK (Stati Uniti) serve il passaporto" e la carta che scade prima della fine del viaggio; nessun numero chiesto. |
| 2026-12-06 | C-547 (emulatore) | ok | Oggi: "Uscire alle 16:22", 0 di 5 passi (non il taxi dell'altro), passo attuale con Naviga, check-in online aperto, franchigia, ritrovo "Tu: in arrivo · Admin Viaggi: in arrivo". Spunta dell'auto in modalità aereo (e senza API): "Sei offline, 1 da inviare", passo attuale sul parcheggio; tornata la rete il server ha l'ora vera della spunta (15:58:20, inviata alle 15:59:50) e l'amministratore non riceve "ha modificato il programma". |
| 2026-12-06 | C-538, C-548, C-552 (emulatore) | corretto | Promemoria accesi: navetta alle 17:05 (navetta alle 17:20), imbarco alle 18:35 (volo delle 19:30), giornata di Lisbona alle 9:30 CET (le 9 di Lisbona), uscita per New York alle 8:04 CET, imbarco a Lisbona alle 11:05 CET (10:05 locali), giornata di New York alle 14:30 CET: tutti nell'ora del luogo. Trovato: il widget usava orari e tratte del gruppo, quindi Bea vedeva "parte 17:30" (il ritrovo) invece della sua uscita delle 16:22 e nessun passo fino ai controlli; corretto (`9b6ac1a`), ora "parte 16:22", poi auto, parcheggio, controlli, volo con l'arrivo alle 21:35 di Lisbona e mezzi fino all'hotel. Corretti anche "Tu · guida Tu" (ora "guidi tu") e il testo dei promemoria, che non citava gli spostamenti. Notifiche vere all'ora indicata e widget sulla schermata non visti: da ripetere sul telefono. |
| 2026-12-06 | C-541, C-543, C-545, C-546, C-549 (emulatore) | ok | Sosta al parcheggio: piano -2, posto B14, ticket 0042 e foto dalla fotocamera (`auto-20261206-161704.jpg`, collegata alla sosta); il "Riprendi l'auto" del ritorno rimanda a quel parcheggio. *Crea il ritorno* con ore e numero nel dialogo (18:00 Lisbona → 22:00 Roma, TP 842): il volo nasce completo, ritorno ancorato dopo la tappa del 9. *Indica un ritardo* +30 sul volo: tratte spostate (uscita di Bea alle 16:52), "In ritardo di 30 min", all'amministratore `JourneyDelayed` con arrivo all'hotel alle 23:15. *Aggiungi come spesa* dal volo: Trasporti, giornata e divisa tra tutti, "Spesa segnata: 189,00 €" sulla tratta (il cursore va sulla descrizione, non sull'importo). Bagagli: franchigie di andata e ritorno e "Liquidi in busta" aggiunti con un tocco, poi la proposta sparisce. In sviluppo ogni modifica impiega 5–10 s: OpenTripPlanner configurato su `localhost:8090` ma spento, e su Windows ogni connessione rifiutata costa ~4 s prima della stima. |
| 2026-12-06 | C-532, C-533, C-534, C-535, C-536, C-537, C-540, C-542 (sviluppo ed emulatore) | ok | Viaggio "Collaudo Spagna" dall'API (amministratore) con Bea sul telefono, Valhalla e OpenTripPlanner di sviluppo accesi (la Spagna è fuori zona: stime). Treno Barcellona → Madrid dopo tre tappe: blocco in fondo, in stazione alle 15:19 per le 15:50, la sera all'Hotel Prado; Casa Batlló a 5 ore: sul telefono "Si arriva 1 h 51 dopo l'ora consigliata per lo spostamento". Blocco dopo la prima tappa: la tappa dopo parte da Atocha dopo l'arrivo; eliminata la tappa prima resta in testa; *posto predefinito* lo riporta in fondo. Auto Madrid → Oviedo senza biglietti: parte alla fine del Retiro (12:15), stima segnata; partenza fissa alle 15:00 rispettata, 6 h 26 con la nuova stima. Coincidenza di 45 min stretta (minima 60), con 40 min di ritardo 5 min e sul telefono "Coincidenza di soli 5 min", "Orari da controllare". Anticipo dei voli 90: uscita dalle 7:52 alle 8:22, 60 sulla tratta: 8:52; Bea in sola lettura vede gli anticipi disattivati e l'API risponde 403. Treno notte: chiude il 13, il 14 comincia da Paris Gare de Lyon, con l'inizio alle 8 "Si comincia alle 08:30, dopo l'arrivo" (arrivata in tempo reale). PDF con spostamenti e prenotazioni, .ics con un evento per spostamento da quando uscire a quando si è liberi, copia all'anno dopo senza prenotazioni né ritardi, date spostate di una settimana agli stessi orari locali. Riconsegna del noleggio: propone il ritiro con prenotazione EUR-77 e orari 07-23. |
| 2026-12-06 | C-531 (sviluppo, web) | corretto | Amministratore su Chrome (Playwright) e dall'API: la tratta di Bea parte da "Casa" senza nome, coordinate né linea; nel suo calendario in abbonamento nessuna traccia della casa; può cambiare le note della tratta di Bea lasciandola com'è (200), non usare la sua Casa per un taxi suo (400). Trovato: il primo giorno, senza la notte prima, la giornata partiva dall'alloggio di stasera (Lisbona) anche con lo spostamento da Roma, e calcolava 532 ore a piedi fino a Roma Termini ("arrivo dopo 21 giorni"); corretto (`524556c`), ora la giornata comincia dallo spostamento. |
| 2026-12-06 | C-539, C-544 (emulatore) | corretto | In modalità aereo cambiati titolo dello spostamento e prenotazione del volo: entrano subito, arrivano al server al ritorno della rete; cambiare il giorno del volo chiede la connessione. Procedura dal modello "Treno + volo": con il treno la Casa non si propone (propone l'alloggio della notte prima come stazione, da cambiare), con una sola ora chiede l'altra, volo TP 1940 creato completo dalle 18:00 alle 9:00 del giorno dopo, il treno di avvicinamento resta da completare. Corretti: l'errore della procedura (e di ritorno e tratta) restava sotto i campi, invisibile sul telefono (`bd7534a`); il messaggio senza rete non diceva che anche gli spostamenti si cambiano offline (`1e5b795`). Trovato anche "Carta d'identità ... è scaduto" (C-550), ora "ha superato la scadenza". |
| 2026-12-06 | C-538, C-548, C-552 (emulatore, dal vivo) | corretto | Alle 20 durante il volo TP 841 il widget sulla schermata mostra "Andata · Volo TP 841 · 22:05 arrivo" (ora di Lisbona, con il ritardo). Trovato: la navetta (17:35) era sparita dalla tendina e l'imbarco delle 19:05 non era mai arrivato, perché ogni risincronizzazione cancellava i promemoria non più futuri (anche quelli mostrati, e senza allarmi esatti quelli non ancora consegnati); corretto (`89495b2`). Verifica: volo di prova alle 21:30, promemoria "Imbarco a breve: Volo AZ 2099 — Imbarco verso le 20:50, partenza alle 21:30" alle 20:35:03, ancora sulla tendina dopo una modifica al viaggio e il ritorno in primo piano dell'app. |
| 2026-12-23 | C-560, C-561 (emulatore, parziali) | ok | APK di rilascio `1.0.0-rc.1` (firma di debug), API e Authelia di sviluppo: `bea` sceglie il server ed entra dalla pagina vera, crea un viaggio, lo rilegge a server spento e app riaperta, importa un GPX dal selettore di file; indirizzo con `http://` e sito che non è Travel Planner danno messaggi diversi. Cambio di server: l'app si riavvia sull'accesso e il server nuovo non riceve token del vecchio (due server finti). Restano da provare sul telefono: widget, mappe scaricate, notifiche con un altro progetto Firebase. |
| 2026-12-29 | C-583, C-584, C-585 (emulatore, parziali) | ok | Emulatore Android 15, app di prova con dati finti (senza server): `.pkpass` costruito apposta condiviso dalla vera app File con Travel Planner aperto in background: compare nel menu Condividi, si sceglie il viaggio, il foglio riconosce il volo TP 841 già presente e lo completa; una sola istanza dell'app e copia in `cache/incoming` cancellata. Testo con un link ad app chiusa: il foglio del luogo si apre; senza accesso si vede la pagina di accesso e il foglio si apre appena entrati. Un file illeggibile dà il messaggio. Restano da provare carte vere, Google Maps vero e il server. |
