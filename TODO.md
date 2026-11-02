# TODO

Comportamenti strani o limiti trovati mentre si faceva altro. Si decide insieme cosa fare.

## Aperti

- **Gli allenamenti non sono coperti dai test di sforzo e stress.** `ScoreEngine.strain` e `ScoreEngine.stress`
  ricevono `[HKWorkout]`, che nei test non si può creare senza un inizializzatore deprecato: nei test
  gli allenamenti sono sempre `[]`. Restano scoperti la stima dei minuti dalla durata (partite inserite a mano,
  allenamenti senza battito) e l'esclusione degli allenamenti dallo stress. Si potrà coprire quando il protocollo
  dati userà tipi nostri al posto di `HKWorkout` (fase opzionale dopo la 3).
- **Etichetta della fascia di stress incoerente.** `StressResult.level` dice "Medio" per 25–50, mentre la
  spiegazione dello stress (`ScoreKind.explanation`) e `stressCoaching` dicono "moderato". Da uniformare,
  probabilmente con la localizzazione (fase 7). Fotografato da `CharacterizationTests/typicalStress`.
- **Serie di esercizi non più in libreria.** Se l'esercizio di una sessione non è più nella libreria (es.
  personalizzato ed eliminato), `LoggedExercise` ha solo la chiave e le sue serie non contano più nel
  recupero né in `sets`/`volume` (fotografato da `MuscleRecoveryTests/unknownExerciseCountsNothing`).
  Soluzione possibile: salvare i muscoli anche in `LoggedExercise`, ma è una modifica dello schema
  SwiftData: da decidere esplicitamente (regola 5).
- **Fase 5: giorni senza sforzo dopo il primo dato nel carico cardio.** Un giorno senza punteggio di sforzo
  (es. Watch dimenticato) vale carico 0 nelle medie acuta e cronica. Per lo stesso principio dei giorni prima
  del primo dato dovrebbe essere mancante, ma va deciso insieme agli altri dati mancanti (fase 5).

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

## Risolti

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
