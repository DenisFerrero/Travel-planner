# Ruoli e visibilità

In Travel Planner i permessi stanno su due livelli: il **ruolo nell'applicazione**, che viene dai gruppi di lldap,
e il **ruolo in ogni viaggio**, che decide il proprietario del viaggio. In nessun caso qualcuno vede i viaggi a cui
non partecipa, nemmeno l'amministratore.

## Ruolo nell'applicazione

| Ruolo | Come si ottiene | Cosa vede in più |
|---|---|---|
| **Utente** | gruppo `travel-planner` in lldap | i propri viaggi, i propri luoghi e il proprio account |
| **Amministratore** | anche il gruppo `travel-planner-admin` | la pagina **Utenti** e lo **Stato del sistema** |

Il ruolo si ricalcola a ogni accesso con Authelia (vedi [Utenti e gruppi](accesso.md#utenti-e-gruppi)).

Nella pagina **Utenti** l'amministratore:

- vede gli account con nome, email, ruolo e ultimo accesso;
- blocca o riattiva un account, chiudendo subito le sue sessioni;
- elimina un account di un altro. L'anteprima dell'eliminazione mostra i nomi e le date dei viaggi di quella
  persona, i partecipanti a cui passarli e i suoi saldi aperti: è l'unico caso in cui l'amministratore vede
  qualcosa dei viaggi altrui, e solo i nomi;
- apre la pagina di lldap con **Gestisci utenti**, dove si creano gli account e si assegnano i gruppi.

Lo [Stato del sistema](funzionalita.md#stato-del-sistema) mostra servizi, backup, disco e lavori periodici, senza
dati dei viaggi.

## Ruolo nel viaggio

Chi crea un viaggio ne è **proprietario** e aggiunge gli altri partecipanti con un ruolo: **può modificare**
(predefinito) o **può vedere**. Lo stesso account può essere proprietario di un viaggio e solo spettatore in un
altro.

| | Può vedere | Può modificare | Proprietario |
|---|:---:|:---:|:---:|
| Vedere tutto il viaggio: programma, spese e saldi, documenti, liste, foto, meteo e avvisi di pioggia | ✓ | ✓ | ✓ |
| Naviga, Cosa c'è qui vicino, salvare una tappa tra i propri luoghi | ✓ | ✓ | ✓ |
| Esportare (PDF, calendario, GPX) e copiare l'intero viaggio in un viaggio nuovo | ✓ | ✓ | ✓ |
| Vedere la cronologia delle modifiche e le tappe eliminate | ✓ | ✓ | ✓ |
| Caricare foto | ✓ | ✓ | ✓ |
| Scrivere nel diario (modificare ed eliminare solo le proprie voci) e votare le tappe | ✓ | ✓ | ✓ |
| Proposte: proporre, aggiungere opzioni, votare; modificare o chiudere le proprie proposte | ✓ | ✓ | ✓ |
| Spuntare le proprie voci "per ognuno" e quelle di cui ci si occupa | ✓ | ✓ | ✓ |
| Modificare programma, giornate, tappe, alloggi, spostamenti e anticipi; ottimizzare; scambiare giornate | | ✓ | ✓ |
| Recuperare una tappa eliminata negli ultimi 30 giorni | | ✓ | ✓ |
| Segnare "ci siamo stati", indicare il ritardo del gruppo | | ✓ | ✓ |
| Spese, budget, documenti e scontrini | | ✓ | ✓ |
| Liste da fare e bagagli: aggiungere, modificare, riordinare, usare una lista modello | | ✓ | ✓ |
| Proposte degli altri: modificarle, chiuderle, aggiungere l'opzione scelta come tappa | | ✓ | ✓ |
| Divisione delle foto per persona, copiare una giornata in questo viaggio | | ✓ | ✓ |
| Aggiungere o togliere partecipanti e cambiarne il ruolo | | | ✓ |
| Eliminare il viaggio | | | ✓ |

- Un viaggio ha sempre almeno un **proprietario**: l'ultimo non può cambiare ruolo né uscire finché non ce n'è un
  altro.
- Chiunque può **uscire** da un viaggio. Chi elimina il proprio account sceglie a chi passa i viaggi di cui è unico
  proprietario (vedi [Eliminare l'account](funzionalita.md#esportare-i-dati-ed-eliminare-laccount)).
- Il ruolo non cambia le **notifiche**: arrivano ai partecipanti interessati, anche a chi può solo vedere (le spese
  solo a chi le ha pagate o le divide, vedi [Notifiche](funzionalita.md#notifiche)).
- Le **foto** in Immich: l'album del viaggio è condiviso con tutti i partecipanti che hanno un account Immich (vedi
  [Foto con Immich](foto.md)). Da Travel Planner le foto non si eliminano.

## Cose sempre personali

Solo chi li ha creati vede:

- i **luoghi salvati**;
- le **liste modello**;
- il **link del calendario** in abbonamento;
- le **impostazioni** dell'account (lingua, tema) e le notifiche ricevute.

## Il limite: dentro un viaggio si vede tutto

Non si può nascondere una parte di un viaggio a qualcuno che vi partecipa. Chi partecipa vede tutto, spese e
documenti compresi, anche con il ruolo **può vedere**. Per tenere qualcosa riservato serve un viaggio separato.
