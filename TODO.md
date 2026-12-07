# TODO

Comportamenti strani o limiti trovati mentre si faceva altro. Si decide insieme cosa fare.

## Aperti

- **Google Health: a freddo senza rete la VFC manca.** Se Google non risponde, `ScoreHistory` tiene la VFC del
  caricamento precedente solo finché l'app resta in memoria: riaperta senza rete (o con l'accesso scaduto,
  ogni 7 giorni in modalità Testing) il recupero è parziale e le altre schermate mostrano la VFC come
  mancante. Servirebbe salvare l'ultima VFC letta; dove salvarla va deciso (regola 5).
- **Testo delle impostazioni di Google Health più ottimista del vero.** `GoogleHealthSettings.swift:37` dice che
  senza rete "la VFC resta ferma all'ultimo valore letto", ma vale solo finché l'app resta in memoria (vedi la
  voce sopra): a freddo la VFC manca. Da correggere insieme alla decisione su dove salvare l'ultima VFC.
- **Zone cardiache definite in due modi.** Il dettaglio dell'allenamento (`WorkoutDetailView`) usa la % della
  FC massima, il focus cardio (`CardioFocus.compute`) la % della riserva cardiaca; ora anche lo sforzo usa la
  FC massima. Da uniformare (e aggiornare il testo "Le zone sono calcolate sulla tua riserva cardiaca").
- **Sforzo: l'attività intensa non registrata come allenamento pesa poco.** Fuori dagli allenamenti ogni minuto
  sopra il 54% della massima vale 3 punti fissi, anche a battito alto: una corsa non registrata conta meno
  della stessa corsa registrata. Scelta della taratura su Bevel; da rivedere se dà fastidio.

- **Test di interfaccia: primo avvio a volte senza argomenti.** Dopo la reinstallazione, in circa metà dei
  giri `XCUIApplication.launch()` si agganciava a un processo dell'app partito senza `-uiTesting` né
  variabili d'ambiente (app normale, quindi database vero del simulatore). Causa non trovata (sospetti:
  l'app o la Live Activity rimaste dal giro precedente). Rimedio in `StationFlowUITests.setUp`: avvio,
  chiusura e nuovo avvio (8 giri su 8 riusciti), più un controllo che ferma il test se compare un
  allenamento in corso. Il telefono non è coinvolto: i test girano solo sul simulatore.
- **Avviso di XCTest "Invalid frame dimension (negative or non-finite)".** Compare nel test di interfaccia
  subito dopo aver scelto l'esercizio (chiusura dell'elenco esercizi / riga nuova della sessione). Non è
  un avviso di compilazione e il test passa; da capire quale vista ha per un attimo una cornice non valida.

- **Altri campi decimali con `TextField(value:format:)`.** Sul telefono il peso delle serie perdeva la virgola
  mentre si scriveva (in simulatore non si riproduce); corretto con `DecimalField`. Usano ancora il vecchio
  campo: peso a mano nel diario (`WeeklyJournalView.swift:473`), quantità di un alimento
  (`FoodDetailView.swift:162`), grammi degli alimenti esterni (`ExternalFoods.swift:201`), valori
  dell'alimento personalizzato (`CustomFoodView.swift:93`). Da provare sul telefono e, se perdono la
  virgola, passare a `DecimalField`.

Trovati durante la fase 5 (dati mancanti), non corretti:
- **Notti senza fasi più generose.** Con un dispositivo che scrive solo "addormentato" il sonno usa solo durata
  ed efficienza e i pesi si ridistribuiscono: in `MissingDataTests` una notte così vale ~94, una notte con fasi
  e senza battito ~76. Chi non ha le fasi può avere punteggi più alti di chi le ha; da decidere se va bene.
- **HRV e VFC mescolati nei testi.** Alcuni testi dicono "VFC" (note del recupero, Home), altri "HRV" (nome del
  fattore, coaching: "Mancano HRV o frequenza a riposo…"). Da scegliere un termine, magari con la
  localizzazione (fase 7).
- **Testi "presunto" per un attimo.** Nelle Impostazioni (età) e nella partita di basket (peso) compare il testo
  del valore presunto finché Salute non risponde, poi cambia. Innocuo ma si vede; servirebbe uno stato
  "in caricamento".
- **`-uiTesting`: lo storico dei punteggi legge la Salute vera, non quella finta.** `ScoreHistory.shared` nasce
  con `LiveHealth.source` (HealthService), mentre le viste ricevono `MockHealth` dall'Environment. Nei test di
  interfaccia quindi anelli, carico, Panoramica e calendario degli allenamenti leggono la Salute del simulatore
  (vuota), e il Monitor (MockHealth) no: è la causa di "sonno nel Monitor ma anello vuoto". Trovato il
  06/12/2026 scrivendo il test del calendario, che per ora non controlla il numero di allenamenti. Correzione
  probabile: in DEBUG con `UITesting.isActive` creare lo storico con `MockHealth()`; da decidere insieme.
- **Codice morto: `ZoneMinutes` in `Scores.swift`.** Struttura delle zone cardiache che nessuno usa più (le zone
  si calcolano in `CardioFocus.compute` e in `WorkoutDetailView`, solo dentro gli allenamenti). Da togliere.

- **Etichetta della fascia di stress incoerente.** `StressResult.level` dice "Medio" per 25–50, mentre la
  spiegazione dello stress (`ScoreKind.explanation`) e `stressCoaching` dicono "moderato". Da uniformare,
  probabilmente con la localizzazione (fase 7). Fotografato da `CharacterizationTests/typicalStress`.
- **Serie di esercizi non più in libreria.** Se l'esercizio di una sessione non è più nella libreria (es.
  personalizzato ed eliminato), `LoggedExercise` ha solo la chiave e le sue serie non contano più nel
  recupero né in `sets`/`volume` (fotografato da `MuscleRecoveryTests/unknownExerciseCountsNothing`).
  Soluzione possibile: salvare i muscoli anche in `LoggedExercise`, ma è una modifica dello schema
  SwiftData: da decidere esplicitamente (regola 5).

- **Verifica: `removeDuplicateWorkouts` e gli allenamenti del Watch.** Dubbio: il confronto `==` con il
  bundle dell'iPhone (`it.solaroli.elevate`) ignora per sbaglio quelli del Watch (`it.solaroli.elevate.watchkitapp`)?
  Valutazione: no, il `==` è voluto. Gli allenamenti del Watch finiscono tra gli "altri" (`others`), cioè quelli
  che si tengono: si cancella solo il doppione salvato dall'iPhone (`saveStrengthWorkout`, senza battito)
  quando nello stesso orario ce n'è uno di un'altra fonte, Watch compreso. Con `hasPrefix` il Watch
  diventerebbe "nostro" e il doppione dell'iPhone non verrebbe più tolto; inoltre un'app può cancellare
  solo i campioni che ha salvato lei. In pratica il doppione è raro: se l'allenamento sul Watch è attivo,
  l'iPhone non salva niente e lascia che salvi il Watch (`WorkoutSupport.swift`). Restano due limiti, non
  bug: due allenamenti di fonti diverse dall'iPhone (es. Elevate sul Watch e l'app Allenamento insieme)
  restano entrambi; il Diario usa invece la regola con `hasPrefix`, giusta lì (nasconde anche la forza
  salvata dal Watch, già nelle sessioni). Le due regole ora hanno un nome in `HealthWorkout`:
  `isFromElevate` (app o Watch, `hasPrefix`: Diario) e `isSavedByThisApp` (questa app sull'iPhone, `==`:
  `removeDuplicateWorkouts` e `saveStrengthWorkout`), testate in `HealthWorkoutTests/sourceRules`.
  Comportamento invariato; il prefisso `"it.solaroli.elevate"` resta scritto a mano in `isFromElevate`.

- **Home: dettaglio di VFC e FC a riposo non filtrato sul giorno scelto.** `HomeView.nightly` usa tutti i
  giorni dello storico, mentre le altre schede della Home usano `upTo(selectedDay)`: scegliendo un giorno
  passato, il dettaglio mostra comunque l'ultimo valore disponibile (con la data accanto, dal bug 2).
  Trovato correggendo il bug 2, non corretto.

- **Fase 5: temperatura del polso assente in Salute.** Sul telefono la query della temperatura restituisce 0
  valori (probabilmente Google Health non la esporta). Controllato leggendo il codice: senza valori la tessera
  "Temp" della Home ha `value: nil` e mostra "Nessun dato", la scheda trend "Temperatura del polso" mostra
  "Nessun dato", e nel recupero la temperatura manca (non vale 0). Da confermare sul telefono.
- **Altri `try?` silenziosi in `HomeView.load`.** Sonno, FC a riposo, VFC, respiro, SpO₂, temperatura, energia,
  battito di oggi, allenamenti e biomarcatori della Home trasformano ancora un errore in `[]` senza registrarlo.
  Lo storico (bug 3) ora registra gli errori e tiene i dati precedenti; la Home no. Trovato correggendo il bug 3,
  non corretto: da decidere se applicare la stessa regola.

- **Segnaposto del peso arrotondato a un decimale.** Nella sessione il segnaposto del campo KG (`kgPlaceholder` in
  `WorkoutSetRow.swift`, da `formatKg` con `%.1f`) mostra "41.2" se la volta scorsa erano 41,25 kg, e col punto
  invece della virgola. Il valore usato spuntando la serie senza scrivere il peso è quello giusto (41,25): è solo
  il testo. `formatKg` arrotonda a un decimale anche nel riepilogo e nel Logbook. Visto rifacendo la colonna
  PRECEDENTE (che ora mostra "41,25"), non cambiato.

## Per la fase UX

- **Righe dei Form e delle List con il grigio di sistema.** Impostazioni, obiettivi, editor e fogli usano
  `Form`/`List` con lo sfondo delle righe di iOS (grigio #1C1C1E), non il pannello #12151B con bordo: per
  cambiarlo serve `.listRowBackground` riga per riga (22 Form/List). Trovato nel passo del design, non fatto.
- **Simulatore: i tocchi arrivano in ritardo o sul bersaglio sbagliato.** Le schermate annidate (allenamento in
  corso, fogli) non si sono potute controllare a occhio sul simulatore: vanno provate sul telefono.
- **Testi visibili che citano altre app.** Nomi e commenti sono già senza marchi; restano questi testi:
  - `Nutrition/DiaryView.swift:284` "… cibi importati da Yazio senza grammi"
  - `Nutrition/DiaryView.swift:306` "… Yazio non passa i grammi a Salute: …"
  - `Nutrition/DiaryView.swift:311` "Importa i miei cibi da Yazio"
  - `Nutrition/ExternalFoods.swift:167` "… la porzione che registravi in Yazio (la trovi aprendo il cibo in Yazio) …"
  - `Nutrition/ExternalFoods.swift:170` "Nessun cibo importato. Usa \"Importa i miei cibi da Yazio\" …"
  - `Nutrition/ExternalFoods.swift:123, 136, 226` `servingName = "porzione Yazio"`: attenzione, questo
    testo è **salvato in SwiftData** negli alimenti importati. Cambiarlo vale solo per i nuovi; per quelli
    già sul telefono servirebbe aggiornare i dati (regola 5), oppure mostrare il nome tradotto senza
    toccare il valore salvato.
  - `ElevateWidgets/ElevateWidgets.swift:316` descrizione del widget nella galleria: "… anche quelli segnati in Yazio."

## Idee per il futuro (non decise, non implementate)

- **Spostare un cibo di altre app in un altro pasto.** Oggi il pasto dei cibi letti da Salute è dedotto
  dall'orario (`Meal.current`) e non si può cambiare, perché in Salute un'app modifica solo i campioni che ha
  scritto lei. Idea: salvare solo in Elevate l'associazione "cibo esterno → pasto" (chiave: l'`id` di
  `ExternalFood`, cioè fonte + nome + orario) e usarla al posto dell'orario. Da decidere dove salvarla
  (AppSettings o SwiftData: nel secondo caso è un modello nuovo, regola 5) e cosa fare se l'altra app cambia
  nome o orario del cibo (l'associazione non si ritrova più e si torna all'orario).

## Risolti

- **Giorni senza sforzo nel carico cardio.** Deciso il 15/11/2026 (fase 5, variante C2): nel carico cardio
  mancano, invece di valere 0 o quasi, i giorni senza sforzo e quelli con lo sforzo dalle sole calorie
  (nessun battito e nessun allenamento: orologio non indossato). Un giorno con un allenamento senza battito
  conta (sforzo stimato dalla durata). Conseguenza: chi usa solo l'iPhone non ha carico cardio e resta in
  "Calibrazione"; il messaggio adatto va pensato con l'onboarding (fase 6).
- **Google Health acceso: notte con l'Apple Watch al posto del Fitbit.** Deciso il 12/11/2026: il recupero di
  quel giorno resta "parziale" (sonno da Salute, niente VFC). Non si usa la VFC dell'Apple Watch perché è
  SDNN e la storia di Google è RMSSD. Per più notti di fila con il Watch si spegne l'interruttore.
- **Fase 5: VFC diurna dell'Apple Watch con Google Health spento.** Deciso il 12/11/2026: resta com'è. Con
  l'interruttore spento il recupero usa la VFC di Salute (ripiego `hrvMap` compreso), così funziona anche per
  chi dorme con l'Apple Watch; senza VFC è segnato "parziale".
- **Sforzo molto più basso di Bevel (6–10/11/2026: Elevate ricalcolato 0–15%, Bevel 18–68%).** Risolto l'11/11/2026
  con la formula nuova (FC massima al posto della riserva, peso continuo negli allenamenti, minuti attivi nel
  resto della giornata), tarata su 33 giorni: errore medio 6,8 punti con FC massima 194.

- ~~**Dividere il corpo di `WorkoutSessionView`.**~~ `exerciseSection` è ora la sotto-vista
  `WorkoutExerciseSection` (file suo): stesse righe della `List`, fogli ancora nella vista madre (la
  sotto-vista ne imposta i bersagli con binding), azioni sulle serie spostate con lei. Da provare sul telefono.
- ~~**Gli allenamenti non erano coperti dai test di sforzo e stress.**~~ Il protocollo dati usa ora
  `HealthWorkout` al posto di `HKWorkout` (che nei test non si poteva creare): `WorkoutEffectTests` copre la
  stima dello sforzo dalla durata (partite inserite a mano, allenamenti senza battito), l'esclusione degli
  allenamenti dallo stress, `CardioFocus` e il conteggio delle sessioni cardio.
- ~~**B) Ripiego silenzioso su "Corpo intero".**~~ Un muscolo salvato che non si riconosce ora si vede:
  `Exercise.hasUnknownMuscle` (calcolata, schema invariato) e "Muscolo non riconosciuto" in arancione
  nell'elenco e nella scheda dell'esercizio; il valore salvato non si tocca. Per il catalogo delle
  macchine un test blocca le chiavi sbagliate (`UnknownMuscleTests/machineCatalogUsesOnlyKnownKeys`).
- ~~**A) Esercizi "Corpo intero" nella libreria.**~~ Kettlebell swing, thruster, girata al petto, farmer walk,
  muscle-up e la macchina Jammer hanno ora un muscolo principale; il mountain climber non ha più "Corpo
  intero" tra i secondari. Resta "Corpo intero" solo per i burpees. Regola: con principale "Corpo intero"
  i secondari contano 1 invece di 0,5 (vale anche per gli esercizi creati dagli utenti).
- ~~**I giorni prima del primo dato contavano come zero nel carico di allenamento.**~~ Le medie acuta e
  cronica includevano come carico 0 i giorni prima del primo allenamento o del primo sforzo: per un utente
  nuovo lo stato risultava "eccessivo" per settimane. Ora quei giorni mancano da `daily` e la calibrazione
  richiede almeno 28 giorni di dati nella finestra di 42.
- ~~**`TrainingLoad.state(at:)` usava la calibrazione di oggi per ogni giorno.**~~ `isCalibrating` guardava il
  carico cronico di `now`: un giorno passato con carico cronico tra 0 e 1 riceveva uno stato vero (anche
  "Allenamento eccessivo"). Ora c'è `isCalibrating(at:)` con il carico cronico della data. Le sessioni
  (`sessions42`/`sessions28`) restano contate solo per oggi: servirebbero le date delle sessioni.

- ~~**`ScoreEngine.weighted` può superare 100 di un'inezia.**~~ Con tutti i fattori a 100 (es. sonno di 10 h)
  la media pesata dava `100.00000000000001` per l'arrotondamento dei `Double` nella somma e nella divisione.
  Trovato da `SleepTests/scoreIsInRange`. Risolto con `clamp` sul risultato di `weighted`; il test ora
  controlla il range esatto 0…100.
