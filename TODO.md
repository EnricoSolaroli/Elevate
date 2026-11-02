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

## Risolti

- ~~**`ScoreEngine.weighted` può superare 100 di un'inezia.**~~ Con tutti i fattori a 100 (es. sonno di 10 h)
  la media pesata dava `100.00000000000001` per l'arrotondamento dei `Double` nella somma e nella divisione.
  Trovato da `SleepTests/scoreIsInRange`. Risolto con `clamp` sul risultato di `weighted`; il test ora
  controlla il range esatto 0…100.
