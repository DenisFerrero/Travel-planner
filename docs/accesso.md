# Accesso con Authelia

Si entra in Travel Planner con un account unico, lo stesso delle foto in [Immich](foto.md): la pagina di accesso è
quella di [Authelia](https://www.authelia.com), con **password e passkey**, gli utenti e i gruppi stanno in
[lldap](https://github.com/lldap/lldap). Travel Planner non conosce le password e non manda email: nell'app c'è solo
il pulsante **Accedi**.

Traefik (l'ingresso HTTPS del server), Authelia e lldap sono quelli di **homelab-edge**, l'accesso comune ai servizi
dello stesso server (Travel Planner, Immich, car-tracking), anche in sviluppo. Travel Planner si collega alla sua rete
`edge` e si dichiara con `infra/edge/service.toml` ([Produzione](produzione.md#homelab-edge)).

| Servizio | Indirizzo | A cosa serve |
|---|---|---|
| Authelia | `https://auth.<dominio>` (`AUTH_HOST`) | pagina di accesso, password e passkey, "Reimposta la password?", fornitore OpenID Connect |
| lldap | `https://utenti.<dominio>` (`USERS_HOST`) | utenti, email e gruppi (solo amministratori) |
| Travel Planner | `https://<dominio>` | client OpenID Connect di Authelia |
| Immich (facoltativo) | `https://foto.<dominio>` | altro client di Authelia, stessi utenti |

## Come si entra

1. Nell'app si tocca **Accedi**: sul web la scheda passa alla pagina di Authelia, su Android si apre una scheda del
   browser (Auth Tab o Custom Tab di Chrome) sopra l'app.
2. Due verifiche, la password e una passkey (impronta, volto o PIN del telefono o del computer, oppure una chiave di
   sicurezza), in uno dei due ordini:
    - **Accedi con una passkey**, poi la password ("Inserisci la password per confermare la tua identità");
    - nome utente (o email) e password, poi la passkey.

    Se si è già entrati da poco, anche in Immich, Authelia non chiede niente.
3. Authelia rimanda all'API, che controlla la risposta e rimanda all'app con un **codice monouso** valido
   2 minuti; l'app lo scambia con le proprie credenziali. Negli indirizzi non passano mai token, e il codice vale
   solo per l'app che ha avviato l'accesso (vedi [Dettagli tecnici](#dettagli-tecnici)).

Da lì in poi la sessione è dell'app (cookie HttpOnly sul web, archivio sicuro su Android) e non dipende da
Authelia: aggiornamenti in tempo reale, uso offline, promemoria e widget su Android.

### Primo accesso: registrare la passkey

Dopo la password, chi non ha ancora una passkey vede **Registra dispositivo**: **Aggiungi**, poi il **codice** che
Authelia manda per email (dimostra che chi registra è il titolare dell'account), un nome (es. "Telefono") e il
telefono o il computer crea la passkey. Altre passkey si aggiungono da `https://auth.<dominio>/settings`, sempre con
il codice via email.

Telefono perso senza altre passkey: l'amministratore le cancella tutte e al prossimo accesso la persona ne registra
una nuova ([Problemi con le passkey](#problemi-con-le-passkey)).

### Messaggi nella schermata di accesso

| Messaggio | Motivo |
|---|---|
| Il tuo account non è abilitato a Travel Planner | la persona esiste in lldap ma non è nel gruppo `travel-planner` (né in `travel-planner-admin`): Authelia non la fa entrare e lo dice all'app |
| Il tuo account è stato bloccato dall'amministratore | account bloccato nella pagina **Utenti** di Travel Planner |
| L'accesso è scaduto | pagina di Authelia lasciata aperta più di 10 minuti, codice monouso già usato o scaduto, oppure un indirizzo con un codice di accesso non avviato da questa scheda o da questa app (sul web, se la sessione è ancora valida, il codice rimasto nell'indirizzo viene ignorato) |
| Il servizio di accesso non risponde | Authelia spenta o irraggiungibile dall'API |
| Accesso non riuscito | risposta di Authelia non valida, oppure account senza email in lldap |

Chiudere la pagina di accesso senza entrare non mostra errori.

## Utenti e gruppi

Gli account si creano nella pagina di lldap (`https://utenti.<dominio>`, aperta da **Gestisci utenti** nella pagina
**Utenti** dell'app): prima chiede l'accesso di Authelia ed è riservata al gruppo `lldap_admin`
(`USERS_ADMIN_GROUP` di homelab-edge), poi chiede l'accesso proprio di lldap (il proprio utente, o `admin` con la
password in `kit/data/prod/secrets/lldap_admin_password` di homelab-edge).

- **Nuovo utente**: in lldap con email (obbligatoria: lega l'account a Travel Planner e a Immich) e nome, poi
  aggiunto al gruppo `travel-planner`. La password la sceglie la persona con **Reimposta la password?** sulla pagina
  di Authelia, che le manda un'email; al primo accesso registra la passkey.
- **Amministratori**: gruppo `travel-planner-admin` insieme a `travel-planner`. Vedono la pagina **Utenti** dell'app.
- L'account di Travel Planner nasce al **primo accesso**: solo dopo la persona compare nella pagina **Utenti** e può
  essere aggiunta ai viaggi.
- Il **ruolo** segue i gruppi a ogni accesso: aggiungere o togliere `travel-planner-admin` vale dal successivo.
  Cosa vedono amministratori e partecipanti dei viaggi: [Ruoli e visibilità](ruoli.md).
- I gruppi li crea `kit/setup.sh` di homelab-edge dalla dichiarazione del servizio, `infra/edge/service.toml`. Nomi
  diversi: `group`/`admin_group` lì e `OIDC_ACCESS_GROUP`/`OIDC_ADMIN_GROUP` in `.env.production`, poi
  `kit/setup.sh` in homelab-edge e `deploy.sh` qui.

### Togliere l'accesso a qualcuno

L'API emette le proprie sessioni, quindi togliere una persona dal gruppo in lldap non chiude quelle già aperte:

- **Subito**: nella pagina **Utenti** dell'app si spegne l'interruttore dell'account. Tutte le sessioni si chiudono
  e l'accesso resta bloccato anche se la persona è ancora nel gruppo. Anche gli access token già emessi (validi
  ancora per qualche minuto) vengono rifiutati subito, pure dopo un riavvio dell'API (l'elenco degli account
  bloccati si ricarica dal database all'avvio), e le app aperte perdono il collegamento in tempo reale (presenze e
  avvisi di modifica). I link delle foto che aveva ricevuto smettono di aprirsi entro un minuto.
- **Entro 30 giorni**: le sessioni valgono al massimo 30 giorni dall'ultimo passaggio da Authelia
  (`Auth:ReauthenticateAfter`); dopo, l'app chiede di entrare di nuovo e Authelia ricontrolla i gruppi. Chi non è
  più nel gruppo resta fuori. Il limite vale anche per la sessione in background del telefono (promemoria e
  widget), che parte dallo stesso accesso: non se ne ottiene una nuova dopo i 30 giorni.

Il [calendario in abbonamento](funzionalita.md#calendario-in-abbonamento) si apre senza accesso: smette di
funzionare subito con il blocco, altrimenti quando l'ultimo passaggio da Authelia è più vecchio di 90 giorni
(`Auth:CalendarFeedMaxIdle`).

Per un'uscita definitiva conviene fare entrambe le cose: blocco nell'app e rimozione (o disattivazione) in lldap,
che vale anche per Immich.

### Eliminare un account

Ognuno può eliminare il proprio account dalla pagina **Account** dell'app, l'amministratore anche quello di un altro
dalla pagina **Utenti** ([cosa si elimina e cosa resta](funzionalita.md#esportare-i-dati-ed-eliminare-laccount)).
L'eliminazione riguarda **solo Travel Planner**:

- **L'utente in lldap resta**, con il suo accesso a Immich. Se è ancora nel gruppo `travel-planner`, al prossimo
  accesso trova un account nuovo e vuoto (la riga dell'account eliminato resta anonima nel database, per le spese e
  i documenti dei viaggi condivisi, e non si ricollega). Per un'uscita definitiva va tolto dal gruppo o eliminato
  in lldap, ed eventualmente in Immich.
- **Account bloccato**: se l'account era bloccato dalla pagina **Utenti**, resta bloccato anche dopo l'eliminazione:
  con lo stesso utente di Authelia non si entra più, nemmeno con un account nuovo. Per riammettere la persona serve
  un nuovo utente in lldap. L'anteprima dell'eliminazione lo ricorda.
- **Unico amministratore**: può eliminare il proprio account, perché il ruolo viene dal gruppo
  `travel-planner-admin` e non dall'account. Rientrando trova un account vuoto, di nuovo amministratore; la pagina di
  lldap resta raggiungibile con l'utente `admin` di lldap.
- Sessioni, sessioni in background del telefono e link del calendario smettono di valere subito; anche le richieste
  già in corso con un token ancora valido vengono rifiutate.
- Nella cronologia dei viaggi condivisi le sue modifiche restano, con il nome "Account eliminato".
- I dati eliminati restano nei backup finché non scadono: fino a sei mesi con le copie mensili di database e
  allegati (vedi [Backup](backup.md)).

### Legame con l'utente di Authelia

L'account è legato all'identificativo dell'utente di Authelia (`sub`) e al suo nome utente in lldap
(`preferred_username`): se in lldap cambia l'email, si aggiorna anche in Travel Planner. Se l'email nuova è già di
un altro account, l'accesso viene rifiutato (lo si vede nei log dell'API).

Per email si collega solo un account che non è ancora legato a nessun utente di Authelia, e solo se Authelia dà
l'email per verificata (`email_verified`; con lldap lo fa sempre). Un account già legato a un altro utente non passa
a chi ha la stessa email: chi riuscisse a mettersi in lldap l'email di un altro (o la ricevesse dopo che l'altro è
stato tolto) non entra nel suo account, l'accesso viene rifiutato e il motivo è nei log dell'API.

Se il database di Authelia va perso (o si passa a un'Authelia nuova senza copiarlo) gli identificativi cambiano:
al primo accesso ogni account si ricollega da solo con il nome utente di lldap, che non cambia, senza nulla da
accendere. Per lo stesso motivo un nome utente di lldap non va dato a un'altra persona: prima si elimina l'account
in Travel Planner (pagina **Utenti** o *Elimina l'account*), poi si crea l'utente in lldap.

## Installazione

L'accesso si prepara in homelab-edge ([Produzione](produzione.md#prima-installazione)):

1. Nel `services.toml` di homelab-edge la dichiarazione di Travel Planner,
   `"../Travel-planner/infra/edge/service.toml"`, è già tra gli `optional_include` (repository uno accanto
   all'altro); nel suo `.env` c'è `TRAVEL_PLANNER_HOST`.
2. `kit/setup.sh` di homelab-edge: client `travel-planner` in Authelia, segreto in
   `kit/data/prod/secrets/oidc_client_travel_planner`, gruppi `travel-planner` e `travel-planner-admin` in lldap; il
   primo amministratore di homelab-edge è in tutti i gruppi.
3. In `.env.production` di Travel Planner gli stessi `AUTH_HOST`/`USERS_HOST` di homelab-edge; segreto e backup
   dell'accesso li trova da sé nella cartella di homelab-edge (`HOMELAB_EDGE_DIR`, predefinita `../../homelab-edge`
   rispetto a `infra/`).
4. `infra/scripts/deploy.sh` (controlla reti e segreto).

SMTP, primo amministratore, base di lldap e politica di accesso (password e passkey) sono impostazioni di
homelab-edge.

### Dettagli tecnici

- Flusso **Authorization Code con PKCE** (S256), Travel Planner client confidenziale (`client_secret_basic`).
  State, nonce e verificatore PKCE stanno nel database dell'API (dello state solo l'hash) e valgono una volta.
- Lo stesso meccanismo lega il **codice monouso** all'app che ha avviato l'accesso: l'app genera un verificatore
  casuale, manda a `/api/auth/oidc/start` solo la sua challenge (`challenge`, SHA-256 in base64url) e presenta il
  verificatore a `/api/auth/oidc/exchange`. Sul web il verificatore sta nel `sessionStorage` della scheda, su
  Android in memoria. Un link con il codice di un altro (per far entrare la vittima nell'account dell'attaccante) o
  un codice intercettato da un'altra app con lo schema `travelplanner://` non bastano; un verificatore sbagliato non
  consuma il codice.
- Authelia fa entrare solo chi è nel gruppo del servizio (regola di accesso generata da homelab-edge) e risponde agli altri
  con `access_denied`: l'API lo mostra come "account non abilitato". Il consenso è implicito, quindi non c'è un
  "Annulla" che arrivi così. L'API ricontrolla comunque i gruppi nel token.
- L'API verifica l'`id_token` (firma con le chiavi pubblicate da Authelia, issuer, audience, scadenza, nonce) e legge
  `sub`, `email`, `name` e `groups`; se gruppi o email mancano li chiede a `userinfo`.
- L'API raggiunge Authelia con l'indirizzo pubblico (deve coincidere con l'issuer dei token): sulla rete `edge` quel
  nome porta direttamente a Traefik (alias di rete di homelab-edge), con il certificato vero e senza passare dal
  router.
- **Esci** chiude la sessione di quel dispositivo, compresa quella in background del telefono, e non le altre. Un
  refresh token già usato e ripresentato (possibile furto) chiude solo la sessione a cui appartiene.
- Authelia non ha un'uscita centralizzata: **Esci** nell'app chiude la sessione di Travel Planner, non quella di
  Authelia (che scade da sola: 12 ore di inattività, al massimo un giorno, un mese con "Ricordami").
- Endpoint: `GET /api/auth/oidc/start?target=web|android&returnUrl=…&challenge=…`, `GET /api/auth/oidc/callback`,
  `POST /api/auth/oidc/exchange` (`code` e `verifier`). Sul web `returnUrl` deve essere dell'app (`Oidc:WebAppUrl` o
  `Cors:AllowedOrigins`); su Android il ritorno è `travelplanner://auth`.

### Problemi con le passkey

- **Codice per registrare la passkey non arrivato**: impostazioni `SMTP_*` e `docker compose logs authelia` in
  homelab-edge.
- **"Rate Limit Exceeded"**: troppe richieste del codice in poco tempo; aspettare qualche minuto.
- **Passkey persa**: entrare con un'altra e cancellarla dalle impostazioni di Authelia; se non ce ne sono altre,
  nella cartella di homelab-edge:

    ```bash
    docker compose exec authelia \
      authelia storage user webauthn delete <utente> --all --config /config/configuration.yml
    ```

- **Cambio di `AUTH_HOST` o `BASE_DOMAIN`**: le passkey sono legate al dominio e vanno registrate di nuovo.

## In sviluppo

```bash
docker compose -f infra/docker-compose.dev.yml --env-file infra/.env up -d
infra/scripts/auth-dev.sh
```

L'accesso di sviluppo è quello di homelab-edge, clonato accanto a questo repository (`Projects/homelab-edge`):
`auth-dev.sh` lancia il suo `kit/dev.sh`, che genera configurazione e segreti in `homelab-edge/kit/data/dev`, avvia
Mailpit, lldap e Authelia e crea gli utenti di prova per tutti i progetti clonati lì accanto, con password
`travelplanner-dev`:

| Utente | Email | Gruppi |
|---|---|---|
| `amministratore` | `admin@travelplanner.local` | tutti (`travel-planner`, `travel-planner-admin`, `immich`, `immich-admin`, `lldap_admin`, ...) |
| `bea` | `bea-42499@example.com` | i gruppi di accesso (`travel-planner`, `immich`, ...), nessun gruppo di amministratori |
| `ospite` | `ospite@travelplanner.local` | nessuno: Authelia non lo fa entrare, l'app mostra "account non abilitato" |

- **HTTPS**: Authelia vuole HTTPS anche in sviluppo. Lo serve da sé con un certificato autofirmato su
  <https://127.0.0.1:9091>: va accettato una volta nel browser. L'API di sviluppo si fida solo di quel certificato
  (`Oidc:BackchannelCertificatePath`) e legge il segreto del client da `homelab-edge/kit/data/dev/secrets`
  (percorsi in `appsettings.Development.json`).
- Si usa `127.0.0.1` e non `localhost` perché Authelia non accetta `localhost` come dominio del cookie.
- In sviluppo basta la password: WebAuthn non accetta un indirizzo IP. Per provare password e passkey:
  `DEV_POLICY=two_factor infra/scripts/auth-dev.sh` e `Oidc:Authority=https://auth.edge.localhost:9091` per l'API.
  Chrome risolve da solo `*.localhost`; .NET su Windows no: serve una riga in `hosts`
  (`127.0.0.1 auth.edge.localhost`).
- lldap: <http://localhost:17170> (utente `admin`, password stampata dallo script); email di Authelia (codici delle
  passkey, password dimenticata) in Mailpit, <http://localhost:8026>.
- App Android sull'emulatore: `127.0.0.1` e `localhost` dell'emulatore sono l'emulatore stesso. Con
  `adb reverse tcp:9091 tcp:9091` e `adb reverse tcp:5147 tcp:5147` puntano al PC: si avvia l'app con
  `--dart-define=API_BASE_URL=http://localhost:5147` e si accetta il certificato autofirmato nel browser
  dell'emulatore. In alternativa un'installazione di prova raggiungibile dal telefono.
- Spegnere: `docker compose -f ../homelab-edge/docker-compose.dev.yml stop`.
