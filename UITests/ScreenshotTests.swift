import XCTest

/// Walks the main screens on invented demo data and attaches a screenshot of each.
/// CI exports the attachments so the layout can be reviewed without a device.
final class ScreenshotTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = true
    }

    private static let largeText = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]

    func testLight() {
        walk(prefix: "light", extra: [])
        widgets(prefix: "light", extra: [])
    }

    func testDark() {
        walk(prefix: "dark", extra: ["-demo-dark"])
        widgets(prefix: "dark", extra: ["-demo-dark"])
    }

    func testLargeText() {
        walk(prefix: "xl", extra: Self.largeText)
        widgets(prefix: "xl", extra: Self.largeText)
    }

    /// Medium and large Home Screen widgets, rendered by the debug widget gallery.
    private func widgets(prefix: String, extra: [String]) {
        for (name, flag) in [("13-widgets-aktif", "-demo-widgets"), ("14-widgets-park", "-demo-widgets-idle")] {
            let app = XCUIApplication()
            app.launchArguments = ["-demo", flag] + extra
            app.launch()
            snap("\(prefix)-\(name)")
            app.swipeUp()
            snap("\(prefix)-\(name)-2")
            app.terminate()
        }
    }

    /// The first-run tour, page by page.
    func testTutorial() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-tutorial"]
        app.launch()
        for page in 1...4 {
            snap("light-00-tutorial-\(page)")
            if page < 4 { tap(app.buttons["Devam"].firstMatch) }
        }
    }

    func testSignIn() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo-signed-out"]
        app.launch()
        snap("signin")
    }

    private func walk(prefix: String, extra: [String]) {
        let app = XCUIApplication()
        app.launchArguments = ["-demo"] + extra
        app.launch()

        snap("\(prefix)-01-liste")
        app.swipeUp()
        snap("\(prefix)-02-liste-scrolled")
        app.swipeDown()

        if tap(app.buttons["Ara ver"].firstMatch) {
            snap("\(prefix)-03-park-sheet")
            tap(app.buttons["Vazgeç"].firstMatch)
        }

        // The add field sits at the top of Liste; typing without Return adds nothing.
        let addField = app.textFields["Yeni görev"].firstMatch
        if tap(addField) {
            // The swipe down above can start a pull to refresh that eats the first tap, so
            // wait for the keyboard and tap once more before typing.
            if !app.keyboards.firstMatch.waitForExistence(timeout: 3) { addField.tap() }
            if app.keyboards.firstMatch.waitForExistence(timeout: 3) {
                app.typeText("Faturayı öde")
            }
            snap("\(prefix)-04-capture")
            app.swipeDown()
        }

        if tap(app.buttons["Sesli not"].firstMatch) {
            snap("\(prefix)-04b-voice")
            if tap(app.buttons["voice-done"].firstMatch) {
                sleep(3)
                snap("\(prefix)-04c-voice-banner")
            }
        }

        if tap(app.buttons["Ayarlar"].firstMatch) {
            snap("\(prefix)-05-ayarlar")
            if tap(app.staticTexts["Profilim"].firstMatch) {
                snap("\(prefix)-06-profil")
                tap(app.navigationBars.buttons.firstMatch)
            }
            if tap(app.staticTexts["Claude ile bağla"].firstMatch) {
                snap("\(prefix)-06b-claude")
                if tap(app.buttons["Bağlantı kodu oluştur"].firstMatch) {
                    snap("\(prefix)-06c-claude-kod")
                }
                tap(app.navigationBars.buttons.firstMatch)
            }
            tap(app.buttons["Bitti"].firstMatch)
        }

        if tap(app.tabBars.buttons["Liste"].firstMatch) {
            snap("\(prefix)-07-liste")
            if tap(app.staticTexts["Çeyrek sunumunu hazırla"].firstMatch) {
                snap("\(prefix)-08-detay")
                app.swipeUp()
                snap("\(prefix)-09-detay-adimlar")
                if tap(app.buttons["Diğer"].firstMatch) {
                    snap("\(prefix)-10-detay-menu")
                    app.tap()
                }
            }
        }

        if tap(app.tabBars.buttons["Şehir"].firstMatch) {
            snap("\(prefix)-11c-sehir")
            // Tapping a building zooms in and opens its card.
            let building = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Çeyrek sunumunu")).firstMatch
            if tap(building) {
                snap("\(prefix)-11d-sehir-bina")
                tap(app.buttons["Kapat"].firstMatch)
            }
        }

        // Bugün is its own tab: prayer times, calendar, chores; "Haftayı gör" opens the week.
        if tap(app.tabBars.buttons["Bugün"].firstMatch) {
            snap("\(prefix)-10b-bugun-sekme")
            app.swipeUp()
            if tap(app.buttons["Haftayı gör"].firstMatch) {
                snap("\(prefix)-11-bugun")
                if tap(app.buttons["Hafta"].firstMatch) {
                    snap("\(prefix)-11b-hafta")
                    tap(app.buttons["Gün"].firstMatch)
                }
                tap(app.navigationBars.buttons.firstMatch)
            }
        }

        if tap(app.tabBars.buttons["Ara"].firstMatch) {
            let field = app.searchFields.firstMatch
            if field.waitForExistence(timeout: 3) {
                field.tap()
                field.typeText("kira")
            }
            snap("\(prefix)-12-ara")
        }
    }

    @discardableResult
    private func tap(_ element: XCUIElement) -> Bool {
        guard element.waitForExistence(timeout: 5), element.isHittable else { return false }
        element.tap()
        return true
    }

    private func snap(_ name: String) {
        // Let animations settle so the capture shows the final state.
        Thread.sleep(forTimeInterval: 0.8)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
