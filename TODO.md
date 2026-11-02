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
- **`TrainingLoad.state(at:)` usa la calibrazione di oggi per ogni giorno.** `isCalibrating` guarda il carico
  cronico di `now`, non della data chiesta: in `distribution` tutti i 30 giorni sono "Calibrazione" se lo è
  oggi, e un giorno passato con carico cronico tra 0 e 1 riceve uno stato vero (anche "Allenamento
  eccessivo") se oggi la calibrazione è finita. Fotografato da `TrainingLoadTests` (isCalibrating).
  Da correggere dopo i test, in un commit di comportamento.

## Risolti

- ~~**`ScoreEngine.weighted` può superare 100 di un'inezia.**~~ Con tutti i fattori a 100 (es. sonno di 10 h)
  la media pesata dava `100.00000000000001` per l'arrotondamento dei `Double` nella somma e nella divisione.
  Trovato da `SleepTests/scoreIsInRange`. Risolto con `clamp` sul risultato di `weighted`; il test ora
  controlla il range esatto 0…100.
