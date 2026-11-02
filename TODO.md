# TODO

Comportamenti strani o limiti trovati mentre si faceva altro. Si decide insieme cosa fare.

## Aperti

- **`ScoreEngine.weighted` può superare 100 di un'inezia.** Con tutti i fattori a 100 (es. sonno di 10 h)
  la media pesata dà `100.00000000000001` per l'arrotondamento dei `Double` nella somma e nella divisione.
  `percent` arrotonda e mostra 100%, ma `.value` esce dal range 0–100.
  Trovato da `SleepTests/scoreIsInRange`, che per ora usa una tolleranza di 1e-9.
