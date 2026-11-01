# Elevate – note di design dai video di riferimento (22 ott 2026)

## Stile generale (comune alle tre app)
- Tema scuro, card grigio antracite arrotondate, titoli in grassetto, testo secondario grigio.
- Un solo colore d'accento forte per le azioni principali (FORM4: lime; Yazio: verde acqua).
- Tab bar flottante a pillola in basso; pulsante "+" separato (Bevel) per aggiungere al volo.
- Bottone principale grande, largo tutto lo schermo, in fondo alla schermata ("Fatto", "Fine", "Attiva programma").

## Home salute (da Bevel)
- In alto: data + chip contesto (attività, meteo).
- Tre anelli grandi affiancati: **Sforzo · Recupero · Sonno** in percentuale, ognuno col suo colore (giallo/arancio, verde, viola-blu).
- Sotto gli anelli un riquadro "Coaching" con una frase che spiega la giornata.
- "Stress ed energia": stress di oggi (più elevato / minimo / media) + barra energia in %.
- "Monitor della salute": griglia 2 colonne di tessere FR, FCR, VFC, SpO2, Temp, Sonno con valore grande, giudizio colorato ("Normale", "Più ridotta", "Più elevato") e mini barra verticale del range.
- "Sequenza temporale" degli eventi della giornata (sonno principale ecc.).
- "Biomarcatori": righe con valore, tendenza ("In aumento", "Stabile", "Eccellente") e sparkline a destra.

## Alimentazione (da Yazio) – solo inserimento alimenti
- Riepilogo: anello centrale "Rimanenti" kcal, ai lati Mangiate / Bruciate; sotto 3 barre macro (Carboidrati, Proteine, Grassi) con g consumati / obiettivo.
- Sezione pasti: Colazione, Pranzo, Cena, Spuntini. Ogni riga ha anello di avanzamento, kcal / obiettivo del pasto, anteprima alimenti, bottone "+".
- Schermata aggiunta per pasto: icone in alto (Ricerca, Codice a barre), campo "Cosa hai mangiato a colazione?", filtri a tendina (Cibi/Pasti · Frequenti/Recenti/Preferiti), lista righe "nome · marca, porzione — kcal ⊕".
- Scanner codice a barre a schermo intero con riquadro.
- Dettaglio giornata: barre calorie/macro + per pasto, poi tabella nutrienti completa (fibre, zuccheri, grassi saturi, sale, ecc.).
- NON servono: ricette, foto AI, voce, acqua, digiuno, gemme/streak.

## Palestra (da FORM4)
- Tab: Diario · Logbook · Home · Progressi · Profilo.
- Home: "Inizia ad allenarti" → "La creo io" (programma) / allenamento libero senza programma; spiegazione in 3 passi (programma → segni le serie con la volta scorsa accanto → vedi se migliori).
- Programma: nome, durata (settimane con slider, inizio, settimane di scarico), due modalità di ripetizione: **ogni settimana** (LUN–DOM, giorni di riposo) o **ciclo di giorni**. Tab Esercizi / Calendario. Riepilogo allenamenti/esercizi/serie a settimana + serie per muscolo.
- Allenamento (giorno) = nome, focus, nota; elenco esercizi con "3 × 8–12 · 90''".
- Libreria esercizi: ricerca, "+ Crea", filtri per Tutti/Preferiti/Recenti/gruppo muscolare e per attrezzatura (elastici, bilanciere, manubri, macchina, cavo, corpo libero…), stella preferito. Riga: "Nome · variante" / "Muscolo · attrezzo".
- Configurazione esercizio: serie (±), ripetizioni target min–max, "diverse per ogni serie", unilaterale, recupero (60'' 90'' 2' 3' 4' 5' Altro), note, RIR opzionale.
- Esercizio personalizzato: nome, variante, muscolo principale, secondari, bilaterale/unilaterale.
- Durante l'allenamento: carico e ripetizioni con il valore della volta scorsa accanto; poi confronto con la sessione precedente.
