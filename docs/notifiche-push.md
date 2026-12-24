# Notifiche push

Le notifiche del gruppo (modifiche al programma, spese, proposte, documenti, avvisi di pioggia...) restano sempre
nella voce **Notifiche** dell'app. Con le notifiche push arrivano anche **appena succede qualcosa, con l'app
chiusa**:

- **nel browser** con Web Push, lo standard dei browser (Chrome, Edge, Firefox, Safari): sempre disponibile, non
  serve configurare nulla;
- **sull'app Android** con Firebase Cloud Messaging (FCM) di Google: serve un progetto Firebase gratuito,
  configurato una volta come spiegato sotto.

Ognuno le accende sul proprio telefono o browser da **Account → Notifiche sul telefono** (o **Notifiche nel
browser**), interruttore *Notifiche del gruppo*: il permesso lo chiede Android o il browser al primo tocco. I
promemoria delle tappe non passano di qui: li programma l'app sul telefono ([App Android](android.md#notifiche-sul-telefono)).

## Cosa vede chi trasporta i messaggi

Il testo della notifica lo scrive il server nella lingua scelta sul dispositivo e lo **cifra per quel singolo
dispositivo** prima di consegnarlo:

- **Android**: AES-256-GCM con una chiave creata dall'app e conservata nell'archivio sicuro del telefono (il server
  ne tiene una copia per quel telefono); a Google arriva un messaggio di soli dati con il contenuto cifrato;
- **browser**: la cifratura di Web Push (RFC 8291) con le chiavi dell'iscrizione del browser, firmata con una chiave
  VAPID che l'API ricava dal pepe (`infra/secrets/hash_pepper`), senza un altro segreto da conservare.

Google e i servizi push dei browser vedono quindi solo **che** arriva un messaggio a un dispositivo, quando e quanto
è grande, non il viaggio né il testo. L'API accetta iscrizioni del browser solo verso i servizi push dei browser
(`fcm.googleapis.com`, `push.services.mozilla.com`, `push.apple.com`, `notify.windows.com`) e non scrive mai nei
log l'indirizzo di un dispositivo.

Il dispositivo si toglie dal server spegnendo l'interruttore, uscendo dall'account (anche senza rete verso
l'API: l'app lo toglie con la sua chiave, e se non ci riesce il servizio push risponde che l'iscrizione non esiste
più), bloccando o eliminando l'account. Un dispositivo che non si fa vivo da più di `Auth:ReauthenticateAfter`
(30 giorni) più un giorno viene tolto da solo: la sua sessione non potrebbe comunque rinnovarsi.

Ogni persona può avere al più 20 dispositivi: oltre, si toglie quello che non si fa vivo da più tempo. Un testo troppo
lungo per i servizi push (4 KB) si accorcia; un messaggio rifiutato resta nell'elenco dell'app, senza togliere il
dispositivo.

Un dispositivo già registrato passa a un altro account (telefono o browser usato da un'altra persona dopo un nuovo
accesso) solo se la nuova registrazione porta la stessa chiave segreta: quella dell'app sul telefono, il segreto
`auth` dell'iscrizione nel browser. Chi conosce soltanto l'indirizzo del dispositivo di un altro riceve un rifiuto
(409) e non gli toglie le notifiche.

## Configurare Firebase (app Android)

1. Su [console.firebase.google.com](https://console.firebase.google.com) crea un progetto (Google Analytics non
   serve). Il piano gratuito *Spark* basta: FCM non ha costi.
2. *Aggiungi app → Android* con il nome del pacchetto **`io.github.denisferrero.travelplanner`** (se compili l'app con un
   altro `applicationId`, mettilo anche in `ANDROID_PACKAGE` nel `.env.production`). Scarica `google-services.json`
   e copialo in `infra/secrets/google-services.json`. Non serve ricompilare l'app: le opzioni di Firebase le riceve
   dall'API (`GET /api/push/config`), quindi lo stesso APK delle release funziona con ogni server.
3. *Impostazioni progetto → Account di servizio → Genera nuova chiave privata*: salva il file come
   `infra/secrets/fcm_service_account.json`. È un **segreto**: permette di mandare notifiche a chi usa l'app con quel
   progetto.
4. Controlla che *Firebase Cloud Messaging API (V1)* sia attiva (*Impostazioni progetto → Cloud Messaging*; nei
   progetti nuovi lo è già).
5. `infra/scripts/deploy.sh`: all'avvio l'API scrive nei log `Notifiche push su Android attive (progetto Firebase
   ...)`.

```bash
install -m 644 ~/Scaricati/google-services.json infra/secrets/google-services.json
install -m 644 ~/Scaricati/<progetto>-firebase-adminsdk-*.json infra/secrets/fcm_service_account.json
infra/scripts/deploy.sh
```

Con i due file vuoti (come li crea `deploy.sh`, vedi [Segreti](produzione.md#segreti)) sull'app Android
l'interruttore resta spento con la scritta *Non attive su questo server*, e il browser usa comunque Web Push. Un file
sbagliato (pacchetto diverso, JSON rovinato) spegne le notifiche su Android con un avviso nei log; l'API parte lo
stesso.

Per cambiare la chiave dell'account di servizio: generane una nuova, sostituisci il file, `deploy.sh`, ed elimina la
vecchia in *Google Cloud → IAM → Account di servizio*.

## Come arrivano

- **Android**: nel canale *Notifiche del gruppo*, raggruppate per viaggio sotto il suo nome; una notifica che si
  somma alla precedente (*ha fatto 3 modifiche*) la sostituisce. Con l'app aperta davanti agli occhi non compaiono
  sul telefono (sono già nell'elenco); riaprendo l'app spariscono dalla tendina. Toccandone una si apre il viaggio
  sulla scheda giusta.
- **Browser**: una notifica di sistema anche con la scheda chiusa, finché il browser è aperto (su Android e su
  alcuni sistemi anche con il browser chiuso); con la scheda in primo piano non compare. Un clic riporta alla
  scheda dell'app, o ne apre una, sulla pagina giusta. Le mostra il service worker `push-sw.js`.

## Limiti

- **Telefoni senza Google Play services** (GrapheneOS senza Play in sandbox, alcune ROM con microG): FCM non
  funziona e le notifiche del gruppo restano solo nell'elenco dell'app. Nel browser del telefono Web Push può
  funzionare comunque.
- **App chiusa forzatamente** (*Impostazioni → App → Forza interruzione*): Android non le consegna messaggi finché
  non si riapre.
- **Validità**: un messaggio non consegnato entro 24 ore (telefono spento, browser chiuso) viene scartato dal
  servizio push; resta comunque nell'elenco dell'app. L'API manda solo le notifiche non lette dell'ultima ora: un
  server fermo a lungo non ne manda di vecchie quando riparte.
- **Browser**: Web Push vuole HTTPS (o `localhost` in sviluppo); in una finestra in incognito molti browser non lo
  consentono. Su iPhone Safari lo riceve solo se l'app web è aggiunta alla schermata Home.
- **Permesso negato** nel browser: si ridà solo dalle impostazioni del sito (icona accanto all'indirizzo); l'app lo
  dice sotto l'interruttore.

