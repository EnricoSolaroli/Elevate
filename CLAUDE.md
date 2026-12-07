# Elevate — istruzioni per Claude

App iOS personale (SwiftUI, HealthKit, SwiftData) che sto rendendo adatta a un pubblico generale.
Sono uno studente di ingegneria informatica: oltre al codice voglio capire cosa fai e perché.
Leggi anche docs/FEATURES.md (funzioni e algoritmi, in inglese; README.md è la presentazione breve per chi valuta il progetto) e design/DESIGN.md (stile "Strumento blu", con i mockup in design/).

## Struttura
- Target: **Elevate** (app iPhone), **ElevateWidgetsExtension** (widget + Live Activity), **ElevateWatch Watch App**, **ElevateTests** (Swift Testing), **ElevateUITests** (XCUITest).
- `Shared/` è compilata sia nell'app sia nei widget. Contiene `AppSettings.swift`, l'unico punto in cui sono definite chiavi, default e archivio delle impostazioni.
- `Elevate/Data/`: `HealthDataSource` (protocolli del livello dati), iniettato con `@Environment(\.health)` nelle viste e con parametri o init con default altrove. `MockHealth` (solo DEBUG) serve per le Preview. `HealthService.shared` compare solo nella composition root (`ElevateApp`) e nei default: non aggiungerne altri usi.
- Logica pura e testabile: `Scores.swift`, `ScoreHistory.swift`, `Fitness/TrainingLoad.swift`, `Fitness/Progression.swift` (serie confrontabili, regressione), `Fitness/Stations.swift`.
- Aspetto: palette in `Theme.swift`, componenti in `DesignSystem.swift` (ognuno con Preview su MockHealth). Le schermate usano quelli, non colori scritti a mano; widget e Watch hanno una copia della palette.
- `_old/`, `_pending/`, `_frames/` sono archivi esclusi da git: non toccarli.
- Il database SwiftData sta nel **contenitore App Group** (`Shared/AppGroup/<id>/Library/Application Support/default.store`), non in quello dell'app: sopravvive alla reinstallazione e per ispezionarlo sul simulatore si trova con `find` dentro la cartella del dispositivo.

## Compilare e testare
- Simulatori disponibili: `xcrun simctl list devices available` (scegli un iPhone recente e usa lo stesso per tutta la sessione).
- Build: `xcodebuild -project Elevate.xcodeproj -scheme Elevate -destination 'platform=iOS Simulator,name=<iPhone>' build`
- Test: stesso comando con `-collect-test-diagnostics never test` al posto di `build` (senza il flag, se un test fallisce xcodebuild resta fermo fino a 10 minuti a raccogliere la diagnostica del simulatore). Per un solo test: `-only-testing:ElevateTests/<Suite>/<test>`. Solo i test unitari (veloci): `-only-testing:ElevateTests`; solo quelli di interfaccia: `-only-testing:ElevateUITests`.
- Test di interfaccia: l'app parte con `-uiTesting` (solo DEBUG, `Elevate/Data/UITesting.swift`): database in memoria (un controllo ferma l'app se finisse nell'App Group), MockHealth, niente Watch. Ci sono due iPhone 17 (iOS 26.5 e 27): usa `-destination 'id=<UDID>'` per non cambiare simulatore.
- Widget: `-scheme ElevateWidgetsExtension`. Release: aggiungi `-configuration Release`.
- Per non intasare il contesto, filtra l'output (es. `2>&1 | grep -E "error:|warning:|Test.*(passed|failed)|\*\* (BUILD|TEST)" | head -80`).
- I test unitari girano su **cloni del simulatore** (test in parallelo) e reinstallano l'app: i dati creati da un test non arrivano mai nel simulatore vero. I test di interfaccia invece girano sul simulatore scelto (non in parallelo), con il database in memoria. Per provare una migrazione si installa la build vecchia, si creano i dati, si installa sopra quella nuova e si controlla il database.
- La build deve restare senza avvisi: un avviso nuovo si corregge o si annota in TODO.md con il motivo.
- Dopo ogni modifica compila da solo e correggi gli errori di compilazione senza chiedermelo. Quando dici "compila" o "i test passano", deve essere perché li hai eseguiti, non perché lo supponi.

## Regole di lavoro
1. Una fase alla volta. Prima del codice dammi il piano: file toccati, cosa cambia, alternative scartate e perché. Aspetta il mio OK.
2. Refactoring e comportamento nuovo vanno in commit separati. In un refactoring l'app deve fare esattamente le stesse cose.
3. Passi piccoli, un commit per passo, con messaggio in italiano. Prima di ogni commit mostrami un riassunto del diff. Il push lo faccio io, salvo che te lo chieda.
4. Per ogni passo spiegami in 3–4 righe il concetto di ingegneria del software che c'è dietro e cosa guardare nel diff.
5. NON cambiare mai le stringhe delle chiavi di UserDefaults né i modelli SwiftData in modo incompatibile: sul mio iPhone ci sono dati veri. Se serve una migrazione, fermati e spiegami.
6. Dimmi quali ipotesi fai sui dati (cosa succede se un valore manca).
7. Se trovi un bug o un comportamento strano mentre fai altro, non correggerlo di nascosto: annotalo in `TODO.md` e dimmelo.
8. Preferisci la soluzione semplice: niente astrazioni o codice "per il futuro" se oggi non servono (YAGNI), a meno che costino quasi zero.
9. Le cose che vanno provate a mano sul telefono (permessi di Salute, Watch, widget, dati reali) dimmele in un elenco alla fine del passo.
10. Alla fine di una fase spunta la sua casella in CLAUDE.md e aggiorna docs/FEATURES.md (e il README solo se cambia qualcosa di importante) se descrivono cose cambiate, senza chiedere.

## Test (fase 3 e successive)
- Swift Testing (`import Testing`, `@testable import Elevate`), istante fisso e calendario gregoriano con fuso Europe/Rome.
- Test di proprietà dove possibile (range, monotonia, casi limite). Per i valori esatti (caratterizzazione) il valore atteso si ricava ESEGUENDO il codice attuale, mai calcolandolo a mano.
- Un test che fallisce in modo inatteso non autorizza a cambiare il codice di produzione: si annota in TODO.md e si decide con me.

## Fasi
- [x] 0 Git e GitHub
- [x] 1 Impostazioni centralizzate (`AppSettings`)
- [x] 2 Livello dati (`HealthDataSource`, Environment, MockHealth)
- [x] 3 Test: target ElevateTests, tempo iniettato in Scores.swift, test di Scores.swift, poi TrainingLoad.swift
- [x] 4 Dividere i file troppo grandi (WorkoutSessionView ~1.700 righe, ScoreViews ~1.000), comportamento invariato
- [x] Postazioni (cavi e macchine non confrontabili): modello, confronti per postazione, regressione ripetuta, grafico per postazione, "non confrontare"
- [x] Design "Strumento blu" in tutte le schermate, widget e Watch; issue #1 (grafici) e #2 (selettore del periodo)
- [x] 5 Dati mancanti: cosa succede a ogni punteggio senza wearable, senza Watch di notte, senza VFC o data di nascita; messaggi non legati a Fitbit/Google Health; valori iniziali scritti a mano (es. "Nuovo tipo" in DayTypesView: 2200 kcal / 150 g / 70 g); il recupero si calcola anche con una sola tra VFC e FC a riposo: decidere se mostrarlo, segnalarlo come parziale o nasconderlo
- [ ] 6 Onboarding per utenti nuovi (saltabile per me); idea: importare lo storico degli allenamenti da Hevy/Strong (CSV), così il carico muscolare di un utente nuovo parte già calibrato
- [ ] 7 Localizzazione: testi separati dalla logica, String Catalog, inglese
- [x] (opzionale, dopo la 3) Tipi nostri al posto di HKWorkout/HKSource nel protocollo dati
