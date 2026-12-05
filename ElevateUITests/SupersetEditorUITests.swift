import XCTest

/// Superset nell'editor della routine: due esercizi, pressione lunga, "Superset con il successivo", poi "Togli".
/// L'app parte con `-uiTesting`: database in memoria e Salute finta, mai i dati veri.
final class SupersetEditorUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
        app.launchArguments = ["-uiTesting"]
        // come in StationFlowUITests: chiudere e riaprire evita il primo avvio senza argomenti
        app.launch()
        app.terminate()
        app.launch()
    }

    func testLinkAndUnlinkSuperset() {
        let tab = app.tabBars.buttons["Allenamento"]
        XCTAssertTrue(tab.waitForExistence(timeout: 30), "la barra delle schede non è comparsa")
        tab.tap()
        let resume = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Allenamento in corso'")).firstMatch
        XCTAssertFalse(resume.waitForExistence(timeout: 2), "l'app non è partita con -uiTesting: test fermato per non toccare i dati")

        tapButton(containing: "Nuovo programma")
        tapButton(containing: "Nuovo allenamento")
        let name = app.textFields["Nome (es. Push, Gambe, Full body A)"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Core UI")
        app.buttons["Fatto"].firstMatch.tap()

        addExercise("Ab wheel")
        addExercise("Dead bug")

        let label = app.staticTexts["SUPERSET"]
        XCTAssertFalse(label.exists, "superset presente prima di unire gli esercizi")

        longPress(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Ab wheel'")).firstMatch)
        tapWhenHittable(app.buttons.matching(identifier: "Superset con il successivo"))
        XCTAssertTrue(label.waitForExistence(timeout: 5), "dopo l'unione manca l'etichetta SUPERSET")

        longPress(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Dead bug'")).firstMatch)
        tapWhenHittable(app.buttons.matching(identifier: "Togli dal superset"))
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: label)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 5), .completed, "l'etichetta SUPERSET è rimasta")
    }

    /// Superset nella sessione dal vivo: menu dell'esercizio → "Superset con il successivo" → etichetta 1/2 e 2/2.
    func testLinkSupersetInSession() {
        let tab = app.tabBars.buttons["Allenamento"]
        XCTAssertTrue(tab.waitForExistence(timeout: 30), "la barra delle schede non è comparsa")
        tab.tap()
        let resume = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Allenamento in corso'")).firstMatch
        XCTAssertFalse(resume.waitForExistence(timeout: 2), "l'app non è partita con -uiTesting: test fermato per non toccare i dati")
        app.buttons["Inizia un allenamento vuoto"].tap()
        dismissSystemAlertIfPresent()

        for name in ["Ab wheel", "Dead bug"] {
            tapButton(containing: "Aggiungi esercizio")
            let search = app.textFields["Cerca esercizi"]
            XCTAssertTrue(search.waitForExistence(timeout: 5))
            search.tap()
            search.typeText(name)
            tapWhenHittable(app.staticTexts.matching(identifier: name))
            XCTAssertTrue(app.buttons["Opzioni \(name)"].waitForExistence(timeout: 5), "\(name) non è nella sessione")
        }

        tapWhenHittable(app.buttons.matching(identifier: "Opzioni Ab wheel"))
        tapWhenHittable(app.buttons.matching(identifier: "Superset con il successivo"))
        XCTAssertTrue(app.staticTexts["SUPERSET 1/2"].waitForExistence(timeout: 5), "manca SUPERSET 1/2")
        XCTAssertTrue(app.staticTexts["SUPERSET 2/2"].exists, "manca SUPERSET 2/2")
    }

    /// La prima sessione chiede il permesso per le notifiche (avviso di sistema, fuori dall'app).
    private func dismissSystemAlertIfPresent() {
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if alert.waitForExistence(timeout: 3) {
            alert.buttons.element(boundBy: 0).tap()
        }
    }

    /// Aggiunge un esercizio all'allenamento e chiude l'editor dell'esercizio che si apre subito dopo.
    private func addExercise(_ exercise: String) {
        tapButton(containing: "Aggiungi esercizio a Core UI")
        let search = app.textFields["Cerca esercizi"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText(exercise)
        tapWhenHittable(app.staticTexts.matching(identifier: exercise))
        // l'editor dell'esercizio si apre da solo dopo ~0,6 s
        let done = app.navigationBars.buttons["Fatto"]
        XCTAssertTrue(done.waitForExistence(timeout: 5), "l'editor dell'esercizio non si è aperto")
        done.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", exercise)).firstMatch
                        .waitForExistence(timeout: 5), "\(exercise) non compare nella routine")
    }

    private func longPress(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), "manca \(element)")
        element.press(forDuration: 1.0)
    }

    private func tapButton(containing text: String) {
        let button = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5), "manca il pulsante \(text)")
        button.tap()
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
