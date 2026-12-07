import XCTest

/// Peso con la virgola scritto di seguito in una serie: "22,5" deve restare "22,5".
/// Sul telefono la virgola spariva; in simulatore il bug non si riproduce, quindi questo test
/// controlla solo che DecimalField non lo reintroduca (passa anche con il vecchio TextField).
/// L'app parte con `-uiTesting`: database in memoria e Salute finta, mai i dati veri.
final class DecimalWeightUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
        // italiano come sul telefono: la virgola è il separatore decimale
        app.launchArguments = ["-uiTesting", "-AppleLanguages", "(it)", "-AppleLocale", "it_IT"]
        // come in StationFlowUITests: chiudere e riaprire evita il primo avvio senza argomenti
        app.launch()
        app.terminate()
        app.launch()
    }

    func testTypeWeightWithComma() {
        let tab = app.tabBars.buttons["Allenamento"]
        XCTAssertTrue(tab.waitForExistence(timeout: 30), "la barra delle schede non è comparsa")
        tab.tap()
        let resume = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Allenamento in corso'")).firstMatch
        XCTAssertFalse(resume.waitForExistence(timeout: 2), "l'app non è partita con -uiTesting: test fermato per non toccare i dati")
        app.buttons["Inizia un allenamento vuoto"].tap()
        dismissSystemAlertIfPresent()

        app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Aggiungi esercizio'")).firstMatch.tap()
        let search = app.textFields["Cerca esercizi"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("Ab wheel")
        tapWhenHittable(app.staticTexts.matching(identifier: "Ab wheel"))
        XCTAssertTrue(app.buttons["Opzioni Ab wheel"].waitForExistence(timeout: 5))

        // peso della prima serie, scritto di seguito come sul telefono
        let weight = app.textFields.element(boundBy: 0)
        XCTAssertTrue(weight.waitForExistence(timeout: 5))
        weight.tap()
        // un tasto alla volta, come sul telefono
        for key in ["2", "2", ","] { weight.typeText(key) }
        // pausa dopo la virgola: la schermata si ridisegna (cronometro) prima del 5
        RunLoop.current.run(until: Date().addingTimeInterval(2))
        weight.typeText("5")
        XCTAssertEqual(weight.value as? String, "22,5", "la virgola è sparita mentre scrivevo")

        app.toolbars.buttons["Fine"].firstMatch.tap()
        XCTAssertEqual(weight.value as? String, "22,5", "il peso è cambiato chiudendo la tastiera")
    }

    /// La prima sessione chiede il permesso per le notifiche (avviso di sistema, fuori dall'app).
    private func dismissSystemAlertIfPresent() {
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if alert.waitForExistence(timeout: 3) {
            alert.buttons.element(boundBy: 0).tap()
        }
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
