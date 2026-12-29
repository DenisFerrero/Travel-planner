# Travel Planner

App web e Android per preparare un viaggio con amici e famiglia: si salvano i luoghi che interessano, si
costruiscono le giornate tappa per tappa e l'app calcola percorsi e orari a piedi, in bici, in auto o con i mezzi
pubblici. Il viaggio si modifica insieme in tempo reale e resta consultabile anche senza rete.

![Una giornata del viaggio: timeline delle tappe con tratte e orari, mappa con il percorso](screens/trip_day_hotel_desktop.png#only-light){ .screen }
![Una giornata del viaggio: timeline delle tappe con tratte e orari, mappa con il percorso](screens/dark_trip_day_desktop.png#only-dark){ .screen }

<div class="phones" markdown>
<figure markdown>
![Elenco dei viaggi](screens/trips_mobile.png#only-light){ .screen }
![Elenco dei viaggi](screens/dark_trips_mobile.png#only-dark){ .screen }
<figcaption>I viaggi, con quelli disponibili offline</figcaption>
</figure>
<figure markdown>
![Timeline della giornata](screens/trip_day_mobile.png#only-light){ .screen }
![Timeline della giornata](screens/dark_trip_day_mobile.png#only-dark){ .screen }
<figcaption>La giornata: tappe, tratte, orari</figcaption>
</figure>
<figure markdown>
![Tratta con i mezzi pubblici](screens/leg_transit_mobile.png#only-light){ .screen }
![Tratta con i mezzi pubblici](screens/dark_leg_transit_mobile.png#only-dark){ .screen }
<figcaption>Come arrivare con i mezzi</figcaption>
</figure>
<figure markdown>
![Spese del viaggio](screens/budget_mobile.png#only-light){ .screen }
![Spese del viaggio](screens/dark_budget_mobile.png#only-dark){ .screen }
<figcaption>Spese e conti tra i partecipanti</figcaption>
</figure>
</div>

## In breve

- **Luoghi** salvati una volta e riusati in ogni viaggio, cercati su OpenStreetMap.
- **Giornate** con tappe riordinabili, orari calcolati a cascata, orari fissi e orari di apertura controllati.
- **Percorsi reali** con Valhalla (piedi, bici, auto) e OpenTripPlanner (mezzi pubblici), facoltativi:
  senza, l'app usa tempi stimati e lo dice.
- **Ottimizzazione** dell'ordine delle tappe con Google OR-Tools.
- **Collaborazione** in tempo reale, con [ruoli](ruoli.md) e gestione dei conflitti; **proposte e voti** per
  decidere insieme.
- **Carte d'imbarco** `.pkpass` lette nell'app: volo, prenotazione e posto già compilati.
- **Condivisione** da altre app su Android: un link di Google Maps diventa un luogo, un PDF un documento.
- **Offline** su Android: viaggi, modifiche in coda e mappe scaricate.
- **Spese e documenti** del viaggio, con i conti già pareggiati, budget previsto, cambi della BCE e foto degli
  scontrini.
- **Liste** da fare e dei bagagli, con **liste modello** da riusare in ogni viaggio.
- **In viaggio**: la scheda Oggi, Naviga, il ritardo del gruppo, **Cosa c'è qui vicino**, il diario e il widget
  Android.
- **Foto** del viaggio in un album [Immich](foto.md) condiviso, ordinate per giornata e tappa.
- **Duplica** un viaggio o copia una giornata per usarli come modello.
- **Meteo** delle giornate dei prossimi 16 giorni; **avviso pioggia** ora per ora sulle tappe all'aperto, con una
  notifica al gruppo la sera prima e lo scambio con una giornata vicina senza pioggia.
- **Esportazione** in PDF, calendario (.ics) e tracce GPX, **calendario in abbonamento** sempre aggiornato.
- **Notifiche** nell'app, sul telefono e nel browser sulle modifiche degli altri e sulle spese che ti riguardano,
  subito e cifrate per il dispositivo.
- **Italiano, inglese e spagnolo**, scelti dalla lingua del dispositivo o dall'account.
- **Tema chiaro e scuro**, dal dispositivo o scelto nell'account, mappa compresa.
- **Accesso unico con Authelia**, lo stesso per Travel Planner e le foto in Immich; utenti e gruppi in lldap.
- **I tuoi dati**: esportazione in un archivio ZIP ed eliminazione dell'account; per gli amministratori la pagina
  **Stato del sistema**.

## Da dove partire

| Per | Leggi |
|---|---|
| Installarla sul server di casa e tenerla aggiornata | [Produzione e aggiornamenti](produzione.md) |
| Avere mappe proprie e percorsi reali | [Mappe e percorsi](mappe-e-percorsi.md) |
| Distribuire l'app ai telefoni | [App Android](android.md) |
| Lavorare sul codice | [Architettura](architettura.md) e [Ambiente di sviluppo](sviluppo.md) |

Il codice è su [GitHub](https://github.com/DenisFerrero/Travel-planner). Le immagini di questo sito sono i
riferimenti grafici dei test dell'app: cambiano solo quando cambia l'app.
