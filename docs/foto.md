# Foto con Immich

Le foto dei viaggi stanno in [Immich](https://immich.app), un'alternativa self-hosted a Google Foto con app per
Android e iOS. Travel Planner non conserva le foto: per ogni viaggio crea un album in Immich e lo condivide
con i partecipanti; nell'app le foto dell'album si vedono ordinate per giornata e tappa.

Le foto sono facoltative: finché non si configurano, la scheda **Foto** non compare.

## Come funziona

- Al primo caricamento l'API crea l'album del viaggio con un **utente di servizio** di Immich e lo condivide,
  con permesso di modifica, con gli utenti Immich che hanno **la stessa email** dei partecipanti. Chi viene
  aggiunto al viaggio dopo riceve l'album entro una decina di minuti, alla prima apertura delle foto.
- Dall'app si caricano foto e video (fino a 25 MB l'uno). Chi usa l'app Immich può anche aggiungere le foto
  direttamente all'album condiviso: compaiono comunque in Travel Planner.
- Giornata e tappa si ricavano da data, ora e posizione dello scatto, che Immich legge dai metadati: una foto va
  sulla tappa più vicina della giornata se è entro 300 m, altrimenti resta nella giornata.
- Le miniature passano dall'API con link firmati: chi non partecipa al viaggio non le vede, e Immich non deve
  essere raggiungibile da internet (serve solo per aprire l'album nel browser o nell'app Immich).
- Partecipanti senza account Immich vedono comunque le foto nell'app di Travel Planner.

!!! note "Posizione delle foto caricate da Android"
    Quando l'app sceglie le foto dalla galleria, Android può togliere la posizione GPS dai metadati: quelle foto
    finiscono nella giornata giusta ma non sulla tappa. Le foto salvate dal backup dell'app Immich e aggiunte
    all'album la mantengono.

## Installazione

1. Installare Immich seguendo la [guida ufficiale](https://immich.app/docs/install/docker-compose), sullo stesso
   server o su un altro. Conviene un suo dominio, per esempio `foto.example.com`, se si vuole usare l'app Immich
   fuori casa.
2. In Immich creare l'utente di servizio (per esempio `viaggi@example.com`) e, accedendo come lui, una **chiave
   API** in *Impostazioni account → Chiavi API* con i permessi su album, foto e utenti (o tutti i permessi).
3. Creare in Immich gli account dei partecipanti che vogliono vedere gli album anche lì, con la stessa email
   usata in Travel Planner.
4. In `.env.production`:

    ```bash
    PHOTOS_ENABLED=true
    PHOTOS_URL=http://immich_server:2283      # come l'API raggiunge Immich
    PHOTOS_PUBLIC_URL=https://foto.example.com  # link "Apri in Immich"; vuoto = PHOTOS_URL
    PHOTOS_API_KEY=...
    ```

    Se Immich gira sullo stesso Docker, collegare il suo container alla rete di Travel Planner
    (`docker network connect travelplanner_default immich_server`) oppure usare l'indirizzo pubblico.

5. `infra/scripts/deploy.sh` per riavviare l'API.

In sviluppo le stesse impostazioni sono `Photos__Enabled`, `Photos__BaseUrl`, `Photos__PublicUrl` e
`Photos__ApiKey`.

## Backup

Le foto sono nel backup di Immich (vedi la [sua guida](https://immich.app/docs/administration/backup-and-restore)),
non in quello di Travel Planner, che conserva solo l'id dell'album di ogni viaggio. Ripristinando Immich da un
backup gli album restano collegati. Con un'installazione di Immich nuova, invece, gli album indicati non esistono
più: per ripartire da album vuoti va svuotata la colonna `photo_album_id` della tabella `trips`.
