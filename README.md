# Elevate
Elevate your STANDARD

App iOS personale che legge i dati da **Salute** (Fitbit Air tramite Google Health + iPhone/Apple Watch)
e li mostra in modo più compatto e leggibile. Solo lettura, niente server: i dati restano sul telefono.

## Design
"Strumento blu" (`design/DESIGN.md` e i mockup HTML in `design/`): fondo quasi nero, pannelli con bordo sottile, una sola famiglia di blu (i punteggi si distinguono per luminosità: recupero blu chiaro, sonno azzurro, sforzo bianco), corallo solo per gli avvisi, numeri in SF Mono. Palette in `Theme.swift`, componenti (pannello, anelli, barra, tessera, pillola, etichetta di sezione) in `DesignSystem.swift`, ognuno con una Preview. Barra in basso: la TabView di sistema (Home · Nutrizione · Allenamento · Biologia) con il colore brand; i fogli della sessione sono alti quanto il contenuto (`fittedSheet` / `fittedFormSheet`); i tastierini numerici hanno il tasto "Fine" (`keyboardDoneButton`).

## Schermate
Tutto è toccabile: tessere e biomarcatori della Home aprono il grafico della metrica, la card Nutrizione apre la scheda Nutrizione, gli eventi della giornata aprono Sonno/Attività, i grafici mostrano il valore del punto toccato.

- **Home** – griglia 2×2 di anelli Recupero (con VFC e FC) · Sonno (durata/fabbisogno, debito) · Sforzo (corona dell'intervallo ottimale) · Passi (tocca un anello per vedere da cosa dipende il punteggio), frase di coaching, stress della giornata ed energia, "Monitor della salute" (FR, FCR, VFC, SpO₂, Temp, Sonno con giudizio rispetto al tuo normale), settimana e nutrizione affiancate, sequenza temporale della giornata (barra delle 24 ore ed elenco), biomarcatori con tendenza a 90 giorni. Ingranaggio in alto: fabbisogno di sonno e obiettivo passi.
- **Diario settimanale** (Home → "Questa settimana", oppure icona calendario in Nutrizione): per ogni settimana peso medio (e differenza dalla precedente), calorie medie vs obiettivo, sgarri, passi medi, allenamenti fatti/previsti; giorno per giorno peso, calorie, allenamenti di Elevate e altri da Salute (bici, cardio…), ✅, sgarro e note. Il peso arriva da Salute (bilancia). Tocca un giorno per sgarro, calorie a mano, tipo di giornata e nota. Le calorie a mano sono il totale del giorno (sostituiscono gli alimenti registrati) ed entrano nella media; gli sgarri non entrano mai nella media (`Journal/DayCalories.swift`). "Copia come nota" genera il testo nel formato del tuo diario con la media. Icona bandiera: fase (cut/bulk) e numerazione delle settimane.
- **Obiettivo calorico per tipo di giornata**: Nutrizione → 🎯 → "Obiettivi diversi per tipo di giornata" (es. Allenamento 2300, Cardio 2000, Refeed 2800; proteine e grassi fissi, carboidrati calcolati). Ogni routine della scheda ha il suo tipo, e c'è un tipo per i giorni di riposo; nel giorno di Nutrizione puoi cambiarlo a mano.
- **Biologia** – dettagli di Sonno, Cuore, Attività e Recupero con grafici.
- **Periodo** (in tutti i grafici) – selettore 7G / 30G / 90G / 1A / Tutto applicato al tocco, frecce per il periodo precedente o successivo della stessa lunghezza, "Personalizzato" per scegliere le date.
- **Nutrizione** (stile Yazio, solo inserimento alimenti) – riepilogo con le kcal mangiate in grande, obiettivo e disponibili (come nella scheda della Home), e barre dei macro; Colazione, Pranzo, Cena, Spuntini con il loro obiettivo, ricavato dalle **quote dei pasti**; dettaglio del pasto (`design/N-Pasto.html`) con kcal e C/P/G sulla quota, + in alto per aggiungere, tocca per cambiare la quantità e scorri per togliere; anche i cibi di altre app (sola lettura, con fonte e orario) contano nel totale del pasto, così coincide con la riga della schermata principale; "Aggiungi alimento" (`design/N-Aggiungi.html`) con il pasto cambiabile dal titolo e il riepilogo di cosa hai aggiunto, codice a barre dentro il campo di ricerca, filtri in una riga e un + per risultato (aggiunge con l'ultima quantità; il nome apre la scelta della quantità); aggiunta tramite ricerca su Open Food Facts, codice a barre, Recenti / Preferiti / Frequenti o "Crea" alimento dall'etichetta; **Alimenti base** (265 alimenti senza codice a barre: frutta, verdura, pasta e riso crudi/cotti, carne, pesce, formaggi…, valori Ciqual 2025 ANSES) con ricerca istantanea e sfoglia per categoria; inserimento anche per i giorni futuri (vanno in Salute quando arriva l'ora del pasto); quantità in grammi o porzioni; "Dettagli" con tutti i nutrienti. Ogni alimento viene salvato anche in Salute (calorie, macro, fibre, zuccheri, grassi saturi, sodio). Obiettivi (icona bersaglio): calorie + percentuali oppure grammi dei macro con calorie calcolate. **Quote dei pasti** (Obiettivi → "Modifica le quote dei pasti", o dall'editor di un tipo di giornata; `MealSplit.swift`, `MealSplitEditor.swift`): per l'obiettivo fisso e per ogni tipo di giornata, quota di ogni pasto in percentuale o in grammi/kcal; con "Macro in proporzione" ogni pasto ha la ripartizione dei macro della giornata, altrimenti C/P/G si scelgono pasto per pasto e le kcal del pasto ne derivano (4/4/9). Si salvano sempre percentuali (chiavi `mealSplit` e `mealSplitsByType`, JSON); senza niente salvato valgono 30/40/25/5. Nessuna normalizzazione nascosta: se un totale non fa 100% (o i grammi non tornano con l'obiettivo, a meno di 0,5 g di arrotondamento) Salva è disattivato e la differenza è in corallo, con "Porta a 100" come aiuto. Un tipo senza quote proprie usa quelle dell'obiettivo fisso; scritte in grammi, le quote seguono in proporzione eventuali cambi dell'obiettivo.
- **Allenamento** (stile Hevy) – schermata Allenamento con "Inizia un allenamento vuoto" e i programmi come cartelle di routine (▾ nome, OGGI sulla routine del giorno, "Avvia la routine"). Allenamento in corso: Durata/Volume/Serie, per ogni esercizio *Postazione*, *Recupero* (ruota) e *Nota*, colonne # · PRECEDENTE · KG · RIP · RIR · ✓ (PRECEDENTE: "102,5 × 12" senza unità e sotto, più piccolo, "RIR 1", "Ced." o la sigla della tecnica; negli unilaterali anche il lato, `Fitness/PreviousSetText.swift`; RIR: prima la tecnica, "Ced." o il RIR fatti, poi sbiaditi quelli previsti dalla scheda, `Fitness/RIRColumnMark.swift`; la pausa tra le parti esiste solo per rest-pause e myo-reps, non per drop set e parziali; sotto ogni serie, da sola lettura, la nota che la stessa serie aveva la volta scorsa), scorri a sinistra per eliminare una serie, menu ⋮ con **Non confrontare**, **Riordina**, **Sostituisci**, Rimuovi; timer manuale in alto; Impostazioni (timer predefinito, schermo acceso, RIR) e Abbandona. **Note** di 3 tipi: fissata all'esercizio (sempre), fissata alla routine (quell'esercizio in quella scheda), solo questo allenamento. A fine allenamento, se hai **sostituito esercizi o cambiato l'ordine**, il foglio "Modifiche alla routine" elenca ogni modifica con un interruttore (acceso = tienila la prossima volta) e un solo "Termina allenamento". **Progressi** per esercizio con punti colorati (come da scheda / ordine diverso / al posto di un altro) e, se l'hai fatto su più postazioni, una serie per postazione con le sue schede (variazione, sessioni, stato); linee tratteggiate nei giorni in cui è stato sostituito, storico con le note dei cambi; grafici toccabili.
- **Postazioni** – cavi e macchine diverse danno carichi non confrontabili: nella sessione scegli la postazione (o ne crei una), Elevate propone l'ultima usata e la prima volta può assegnarla alle sessioni passate senza postazione (con il numero di sessioni). PRECEDENTE, riepilogo, Logbook e grafico confrontano solo sulla stessa postazione. Una sessione peggiore è grigia; in corallo solo la **regressione**: le ultime 2 sessioni sotto la mediana delle 5 precedenti di più del 2,5% (`Fitness/Progression.swift`). "Non confrontare" (menu ⋮ nella sessione e nel Logbook) toglie una sessione dai confronti. Per ogni esercizio della scheda: ripetizioni min–max e RIR obiettivo generali oppure **diversi per ogni serie**; RIR registrato per serie (0–5) con **Cedimento** oltre RIR 0. Libreria di ~150 esercizi, programmi settimanali o a ciclo, con durata in settimane o **senza scadenza**, logbook, volume settimanale e serie per muscolo.

### Come sono calcolati i punteggi
- **Sonno**: durata vs fabbisogno (50%), efficienza (20%), profondo+REM (20%), regolarità dell'orario (10%).
- **Recupero**: HRV vs tua media 30 gg (50%), frequenza a riposo vs media (30%), punteggio sonno (20%).
- **Sforzo**: dal battito rispetto alla frequenza massima (automatica 220 − età, oppure scelta in Impostazioni → Frequenza cardiaca). Durante gli allenamenti ogni minuto pesa exp(6 × (FC/FCmax − 0,5)) punti; fuori dagli allenamenti contano 3 punti i minuti sopra il 54% della massima; gli allenamenti senza battito sono stimati dalla durata; senza nessun battito nel giorno restano le calorie attive. Punteggio = 100 × (1 − e^(−carico/250)). Parametri tarati su 33 giorni contro Bevel (errore medio ~7 punti).

## Apple Watch e Live Activity
- **Apple Watch** (target *ElevateWatch Watch App*): quando avvii una routine sull'iPhone compare la serie da fare; carico e ripetizioni con la Digital Crown, RIR/Cedimento, ✓ Fatto; recupero a schermo intero con vibrazione; lista esercizi ("Fai questo ora"); frequenza cardiaca, calorie e Termina. A fine allenamento è il Watch a salvarlo in Salute con il battito.
- **Live Activity** (target *ElevateWidgetsExtension*): esercizio e serie in corso, conto alla rovescia del recupero o durata, sulla schermata di blocco e nella Dynamic Island.
- Installazione sul Watch: Modalità sviluppatore attiva sull'orologio, schema "ElevateWatch Watch App" con il Watch come destinazione, ▶︎.

## Prima di tutto: far arrivare il Fitbit in Salute
App **Google Health** sull'iPhone → impostazioni → Apple Salute → attiva la condivisione (servono la versione 5.05 o successiva e i permessi per sonno, parametri vitali, passi e allenamenti).

## Installare sull'iPhone
1. Apri `Elevate.xcodeproj` con Xcode 16 o successivo.
2. Clicca sul progetto **Elevate** → target **Elevate** → *Signing & Capabilities* → *Team*: scegli il tuo Apple ID (aggiungilo da Xcode → Settings → Accounts se non c'è).
   - Se dice che il bundle identifier è già in uso, cambialo (es. `it.solaroli.enrico.elevate`).
   - Controlla che compaia la capability **HealthKit** (è già nel file entitlements).
3. Collega l'iPhone col cavo, sceglilo in alto come destinazione e premi ▶︎ (Cmd+R).
4. Sull'iPhone la prima volta: Impostazioni → Generali → VPN e gestione dispositivi → autorizza il tuo profilo sviluppatore. Su iOS 16+ attiva anche Impostazioni → Privacy e sicurezza → **Modalità sviluppatore**.
5. Apri Elevate → *Consenti accesso a Salute* → attiva tutte le categorie.

Con un Apple ID gratuito l'app scade dopo 7 giorni: basta ricollegare il telefono e premere di nuovo ▶︎.
Con l'Apple Developer Program (99 €/anno) dura un anno.

## Se il progetto non si apre
Xcode → File → New → Project → iOS App (SwiftUI, nome Elevate), poi trascina dentro i file `.swift` della cartella `Elevate/`,
aggiungi la capability HealthKit e in Info la chiave *Privacy – Health Share Usage Description*.

## Struttura del codice
- `HealthService.swift` – tutte le query HealthKit (valori giornalieri, FC a blocchi, notti di sonno, allenamenti)
- `Metric.swift` – metriche, unità, formati, colori, statistiche
- `Sleep.swift` – modello delle fasi del sonno
- `Components.swift` – riquadri, grafici e righe di statistiche riutilizzabili
- `*View.swift` – le cinque schermate


## Punteggi (modello Bevel) — 30 ottobre 2026
- `Scores.swift`: motore riscritto. Sonno = 60% durata su fabbisogno dinamico (base + ¼ debito 7 gg + extra sforzo) + profondo/REM vs tuo normale, efficienza, calo FC notturno, regolarità. Recupero = posizione nella tua storia (percentile+z) di HRV 45%, FC riposo 30%, respirazione 10%, temperatura 5%, sonno 10%. Sforzo = carico logaritmico dal battito rispetto alla FC massima (peso continuo negli allenamenti, minuti attivi nel resto della giornata, blocchi da 10 minuti così oggi e i giorni passati danno lo stesso valore), con intervallo ottimale 0,466–0,886 × recupero. Stress = (FC−FCriposo)/FCriposo×68 corretto con HRV, allenamenti esclusi; fasce <25/25–50/>50. Energia stimata.
- `ScoreHistory.swift`: calcola gli ultimi 370 giorni → Home, calendari, trend. Il battito a 10 min si legge a blocchi di 30 giorni (su un anno intero la query falliva): un blocco che fallisce non svuota gli altri, gli errori vanno in Console.app (sottosistema it.solaroli.elevate) e restano i dati del caricamento precedente; i giorni rimasti senza battito lo dicono in Home e nel dettaglio di sforzo e stress.
- `ScoreViews.swift`: dettaglio punteggio stile Bevel (anello, 2 stat, coaching, "da cosa dipende", cronologia, (i) spiegazione).
- `TrendViews.swift`: schede e dettaglio dei trend con fascia normale.
- `ScoreCalendarViews.swift`: calendario mensile ad anelli, intestazione con data, calendario della Home.
- `StressEnergyViews.swift`: grafico stress giornaliero.

## Fitness → Panoramica (stile Bevel) — 30 ottobre 2026
- `Fitness/TrainingLoad.swift`: carico cardiaco (dal carico interno di sforzo ÷ 6) e muscolare (4 punti/serie × intensità RIR), acuto 7 gg vs cronico 42 gg, stati Calibrazione/Insufficiente/Vicino al picco/Mantenimento/Produttivo/Affaticato/Eccessivo, ottimale 0,8–1,3 × cronico; recupero per gruppo muscolare (fatica esponenziale τ 60/45/34 h, capacità settimanale); focus cardio e zone 0–5 sugli allenamenti del periodo.
- `Fitness/FitnessOverviewView.swift`: striscia settimana, due quadranti del carico, card cardio (attività, kcal, VO₂max, focus, zone), card forza (set, volume, recupero muscolare), dettagli con grafico carico/fascia ottimale, figura fronte/retro colorata, lista muscoli.
- Dettaglio allenamento: distribuzione del carico muscolare della sessione.
