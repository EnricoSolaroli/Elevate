import XCTest

/// Allenamento registrato solo dal braccialetto (MockHealth: "Fitbit") completato dopo dal Logbook.
/// L'app parte con `-uiTesting`: database in memoria e Salute finta, mai i dati veri.
final class RetroactiveWorkoutUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
        app.launchArguments = ["-uiTesting"]
        // come in StationFlowUITests: chiudere e riaprire evita il primo avvio senza argomenti
        app.launch()
        app.terminate()
        app.launch()
    }

    func testCompleteAWorkoutFromTheLogbook() {
        let tab = app.tabBars.buttons["Allenamento"]
        XCTAssertTrue(tab.waitForExistence(timeout: 30), "la barra delle schede non è comparsa")
        tab.tap()
        let resume = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Allenamento in corso'")).firstMatch
        XCTAssertFalse(resume.waitForExistence(timeout: 2), "l'app non è partita con -uiTesting: test fermato per non toccare i dati")
        app.buttons["Logbook"].tap()

        // allenamenti con i pesi del braccialetto senza sessione
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Fitbit'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 15), "manca la sezione Da completare")
        let first = row.label
        row.tap()

        let fromScratch = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Da zero'")).firstMatch
        XCTAssertTrue(fromScratch.waitForExistence(timeout: 5), "manca il foglio di scelta")
        fromScratch.tap()

        XCTAssertTrue(app.staticTexts["Allenamento passato"].waitForExistence(timeout: 5), "la sessione a posteriori non si è aperta")
        XCTAssertFalse(app.buttons["Timer di riposo"].exists, "il timer di riposo non serve in un allenamento passato")

        app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Aggiungi esercizio'")).firstMatch.tap()
        let search = app.textFields["Cerca esercizi"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("Ab wheel")
        tapWhenHittable(app.staticTexts.matching(identifier: "Ab wheel"))
        XCTAssertTrue(app.buttons["Opzioni Ab wheel"].waitForExistence(timeout: 5))

        // ripetizioni della prima serie, senza spuntare ✓
        let reps = app.textFields.element(boundBy: 1)
        XCTAssertTrue(reps.waitForExistence(timeout: 5))
        reps.tap()
        reps.typeText("12")
        app.toolbars.buttons["Fine"].firstMatch.tap()
        app.buttons["Salva"].tap()

        let close = app.buttons["Fine"]
        XCTAssertTrue(close.waitForExistence(timeout: 10), "manca il riepilogo dopo il salvataggio")
        close.tap()

        // nel Logbook la sessione è "inserita dopo" e quell'allenamento non è più da completare
        let saved = app.buttons.matching(NSPredicate(format: "label CONTAINS 'inserito dopo'")).firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 10), "la sessione non è nel Logbook")
        XCTAssertFalse(app.buttons[first].exists, "l'allenamento completato è ancora tra quelli da completare")

        // copia della sessione in un programma nuovo
        saved.tap()
        let copy = app.buttons["Copia in un programma"]
        XCTAssertTrue(copy.waitForExistence(timeout: 5), "manca Copia in un programma")
        copy.tap()
        let name = app.textFields["Nome del programma"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Copiato UI")
        app.buttons["Crea e copia"].tap()
        let alert = app.alerts["Copiato nel programma"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5), "manca la conferma della copia")
        alert.buttons["OK"].tap()

        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.segmentedControls.buttons["Allenamento"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Copiato UI'")).firstMatch
                        .waitForExistence(timeout: 5), "il programma copiato non compare tra le routine")
    }

    private func tapWhenHittable(_ query: XCUIElementQuery, timeout: TimeInterval = 5) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if let element = query.allElementsBoundByIndex.first(where: { $0.isHittable }) {
                element.tap()
                return
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        XCTFail("nessun elemento toccabile per \(query)")
    }
}
