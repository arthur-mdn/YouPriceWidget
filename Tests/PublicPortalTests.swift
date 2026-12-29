#if PORTAL_SMOKE_TEST && targetEnvironment(simulator)
import XCTest
import WebKit
@testable import YouPriceWidget

// Explicitly opt in for this single network test. No form is filled or submitted.
final class PublicPortalTests: XCTestCase {
    @MainActor
    func testPublicFormLoadsWithPrivacyRules() async throws {
        let browser = LoginBrowser()
        let task = Task { await browser.run { _ in XCTFail("Unexpected login") } }
        defer {
            task.cancel()
            browser.stop()
        }
        let window = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first?.keyWindow)
        var added = false
        for _ in 0..<80 {
            try await Task.sleep(for: .milliseconds(300))
            if let message = browser.message { return XCTFail(message) }
            guard let page = browser.webView else { continue }
            if !added {
                page.frame = window.bounds
                window.addSubview(page)
                added = true
            }
            guard !browser.loading else { continue }
            let check = "document.querySelector('input[type=password]') !== null"
            guard try await page.evaluateJavaScript(check, in: nil, contentWorld: .defaultClient) as? Bool == true else { continue }
            XCTAssertTrue(LoginPolicy.permits(page.url))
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
