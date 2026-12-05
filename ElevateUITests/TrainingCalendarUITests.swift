import XCTest

/// Panoramica: la striscia della settimana apre il calendario degli allenamenti, e un giorno mostra cosa hai fatto.
/// L'app parte con `-uiTesting`: database in memoria e Salute finta, mai i dati veri.
final class TrainingCalendarUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
        app.launchArguments = ["-uiTesting"]
        // come in StationFlowUITests: chiudere e riaprire evita il primo avvio senza argomenti
        app.launch()
        app.terminate()
        app.launch()
    }

    func testWeekStripOpensTheCalendar() {
        let tab = app.tabBars.buttons["Allenamento"]
        XCTAssertTrue(tab.waitForExistence(timeout: 30), "la barra delle schede non è comparsa")
        tab.tap()
        app.segmentedControls.buttons["Panoramica"].tap()

        let strip = app.buttons["Settimana di allenamenti: apri il calendario"]
        XCTAssertTrue(strip.waitForExistence(timeout: 15), "manca la striscia della settimana")
        strip.tap()
        XCTAssertTrue(app.navigationBars["Calendario allenamenti"].waitForExistence(timeout: 5), "il calendario non si è aperto")

        // mese precedente e ritorno (lo storico dei punteggi in -uiTesting non usa la Salute finta: vedi TODO,
        // quindi qui non si controlla il numero di allenamenti)
        app.buttons["Mese precedente"].tap()
        let summary = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'con allenamenti'")).firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 5), "manca il riepilogo del mese")

        // il 15 del mese precedente: una riga con un'attività o il riposo
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH '15 '")).firstMatch.tap()
        let detail = app.staticTexts.matching(NSPredicate(format: "label CONTAINS '15'")).firstMatch
        XCTAssertTrue(detail.waitForExistence(timeout: 5), "manca il dettaglio del giorno scelto")
    }
}
