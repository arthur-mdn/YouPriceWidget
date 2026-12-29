#if PORTAL_SMOKE_TEST && targetEnvironment(simulator)
import XCTest
import WebKit
@testable import YouPriceWidget

// Explicitly opt in for this single network test. No form is filled or submitted.
final class PublicPortalTests: XCTestCase {
    @MainActor
    func testPublicFormLoadsWithPrivacyRules() async throws {
        let browser = LoginBrowser()
        let task = Task { await browser.run(in: .nonPersistent()) { _ in XCTFail("Unexpected login") } }
        defer {
            task.cancel()
            browser.webView?.removeFromSuperview()
            browser.stop()
        }
        let window = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first?.keyWindow)
        var added = false
        for _ in 0..<80 {
            try await Task.sleep(for: .milliseconds(300))
            if let message = browser.message { return XCTFail(message) }
            guard let page = browser.webView else { continue }
            if !added {
                // Simulate the space left above the keyboard without entering credentials.
                page.frame = CGRect(x: 0, y: 80, width: window.bounds.width, height: 240)
                window.addSubview(page)
                added = true
            }
            guard !browser.loading else { continue }
            let check = "document.querySelector('input[type=password]') !== null"
            guard try await page.evaluateJavaScript(check, in: nil, contentWorld: .defaultClient) as? Bool == true else { continue }
            XCTAssertTrue(LoginPolicy.permits(page.url))
            let hints = try await page.evaluateJavaScript("""
                ['username', 'password'].map(name =>
                  document.querySelector('header.login input[formcontrolname="' + name + '"]')?.autocomplete ?? '')
                """, in: nil, contentWorld: .defaultClient)
            XCTAssertEqual(hints as? [String], ["username", "current-password"])
            let layout = """
            (() => {
              const field = document.querySelector('input[type=password]');
              field.scrollIntoView({block: 'center', behavior: 'instant'});
              const rect = field.getBoundingClientRect();
              return parseFloat(getComputedStyle(field).fontSize) >= 16 &&
                rect.top >= 0 && rect.bottom <= window.innerHeight + 1;
            })()
            """
            let reachable = try await page.evaluateJavaScript(layout, in: nil, contentWorld: .defaultClient)
            XCTAssertEqual(reachable as? Bool, true, "Le champ doit rester lisible et accessible par défilement.")
            let external = """
            performance.getEntriesByType('resource').some(r => r.transferSize > 0 &&
              !['espace-client.youprice.fr', 'api.youprice.fr'].includes(new URL(r.name).hostname))
            """
            let sent = try await page.evaluateJavaScript(external, in: nil, contentWorld: .defaultClient)
            XCTAssertEqual(sent as? Bool, false)
            return
        }
        XCTFail("Le formulaire public de connexion n’est pas apparu.")
    }
}
#endif
