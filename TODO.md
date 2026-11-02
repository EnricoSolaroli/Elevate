# TODO

Comportamenti strani o limiti trovati mentre si faceva altro. Si decide insieme cosa fare.

## Aperti

## Risolti

- ~~**`ScoreEngine.weighted` può superare 100 di un'inezia.**~~ Con tutti i fattori a 100 (es. sonno di 10 h)
  la media pesata dava `100.00000000000001` per l'arrotondamento dei `Double` nella somma e nella divisione.
  Trovato da `SleepTests/scoreIsInRange`. Risolto con `clamp` sul risultato di `weighted`; il test ora
  controlla il range esatto 0…100.
