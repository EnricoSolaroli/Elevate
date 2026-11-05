# Elevate — nuovo design ("Strumento blu")

Scelto il 5 novembre 2026. I mockup in questa cartella sono la fonte di verità visiva:
- `B4-Home.html` — Home
- `B1-Nutrizione.html` — Nutrizione
- `B1-Allenamento.html` — Allenamento in corso
- `B1-Progressi.html` — Progressi di un esercizio

Sono HTML statici fatti per guardarli e per leggerne colori, misure e struttura. I dati dentro sono di esempio.

## Regola principale
Cambia **solo l'aspetto**. Ogni funzione, sezione, navigazione e dato che c'è oggi resta.
Se un mockup non mostra qualcosa che l'app ha, quella cosa resta e prende lo stile dei componenti qui sotto.

## Colori (dal logo: blu #2B59FF con la E bianca)
| Ruolo | Hex | Uso |
|---|---|---|
| Sfondo | #0A0C10 | fondo di tutte le schermate |
| Pannello | #12151B | schede, righe |
| Bordo/traccia | #232833 | bordi da 1 pt, tracce di anelli e barre |
| Tacche | #3A4150 | tacche degli anelli, fascia "normale" |
| Testo | #EEF1F6 | testo principale |
| Testo secondario | #8D95A3 | etichette, unità, dati di contorno |
| Brand | #2B59FF | azioni: pulsanti, scheda attiva, serie fatte, postazione, intervallo ottimale |
| Blu chiaro | #6E8FFF | recupero, valori "meglio del solito", accenti di testo |
| Azzurro | #A9BCFF | sonno |
| Bianco | #FFFFFF | sforzo |
| Corallo | #FF7A59 | SOLO avvisi (oltre l'obiettivo, regressioni) |

I punteggi si distinguono per luminosità dentro la famiglia del blu (accessibile anche a chi non distingue i colori). Nessun giallo, arancione o verde.

## Tipografia
- Testo: font di sistema (SF Pro).
- **Numeri, etichette in maiuscolo, valori tecnici: monospaziato di sistema** (`.fontDesign(.monospaced)`, cioè SF Mono). Nei mockup è JetBrains Mono solo perché il browser non ha SF Mono.
- Etichette di sezione: maiuscolo, monospaziato, 11–12 pt, spaziatura lettere ampia, colore secondario.

## Componenti
- **Pannello**: fondo #12151B, bordo 1 pt #232833, angoli 16 (12 per le tessere piccole).
- **Anello punteggio**: traccia #232833, arco nel colore del punteggio, numero monospaziato al centro. Lo sforzo ha una corona esterna sottile #2B59FF che segna l'intervallo ottimale.
- **Anello "strumento"** (versione grande, es. timer di recupero): come sopra, con tacche ogni 10% su un cerchio esterno #3A4150.
- **Barra lineare**: traccia #232833, riempimento bianco o brand, angoli quasi squadrati.
- **Tessera valore**: etichetta maiuscola piccola, valore monospaziato grande, giudizio sotto ("● norma", "▲ più alta" in #6E8FFF).
- **Pillola/chip**: angoli 8, attiva = fondo brand + testo bianco, inattiva = bordo #232833 + testo secondario.
- **Barra in basso**: la TabView di sistema con 4 schede **Home · Nutrizione · Allenamento · Biologia**, icone attuali con le etichette, scheda attiva nel colore brand (tint). Non una barra personalizzata: tastiera, fogli e schermate spinte restano gestiti dal sistema. Nei mockup c'è solo testo.

## Home (B4)
Ordine e contenuto di oggi, in forma compatta:
1. Intestazione: "Oggi" + data (apre il calendario), ingranaggio delle impostazioni, "Oggi" per tornare se si guarda un altro giorno.
2. Griglia 2×2 di anelli: recupero (con VFC e FC), sonno (durata/fabbisogno, debito), sforzo (intervallo ottimale), passi (con obiettivo). Toccare apre i dettagli come oggi.
3. Coaching: pannello con bordo sinistro brand da 3 pt.
4. Stress (grafico della giornata, media/max/min) ed energia, affiancati.
5. Monitor della salute: 6 tessere su 3 colonne.
6. Settimana e Nutrizione affiancate (aprono Diario settimanale e scheda Nutrizione).
7. Sequenza temporale: barra delle 24 ore con gli eventi + elenco.
8. Biomarcatori: 6 tessere su 3 colonne con mini-grafico (90 giorni), toccabili come oggi.

## Schermate non disegnate
Biologia, dettaglio dei punteggi, scelta del periodo, liste e fogli: applicare gli stessi colori e componenti. La scelta del periodo segue la issue #2 (selettore 7G/30G/90G/1A/Tutto come in `B1-Progressi.html`).

## Nutrizione: schermate secondarie (scelte il 5 novembre 2026)
La schermata principale della Nutrizione resta com'è (B1, con il + accanto a ogni pasto). Cambiano solo queste:
- `N-Pasto.html` — **Dettaglio del pasto**: nessun pulsante in basso. Il + sta in alto a destra nella barra (brand) e porta ad "Aggiungi alimento" per quel pasto. Sintesi: kcal sulla quota del pasto e C/P/G sulla quota con barre. Elenco alimenti (quantità e macro sotto il nome, kcal a destra; tocca per cambiare quantità, scorri per togliere). "Tutti i nutrienti del pasto" è l'ultima riga dell'elenco.
- `N-Aggiungi.html` — **Aggiungi alimento**: titolo con il pasto (cambiabile) e il riepilogo di cosa è stato aggiunto. Campo di ricerca con il **codice a barre come icona dentro il campo**. Filtri in una riga: Recenti, Preferiti, Frequenti, Alimenti base, + Crea. Ogni risultato ha il suo + a destra: aggiunge subito l'alimento con l'ultima quantità usata (o la porzione, o 100 g) e diventa ✓; toccare il nome apre la scelta della quantità (grammi o porzioni). Nessun pulsante grande in basso.
  - Comportamento del +: per ora resta quello di oggi (apre la scelta della quantità). L'aggiunta rapida con la porzione dell'ultima volta è un'idea non ancora decisa.
- `N-Distribuzione.html` — **Quote dei pasti** (funzione nuova, piano del punto 8): per tipo di giornata, quota di ogni pasto in percentuale o grammi, kcal e C/P/G calcolati per pasto, totale con controllo 100% (Salva disattivato se non torna, differenza in corallo), opzione "Macro in proporzione" e "Personalizza i macro per pasto".
