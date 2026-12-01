# Accesso con Authelia

Si entra in Travel Planner con un account unico, lo stesso delle foto in [Immich](foto.md): la pagina di accesso è
quella di [Authelia](https://www.authelia.com), con **password e passkey**, gli utenti e i gruppi stanno in
[lldap](https://github.com/lldap/lldap). Travel Planner non conosce le password e non manda email: nell'app c'è solo
il pulsante **Accedi**.

Traefik (l'ingresso HTTPS del server), Authelia e lldap sono quelli di **homelab-edge**, l'accesso comune ai servizi
dello stesso server (Travel Planner, Immich, car-tracking). Travel Planner ne include il kit in `infra/edge` e può
girare in due modi, con la stessa configurazione dei servizi ([Produzione](produzione.md#modalita)):

- **standalone** (`COMPOSE_PROFILES=standalone`): il compose di Travel Planner avvia anche Traefik, Authelia e lldap;
- **dietro homelab-edge** (`EDGE_EXTERNAL=true`): Traefik, Authelia e lldap sono quelli di homelab-edge, già avviati
  sul server; Travel Planner si collega alla loro rete `edge`.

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
   2 minuti; l'app lo scambia con le proprie credenziali. Negli indirizzi non passano mai token.

Da lì in poi tutto è come prima: sessione nell'app (cookie HttpOnly sul web, archivio sicuro su Android),
aggiornamenti in tempo reale, uso offline, notifiche in background su Android.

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
| L'accesso è scaduto | pagina di Authelia lasciata aperta più di 10 minuti, o codice monouso già usato o scaduto (sul web, se la sessione è ancora valida, un codice già usato rimasto nell'indirizzo viene ignorato) |
| Il servizio di accesso non risponde | Authelia spenta o irraggiungibile dall'API |
| Accesso non riuscito | risposta di Authelia non valida, oppure account senza email in lldap |

Chiudere la pagina di accesso senza entrare non mostra errori.

## Utenti e gruppi

Gli account si creano nella pagina di lldap (`https://utenti.<dominio>`, aperta da **Gestisci utenti** nella pagina
**Utenti** dell'app): prima chiede l'accesso di Authelia ed è riservata al gruppo `lldap_admin`
(`USERS_ADMIN_GROUP`), poi chiede l'accesso proprio di lldap (utente `admin`, password in
`infra/edge/data/prod/secrets/lldap_admin_password`; dietro homelab-edge nella sua cartella `kit/data/prod/secrets`).

- **Nuovo utente**: in lldap con email (obbligatoria: lega l'account a Travel Planner e a Immich) e nome, poi
  aggiunto al gruppo `travel-planner`. La password la sceglie la persona con **Reimposta la password?** sulla pagina
  di Authelia, che le manda un'email; al primo accesso registra la passkey.
- **Amministratori**: gruppo `travel-planner-admin` insieme a `travel-planner`. Vedono la pagina **Utenti** dell'app.
- L'account di Travel Planner nasce al **primo accesso**: solo dopo la persona compare nella pagina **Utenti** e può
  essere aggiunta ai viaggi.
- Il **ruolo** segue i gruppi a ogni accesso: aggiungere o togliere `travel-planner-admin` vale dal successivo.
  Cosa vedono amministratori e partecipanti dei viaggi: [Ruoli e visibilità](ruoli.md).
- I gruppi li crea il setup dell'accesso dalla dichiarazione del servizio, `infra/edge/service.toml` (la stessa che
  legge homelab-edge). Nomi diversi: `group`/`admin_group` lì e `OIDC_ACCESS_GROUP`/`OIDC_ADMIN_GROUP` in
  `.env.production`, poi `infra/scripts/authelia-setup.sh` (o `kit/setup.sh` di homelab-edge) e `deploy.sh`.

### Togliere l'accesso a qualcuno

L'API emette le proprie sessioni, quindi togliere una persona dal gruppo in lldap non chiude quelle già aperte:

- **Subito**: nella pagina **Utenti** dell'app si spegne l'interruttore dell'account. Tutte le sessioni si chiudono
  e l'accesso resta bloccato anche se la persona è ancora nel gruppo.
- **Entro 30 giorni**: le sessioni valgono al massimo 30 giorni dall'ultimo passaggio da Authelia
  (`Auth:ReauthenticateAfter`); dopo, l'app chiede di entrare di nuovo e Authelia ricontrolla i gruppi. Chi non è
  più nel gruppo resta fuori.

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
- I dati eliminati restano nei backup per `BACKUP_KEEP_DAYS` giorni (vedi [Backup](backup.md)).

### Account delle versioni precedenti

Fino alla versione con l'accesso via email gli account li creava l'amministratore nell'app. Al primo accesso con
Authelia l'account esistente con **la stessa email** viene collegato all'utente di Authelia: viaggi, spese e foto
restano. Basta creare in lldap gli utenti con le stesse email. Le sessioni aperte con il vecchio accesso non valgono
più: alla prima apertura l'app chiede di entrare.

Dopo il primo accesso il legame è con l'identificativo di Authelia (`sub`): se in lldap cambia l'email, si aggiorna
anche in Travel Planner. Se l'email nuova è già di un altro account, l'accesso viene rifiutato (lo si vede nei log
dell'API). Se il database di Authelia va perso (o si passa a un'Authelia nuova senza copiarlo) gli identificativi
cambiano: al primo accesso gli account si ricollegano di nuovo per email.

## Installazione

La parte da fare una volta, oltre a [Produzione](produzione.md).

### Standalone

1. DNS: `auth.<dominio>` e `utenti.<dominio>` verso la VPS, come il dominio principale (Traefik ottiene da solo i
   certificati). Altri nomi: `AUTH_HOST` e `USERS_HOST`.
2. In `.env.production`: `COMPOSE_PROFILES=standalone`, server SMTP (`SMTP_*`, per le email di Authelia) e primo
   amministratore (`FIRST_ADMIN_USER`, `FIRST_ADMIN_EMAIL`, `FIRST_ADMIN_NAME`; l'identificativo non può essere
   `admin`, che è l'utente interno di lldap).
3. `infra/scripts/authelia-setup.sh`: lancia `infra/edge/setup.sh` del kit, che genera in `infra/edge/data/prod` i
   segreti (chiave per firmare i token, segreti dei client, chiave che cifra il database di Authelia, segreti di
   lldap) e la configurazione, avvia lldap, crea i gruppi e il primo amministratore e chiede la sua password (vuota =
   la sceglierà con "Reimposta la password?"), poi avvia Traefik, Authelia e il backup dell'accesso.
4. `infra/scripts/deploy.sh`.

Lo script si può rilanciare dopo aver cambiato dominio, SMTP o gruppi: segreti, utenti e passkey restano.

Cosa c'è in `infra/edge/data/prod` (salvato ogni notte dal backup del kit, vedi [Backup](backup.md#accesso)):

| Cartella | Contenuto |
|---|---|
| `authelia/` | `configuration.yml` generato (non modificarlo: si rigenera), database SQLite di Authelia (passkey, sessioni, consensi, identificativi degli utenti) |
| `secrets/` | segreti e chiavi; `oidc_client_immich` va incollato nelle impostazioni OAuth di Immich |
| `lldap/` | database di lldap: utenti, gruppi, password cifrate |
| `lldap-secrets/` | copia dei segreti di lldap, rifatta a ogni setup |
| `letsencrypt/` | certificati di Traefik |

### Dietro homelab-edge

1. In homelab-edge `services.toml` include la dichiarazione di Travel Planner,
   `"../Travel-planner/infra/edge/service.toml"` (repository uno accanto all'altro), e nel suo `.env` c'è
   `TRAVEL_PLANNER_HOST`; poi il suo `kit/setup.sh`.
2. In `.env.production` di Travel Planner: `COMPOSE_PROFILES=` (vuoto), `EDGE_EXTERNAL=true`, gli stessi
   `AUTH_HOST`/`USERS_HOST` di homelab-edge e i percorsi dei suoi file:
   `OIDC_CLIENT_SECRET_FILE=../../homelab-edge/kit/data/prod/secrets/oidc_client_travel_planner` e
   `ACCESS_BACKUP_DIR=../../homelab-edge/backups` (percorsi relativi a `infra/`).
3. `infra/scripts/deploy.sh` (controlla che la rete `edge` esista).

### Da una versione fino alla M42

Fino alla M42 Authelia e lldap erano nel compose di Travel Planner, con i dati in `infra/data/authelia`, e Caddy
riceveva l'HTTPS sulle porte 80 e 443. Gli utenti non si ricreano, si spostano i dati:

- **Standalone**: dopo `git pull`, adeguare `.env.production` al nuovo esempio (`AUTH_DOMAIN`/`USERS_DOMAIN`
  diventano `AUTH_HOST`/`USERS_HOST`; `COMPOSE_PROFILES=standalone`, `BASE_DOMAIN`, `TRAVEL_PLANNER_HOST`; lasciare
  `LDAP_BASE_DN=dc=travelplanner,dc=local`, scritto nei dati di lldap), poi `infra/scripts/authelia-setup.sh`. La
  prima volta lo script ferma Caddy, Authelia e lldap e copia segreti, database di lldap e database di Authelia in
  `infra/edge/data/prod`: password, passkey, identificativi degli utenti e segreto di Immich restano. I dati di prima
  restano in `infra/data/authelia`: cancellarli dopo aver verificato l'accesso. Poi `infra/scripts/deploy.sh`.
- **Verso homelab-edge**: stessa copia dei dati nella cartella `kit/data/prod` di homelab-edge (sua guida
  "Migrazione da Travel Planner"), poi i passi di [Dietro homelab-edge](#dietro-homelab-edge).

Con il nuovo accesso servono password e passkey: al primo accesso dopo l'aggiornamento ognuno registra la sua
passkey con il codice via email.

### Dettagli tecnici

- Flusso **Authorization Code con PKCE** (S256), Travel Planner client confidenziale (`client_secret_basic`).
  State, nonce e verificatore PKCE stanno nel database dell'API (dello state solo l'hash) e valgono una volta.
- Authelia fa entrare solo chi è nel gruppo del servizio (regola di accesso generata dal kit) e risponde agli altri
  con `access_denied`: l'API lo mostra come "account non abilitato". Il consenso è implicito, quindi non c'è un
  "Annulla" che arrivi così. L'API ricontrolla comunque i gruppi nel token.
- L'API verifica l'`id_token` (firma con le chiavi pubblicate da Authelia, issuer, audience, scadenza, nonce) e legge
  `sub`, `email`, `name` e `groups`; se gruppi o email mancano li chiede a `userinfo`.
- L'API raggiunge Authelia con l'indirizzo pubblico (deve coincidere con l'issuer dei token): sulla rete `edge` quel
  nome porta direttamente a Traefik (alias di rete del kit), con il certificato vero e senza passare dal router.
- Authelia non ha un'uscita centralizzata: **Esci** nell'app chiude la sessione di Travel Planner, non quella di
  Authelia (che scade da sola: 12 ore di inattività, al massimo un giorno, un mese con "Ricordami").
- Endpoint: `GET /api/auth/oidc/start?target=web|android&returnUrl=…`, `GET /api/auth/oidc/callback`,
  `POST /api/auth/oidc/exchange`. Sul web `returnUrl` deve essere dell'app (`Oidc:WebAppUrl` o
  `Cors:AllowedOrigins`); su Android il ritorno è `travelplanner://auth`.

### Problemi con le passkey

- **Codice per registrare la passkey non arrivato**: impostazioni `SMTP_*` e `docker compose logs authelia`.
- **"Rate Limit Exceeded"**: troppe richieste del codice in poco tempo; aspettare qualche minuto.
- **Passkey persa**: entrare con un'altra e cancellarla dalle impostazioni di Authelia; se non ce ne sono altre:

    ```bash
    docker compose -f infra/docker-compose.yml --env-file infra/.env.production exec authelia \
      authelia storage user webauthn delete <utente> --all --config /config/configuration.yml
    ```

- **Cambio di `AUTH_HOST` o `BASE_DOMAIN`**: le passkey sono legate al dominio e vanno registrate di nuovo.

## In sviluppo

```bash
docker compose -f infra/docker-compose.dev.yml --env-file infra/.env up -d
infra/scripts/auth-dev.sh
```

`auth-dev.sh` lancia `infra/edge/dev.sh` del kit: genera configurazione e segreti in `infra/edge/data/dev`, avvia
Mailpit, lldap e Authelia (profilo `standalone` del compose di sviluppo) e crea gli utenti di prova, tutti con password
`travelplanner-dev`:

| Utente | Email | Gruppi |
|---|---|---|
| `amministratore` | `admin@travelplanner.local` | tutti (`travel-planner`, `travel-planner-admin`, `immich`, `immich-admin`, `lldap_admin`) |
| `bea` | `bea-42499@example.com` | `travel-planner` |
| `ospite` | `ospite@travelplanner.local` | nessuno: Authelia non lo fa entrare, l'app mostra "account non abilitato" |

- **HTTPS**: Authelia vuole HTTPS anche in sviluppo. Lo serve da sé con un certificato autofirmato su
  <https://127.0.0.1:9091>: va accettato una volta nel browser. L'API di sviluppo si fida solo di quel certificato
  (`Oidc:BackchannelCertificatePath`) e legge il segreto del client da `infra/edge/data/dev/secrets`.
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
- Spegnere: `docker compose -f infra/docker-compose.dev.yml --env-file infra/.env --profile standalone stop authelia lldap edge-mailpit`.
