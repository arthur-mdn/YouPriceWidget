#if PORTAL_SMOKE_TEST && targetEnvironment(simulator)
import XCTest
import SwiftUI
import WebKit
@testable import YouPriceWidget

// Opt-in simulator tests on the public page. No form is filled or submitted.
final class PublicPortalTests: XCTestCase {
    @MainActor
    func testPresentedLogin() async throws {
        let window = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first?.keyWindow)
        let root = try XCTUnwrap(window.rootViewController)
        let profile = LoginProfile(id: UUID())
        addTeardownBlock { await profile.clear() }
        let sheet = UIHostingController(rootView: PortalLogin(profile: profile) { _ in XCTFail("Unexpected login") })
        let guide = sheet.view.keyboardLayoutGuide
        root.present(sheet, animated: true)
        defer { sheet.dismiss(animated: false) }
        func findPage(_ view: UIView) -> WKWebView? {
            if let web = view as? WKWebView { return web }
            for child in view.subviews { if let page = findPage(child) { return page } }
            return nil
        }
        // Exercise the real sheet: DOM focus alone doesn't tell us whether iOS
        // displayed its input controls. Give the keyboard time to finish resizing.
        for _ in 0..<80 {
            try await Task.sleep(for: .milliseconds(300))
            guard let page = findPage(sheet.view), !page.isLoading, guide.layoutFrame.height > 0 else { continue }
            let focused = try await page.evaluateJavaScript("""
                document.activeElement?.getAttribute('formcontrolname') === 'username'
                """, in: nil, contentWorld: .defaultClient)
            guard focused as? Bool == true else { continue }
            try await Task.sleep(for: .seconds(1))
            XCTAssertGreaterThan(guide.layoutFrame.height, sheet.view.safeAreaInsets.bottom)
            try await checkControls(in: page)
            return
        }
        XCTFail("Le clavier et le focus du champ e-mail sont attendus à l’ouverture du portail.")
    }

    @MainActor
    private func checkControls(in page: WKWebView) async throws {
        let visible = try await page.evaluateJavaScript("""
            (() => {
                const controls = ['input[formcontrolname="username"]', 'input[formcontrolname="password"]', 'button.login-submit']
                    .map(selector => document.querySelector('header.login ' + selector));
                const viewport = window.visualViewport;
                return document.activeElement === controls[0] && viewport.scale === 1 &&
                    controls.every(element => {
                        if (!element) return false;
                        const rect = element.getBoundingClientRect();
                        return rect.top >= viewport.offsetTop - 1 && rect.bottom <= viewport.offsetTop + viewport.height + 1 &&
                            rect.left >= 0 && rect.right <= viewport.width + 1 && rect.height >= 44 &&
                            parseFloat(getComputedStyle(element).fontSize) >= 16;
                    });
            })()
            """, in: nil, contentWorld: .defaultClient)
        XCTAssertEqual(visible as? Bool, true, "Les deux champs et le bouton doivent être visibles sans zoom ni défilement.")
    }

    @MainActor
    func testPublicFormLoadsWithPrivacyRules() async throws {
        let browser = LoginBrowser()
        let profile = LoginProfile(id: UUID())
        let task = Task { await browser.run(in: profile.dataStore) { _ in XCTFail("Unexpected login") } }
        defer {
            task.cancel()
            browser.webView?.removeFromSuperview()
            browser.stop()
        }
        addTeardownBlock { await profile.clear() }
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
            let check = "document.activeElement?.getAttribute('formcontrolname') === 'username'"
            guard try await page.evaluateJavaScript(check, in: nil, contentWorld: .defaultClient) as? Bool == true else { continue }
            XCTAssertTrue(LoginPolicy.permits(page.url))
            XCTAssertTrue(page.hasOnlySecureContent)
            let hints = try await page.evaluateJavaScript("""
                (() => {
                    const fields = ['username', 'password'].map(name =>
                        document.querySelector('header.login input[formcontrolname="' + name + '"]'));
                    return fields.every(field => field?.id && !field.disabled && field.getBoundingClientRect().width > 0) &&
                        fields[0].form === fields[1].form && fields[0].form?.autocomplete === 'on' &&
                        fields[0].type === 'email' && fields[0].autocomplete === 'username' &&
                        fields[1].type === 'password' && fields[1].autocomplete === 'current-password';
                })()
                """, in: nil, contentWorld: .defaultClient)
            XCTAssertEqual(hints as? Bool, true)
            try await checkControls(in: page)
            let external = """
            performance.getEntriesByType('resource').some(r => r.transferSize > 0 &&
              !['espace-client.youprice.fr', 'api.youprice.fr'].includes(new URL(r.name).hostname))
            """
            let sent = try await page.evaluateJavaScript(external, in: nil, contentWorld: .defaultClient)
            XCTAssertEqual(sent as? Bool, false)
            return
        }
        XCTFail("Le champ e-mail du formulaire public n’a pas reçu le focus.")
    }
}
#endif
