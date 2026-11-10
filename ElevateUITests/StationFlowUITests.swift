import XCTest

/// Flusso della postazione nella sessione: crearne una nuova da un esercizio, assegnarla e vederla nella pillola.
/// L'app parte con `-uiTesting`: database in memoria e Salute finta, mai i dati veri.
final class StationFlowUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
        app.launchArguments = ["-uiTesting"]
        // a volte, dopo la reinstallazione, il primo avvio arriva senza argomenti (app normale, dati veri
        // del simulatore): chiudere e riaprire lo evita, e il controllo sotto ferma il test se capita lo stesso
        app.launch()
        app.terminate()
        app.launch()
    }

    func testCreateAndAssignStation() {
        // al primo avvio la Salute finta e il catalogo degli esercizi richiedono qualche secondo
        let tab = app.tabBars.buttons["Allenamento"]
        XCTAssertTrue(tab.waitForExistence(timeout: 30), "la barra delle schede non è comparsa")
        tab.tap()
        // database in memoria appena creato: nessun allenamento in corso. Se ce n'è uno, l'app non è in -uiTesting
        let resume = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Allenamento in corso'")).firstMatch
        XCTAssertFalse(resume.waitForExistence(timeout: 2), "l'app non è partita con -uiTesting: test fermato per non toccare i dati")
        app.buttons["Inizia un allenamento vuoto"].tap()
        dismissSystemAlertIfPresent()

        tapButton(containing: "Aggiungi esercizio")
        let search = app.textFields["Cerca esercizi"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("Ab wheel")
        tapWhenHittable(app.staticTexts.matching(identifier: "Ab wheel"))

        // un solo esercizio nella sessione (durante l'animazione dell'elenco la sua riga può comparire due volte)
        let pills = app.buttons.matching(identifier: "Postazione: nessuna")
        XCTAssertTrue(pills.firstMatch.waitForExistence(timeout: 5))
        let single = expectation(for: NSPredicate(format: "count == 1"), evaluatedWith: pills)
        XCTAssertEqual(XCTWaiter.wait(for: [single], timeout: 5), .completed, "l'esercizio compare \(pills.count) volte")
        pills.firstMatch.tap()
        app.buttons["Nuova postazione…"].tap()

        // il foglio deve essere davvero visibile: con un'altezza nulla il campo esiste ma non si può toccare
        let name = app.textFields["Nome (es. Cavo 2)"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertTrue(name.isHittable, "il foglio della nuova postazione non è visibile")
        name.tap()
        name.typeText("Cavo UI")
        app.buttons["Salva"].tap()

        XCTAssertTrue(app.buttons["Postazione: Cavo UI"].waitForExistence(timeout: 5),
                      "la pillola non mostra la postazione appena creata")
    }

    private func tapButton(containing text: String) {
        let button = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5), "manca il pulsante \(text)")
        button.tap()
    }

    /// L'elenco filtrato si anima e può avere più testi con lo stesso nome: si tocca il primo davvero toccabile.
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

    /// La prima sessione chiede il permesso per le notifiche (avviso di sistema, fuori dall'app).
    private func dismissSystemAlertIfPresent() {
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if alert.waitForExistence(timeout: 3) {
            alert.buttons.element(boundBy: 0).tap()
        }
    }
}
