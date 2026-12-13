import XCTest

/// The journey of a technician on the simulator, against the Triage server started by the
/// ios-e2e job with the demonstration data. One screenshot per step is kept in the results.
final class TechnicianJourneyTests: XCTestCase {
    private let vpnTicket = "Impossible de se connecter au VPN depuis mon domicile"

    @MainActor
    func testLogInOpenTheVPNTicketAndResolveIt() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-reset-session"]
        app.launch()

        // Login
        let email = app.textFields["login.email"]
        XCTAssertTrue(email.waitForExistence(timeout: 20), "The login screen is not shown")
        capture(app, "1-connexion")
        email.tap()
        email.typeText("tech1@triage.test")
        let password = app.secureTextFields["login.password"]
        password.tap()
        password.typeText("password")
        app.buttons["login.submit"].tap()

        // The assigned tickets
        let ticket = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", vpnTicket))
            .firstMatch
        guard ticket.waitForExistence(timeout: 20) else {
            capture(app, "2-echec-apres-connexion")
            let error = app.descendants(matching: .any)["error"]
            XCTFail("The VPN ticket is not in the list. Error shown: \(error.exists ? error.label : "none")")
            return
        }
        dismissSavePasswordOffer(app)
        let hittable = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isHittable == true"), object: ticket)
        guard XCTWaiter.wait(for: [hittable], timeout: 20) == .completed else {
            capture(app, "2-ticket-couvert")
            let hierarchy = XCTAttachment(string: app.debugDescription)
            hierarchy.name = "2-ecran-complet"
            hierarchy.lifetime = .keepAlways
            add(hierarchy)
            XCTFail("The VPN ticket is shown but covered: it cannot be tapped")
            return
        }
        capture(app, "2-mes-tickets")
        ticket.tap()

        // The ticket, then the status "Résolu" among those the server allows
        XCTAssertTrue(app.staticTexts["ticket.description"].waitForExistence(timeout: 20))
        capture(app, "3-ticket-vpn")
        app.buttons["ticket.status"].tap()
        let resolve = app.buttons["status.resolved"]
        XCTAssertTrue(resolve.waitForExistence(timeout: 5), "« Résolu » is not offered")
        resolve.tap()

        let status = app.staticTexts["ticket.status.label"]
        let resolved = NSPredicate(format: "label == %@", "Résolu")
        let isResolved = expectation(for: resolved, evaluatedWith: status)
        wait(for: [isResolved], timeout: 20)

        // A resolved ticket can now be closed: the server offers « Clos »
        let menu = app.buttons["ticket.status"]
        XCTAssertTrue(menu.waitForExistence(timeout: 20))
        menu.tap()
        XCTAssertTrue(app.buttons["status.closed"].waitForExistence(timeout: 5), "« Clos » is not offered")
        capture(app, "4-resolu-clos-propose")
    }

    /// The login fields declare a user name and a password: iOS may then offer to save the
    /// password, in a sheet shown over the application.
    @MainActor
    private func dismissSavePasswordOffer(_ app: XCUIApplication) {
        let sheet = app.sheets.firstMatch
        guard sheet.waitForExistence(timeout: 5) else {
            return
        }
        let notNow = sheet.buttons
            .matching(NSPredicate(format: "label IN %@", ["Not Now", "Pas maintenant"]))
            .firstMatch
        if notNow.waitForExistence(timeout: 2) {
            notNow.tap()
        } else {
            let description = XCTAttachment(string: sheet.debugDescription)
            description.name = "2-feuille-du-systeme"
            description.lifetime = .keepAlways
            add(description)
        }
    }

    @MainActor
    private func capture(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
