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
- **A) Esercizi "Corpo intero" nella libreria.** `Muscle.fullBody` non appartiene a nessun `BodyPart`, quindi
  nel recupero muscolare e in `sets`/`volume` un esercizio con principale "Corpo intero" conta solo i
  secondari a 0,5; come secondario "Corpo intero" è ignorato. Riguarda 6 esercizi della libreria
  (kettlebell swing, thruster, girata al petto, farmer walk, burpees, muscle-up) e il mountain climber
  (secondario). Il carico muscolare complessivo invece li conta. Da fare: muscolo principale e secondari
  realistici per ciascuno, `.fullBody` solo dove ha senso; poi una regola per gli esercizi "Corpo intero"
  creati dagli utenti. Fotografato da `FitnessPureTests` (vedi "comportamento attuale, vedi TODO").
- **B) Ripiego silenzioso su "Corpo intero".** `Exercise.muscle` (`muscleRaw` non riconosciuto) e il muscolo
  delle macchine (`MachineCatalog`, `muscleKey` non riconosciuto) diventano `.fullBody` senza avviso: per A
  quelle serie spariscono dal recupero muscolare. Da fare: renderlo visibile senza perdere dati salvati.
  Caso simile: se l'esercizio di una sessione non è più nella libreria (es. personalizzato ed eliminato),
  `LoggedExercise` ha solo la chiave e le sue serie non contano più nel recupero né in `sets`/`volume`
  (fotografato da `MuscleRecoveryTests/unknownExerciseCountsNothing`).
- **Fase 5: giorni senza sforzo dopo il primo dato nel carico cardio.** Un giorno senza punteggio di sforzo
  (es. Watch dimenticato) vale carico 0 nelle medie acuta e cronica. Per lo stesso principio dei giorni prima
  del primo dato dovrebbe essere mancante, ma va deciso insieme agli altri dati mancanti (fase 5).

## Risolti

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
