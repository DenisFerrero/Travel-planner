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

Prerequisiti: VPS con Docker, dominio con record A/AAAA, porte 80/443 aperte, SMTP con SPF e DKIM.
Riferimento: [docs/produzione.md](docs/produzione.md).

- [ ] **C-01 Prima installazione.** `infra/.env.production` da `.env.production.example` (segreti generati con
  `openssl rand -base64 48`), poi `infra/scripts/deploy.sh`.
  Atteso: lo script termina con `/health/ready` raggiungibile; certificato HTTPS valido sul dominio.
- [ ] **C-02 Configurazione sbagliata.** Lasciare un segreto di sviluppo o togliere `SMTP_HOST` e riavviare l'API.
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

- [ ] **C-10 Primo amministratore.** Entrare con `ADMIN_EMAIL`. Atteso: codice a 6 cifre via email entro un
  minuto, non in spam (controllare SPF/DKIM se ci finisce); accesso riuscito.
- [ ] **C-11 Invito.** Dalla pagina Utenti creare l'account dell'altra persona. 👥 Atteso: riesce ad entrare
  con la propria email; un'email non invitata non riceve codici e non ottiene informazioni su chi è iscritto.
- [ ] **C-12 Codice sbagliato e scaduto.** Atteso: messaggio chiaro; dopo 5 tentativi o 10 minuti serve un codice
  nuovo.
- [ ] **C-13 Sessione.** Chiudere e riaprire browser e app dopo un giorno. Atteso: si resta dentro (cookie
  HttpOnly sul web, archivio sicuro su Android). Uscita dall'account: i dati salvati sul telefono spariscono.

## 4. Luoghi e collezioni

- [ ] **C-20 Ricerca self-hosted.** Cercare "Mole Antonelliana", un ristorante di Torino, un indirizzo.
  Atteso: risultati rapidi e pertinenti, con orari, sito e telefono quando OpenStreetMap li ha.
- [ ] **C-21 Riserva.** Cercare un luogo fuori dal dump (es. "Tour Eiffel"). Atteso: risultati dall'istanza di
  riserva. Annotare i casi in cui l'istanza locale risponde con risultati poco pertinenti al posto della riserva
  (limite noto).
- [ ] **C-22 Collezioni e tag.** Creare due collezioni, assegnare tag, filtrare. Atteso: i luoghi sono solo
  dell'utente che li ha salvati.
- [ ] **C-23 Lingua dei nomi.** Con l'app in inglese cercare "Turin". Atteso: nomi in inglese dove esistono.

## 5. Viaggi, giornate, pernottamenti

- [ ] **C-30 Viaggio a Torino.** Creare un viaggio di 3 giorni. Atteso: una giornata per data.
- [ ] **C-31 Tappe.** Aggiungerle da luoghi salvati e da ricerca, riordinare trascinando (anche dal telefono),
  spostarne una in un'altra giornata. Atteso: orari ricalcolati a cascata.
- [ ] **C-32 Avvisi.** Una tappa con orario fisso irraggiungibile e una fuori orario di apertura.
  Atteso: entrambe segnalate.
- [ ] **C-33 Pernottamenti.** Aggiungere un alloggio per due notti. Atteso: le giornate partono e tornano
  all'alloggio; si può scegliere un altro punto.
- [ ] **C-34 Zone coperte.** Aggiungere una tappa fuori da Torino (es. Milano). Atteso: avviso sopra il programma
  con il nome del luogo; si può nascondere.

## 6. Tratte

- [ ] **C-40 A piedi, bici, auto.** Su tappe a Torino. Atteso: percorsi sulle strade, tempi credibili confrontati
  con un'app di navigazione.
- [ ] **C-41 Strade scelte.** Toccare la mappa per far passare un percorso da una via. Atteso: il percorso cambia
  e resta salvato.
- [ ] **C-42 Mezzi pubblici GTT.** Tratta con metro o tram in un giorno feriale. Atteso: linee, fermate, cambi e
  orari coerenti con l'orario GTT; alternative selezionabili.
- [ ] **C-43 Mezzo predefinito.** Cambiare il mezzo della giornata. Atteso: le tratte senza scelta propria si
  ricalcolano.

## 7. Ottimizzazione

- [ ] **C-50 Ordine migliore.** 6–8 tappe sparse, una con orario fisso. "Ottimizza l'ordine".
  Atteso: proposta con il confronto e il tempo risparmiato; orario fisso rispettato; nulla cambia finché non
  si applica.
- [ ] **C-51 Con i mezzi pubblici.** Stessa prova con la giornata in mezzi pubblici. Atteso: risposta in pochi
  secondi, proposta sensata.

## 8. Insieme, in tempo reale 👥

- [ ] **C-60 Modifiche dal vivo.** Stesso viaggio aperto su web e telefono da due persone. Atteso: tappe,
  riordini e spese dell'uno compaiono subito all'altro; presenza visibile (anello e iniziali sulla giornata).
- [ ] **C-61 Conflitto.** Modificare la stessa tappa insieme. Atteso: chi salva per secondo viene avvisato e vede
  i dati aggiornati.
- [ ] **C-62 Ruoli.** Dare all'altra persona "può vedere". Atteso: niente pulsanti di modifica, nemmeno per spese
  e documenti; tornando "può modificare" ricompaiono.

## 9. Senza rete (Android)

- [ ] **C-70 Consultazione.** Aprire il viaggio, attivare la modalità aereo, chiudere e riaprire l'app.
  Atteso: barra offline, viaggio, luoghi e tratte consultabili.
- [ ] **C-71 Modifiche in coda.** Offline: cambiare una tappa, aggiungere una spesa. Riattivare la rete.
  Atteso: le modifiche partono da sole, messaggio di invio.
- [ ] **C-72 Conflitto offline.** 👥 Mentre il telefono è offline, l'altra persona modifica la stessa tappa.
  Atteso: al ritorno della rete la modifica rifiutata viene elencata con il motivo.
- [ ] **C-73 Mappa offline.** Scaricare la mappa del viaggio dal menu, poi modalità aereo. Atteso: vie leggibili
  intorno a tappe e alloggi; dimensione e data mostrate.

## 10. Spese e documenti

- [ ] **C-80 Conti.** 4–5 spese con pagatori e divisioni diverse, una in CHF con cambio. 👥 Atteso: saldi e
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

- [ ] **C-100 Inglese.** Telefono in inglese (o scelta fissa dall'account). Atteso: app, importi `1,234.50`,
  date, messaggi del server ed email del codice in inglese.
- [ ] **C-101 Altra lingua del dispositivo** (es. tedesco). Atteso: app in inglese.

## 13. Web

- [ ] **C-110 Browser.** Chrome, Firefox e Safari (iPhone) per le funzioni principali.
  Atteso: impaginazione corretta su desktop e mobile; nessun pulsante Scontrino.

## 14. Aggiornamenti automatici

- [ ] **C-120 Watchtower.** Con `IMAGE_TAG=latest`, pubblicare una modifica su `main` (la pipeline `images` deve
  passare) e attendere le 4:00 (o, per non aspettare, impostare `WATCHTOWER_SCHEDULE` a pochi minuti dopo e
  riavviare `watchtower`).
  Atteso: API e web aggiornati, database intatto, immagini vecchie eliminate.
- [ ] **C-121 Versione fissa.** `IMAGE_TAG=1.0.0` dopo un tag `v1.0.0`. Atteso: Watchtower non aggiorna più.

## 15. Backup e ripristino

- [ ] **C-130 Backup notturno.** Il mattino dopo: `db-*.dump` e `attachments-*.tar.gz` in `BACKUP_DIR`.
- [ ] **C-131 Ripristino.** Backup immediato, poi una modifica di prova, poi `infra/scripts/restore.sh` con i file.
  Atteso: dati e allegati tornano al momento del backup; l'API riparte da sola.
- [ ] **C-132 Copia esterna.** Configurare la copia fuori dalla VPS (rclone o restic) e verificare un file
  scaricato.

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
- [ ] **C-153 Inglese.** Con l'app in inglese esportare il PDF. Atteso: testi e date in inglese.
- [ ] **C-154 Link scaduto.** Copiare il link aperto e riaprirlo dopo 15 minuti. Atteso: accesso negato.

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

- [ ] **C-170 Segnare un rimborso.** Con conti da pareggiare, A segna "B dà X a A" come pagato.
  Atteso: il pagamento sparisce da "Per pareggiare", compare in "Rimborsi segnati"; totale e categorie invariati;
  B riceve la notifica.
- [ ] **C-171 Segna tutti.** Atteso: tutti i saldi a zero e "Conti chiusi".
- [ ] **C-172 Annullare.** Annullare un rimborso. Atteso: il pagamento torna da pareggiare.
- [ ] **C-173 Offline.** Segnare un rimborso in modalità aereo e riattivare la rete. Atteso: parte con la coda e
  gli altri lo vedono.
- [ ] **C-174 Ex partecipante.** Con un debito di chi ha lasciato il viaggio. Atteso: il pagamento resta indicato
  ma senza pulsante per segnarlo.

## 20. Meteo

- [ ] **C-180 Previsione.** Un viaggio che inizia nei prossimi giorni. Atteso: ogni giornata entro 16 giorni mostra
  tempo e temperature coerenti con un sito meteo per quel luogo; le giornate oltre non mostrano nulla.
- [ ] **C-181 Luogo giusto.** Spostare la prima tappa in un'altra città e riaprire il viaggio. Atteso: tenendo il
  dito sulla previsione compare la nuova città.
- [ ] **C-182 Pioggia.** Una giornata con pioggia prevista e un parco o un panorama tra le tappe. Atteso: l'avviso
  di pioggia per le tappe all'aperto.
- [ ] **C-183 Offline.** Aprire il viaggio, mettere il telefono in modalità aereo e riaprirlo. Atteso: la previsione
  resta.
- [ ] **C-184 Spento.** Con `WEATHER_ENABLED=false`. Atteso: nessuna previsione e nessun errore.

## 21. Copia di viaggi e giornate 👥

- [ ] **C-190 Duplica.** Duplicare un viaggio con pernottamenti e partenze scelte a mano, da una data diversa.
  Atteso: stesse giornate, tappe, tratte e pernottamenti spostati alle nuove date; si apre la copia con solo
  te come partecipante, senza spese né documenti; l'originale non cambia.
- [ ] **C-191 Duplica da ospite.** B, in sola lettura nel viaggio di A, lo duplica. Atteso: la copia è di B e
  modificabile; A non vede la copia.
- [ ] **C-192 Giornata nel viaggio.** Copiare il giorno 1 nel giorno 3 vuoto. Atteso: tappe, titolo e ora di
  partenza copiati; il giorno 1 resta com'era; gli altri partecipanti lo vedono in tempo reale.
- [ ] **C-193 Giornata in un altro viaggio.** Copiare una giornata in un viaggio con tappe già presenti.
  Atteso: tappe aggiunte in fondo; titolo e orario della destinazione invariati.
- [ ] **C-194 Senza rete.** Provare a duplicare offline. Atteso: messaggio che serve la connessione.

## 22. Foto con Immich 👥

- [ ] **C-200 Primo caricamento.** Da Android aggiungere 3 foto a un viaggio. Atteso: in Immich nasce l'album con il
  nome del viaggio, condiviso con i partecipanti che hanno un account Immich; nell'app le foto compaiono nella
  giornata dello scatto.
- [ ] **C-201 Tappa.** Foto scattate davanti a una tappa, aggiunte all'album dall'app Immich (backup). Atteso: in
  Travel Planner compaiono sotto quella tappa.
- [ ] **C-202 Nuovo partecipante.** Aggiungere al viaggio qualcuno con account Immich. Atteso: entro 10 minuti,
  aperte le foto, l'album compare anche nel suo Immich.
- [ ] **C-203 Galleria.** Aprire una foto, scorrere, aprire l'originale e un video. Atteso: tutto si apre; da web
  le miniature si caricano velocemente anche riaprendo la scheda.
- [ ] **C-204 Riservatezza.** Copiare l'indirizzo di una miniatura, cambiare l'id del viaggio e aprirlo. Atteso:
  non trovato. Un non partecipante non vede la scheda del viaggio.
- [ ] **C-205 Immich fermo.** Fermare Immich e aprire le foto. Atteso: messaggio che il servizio non risponde;
  programma e spese funzionano.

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

---

## Esiti

| Data | Prove | Esito | Note |
|---|---|---|---|
| | | | |
