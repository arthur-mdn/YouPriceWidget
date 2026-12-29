import SwiftUI
import WebKit

/// A stable app-only WebKit profile. Neither Safari nor the widget uses it.
@MainActor
struct LoginProfile {
    static let youPrice = LoginProfile(id: UUID(uuidString: "3AF326CC-5C79-4D3D-B918-F00D8C4B3AF7")!)
    let id: UUID

    var dataStore: WKWebsiteDataStore { WKWebsiteDataStore(forIdentifier: id) }

    func hasData() async -> Bool {
        let records = await dataStore.dataRecords(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes())
        return !records.isEmpty
    }

    func clear() async {
        await dataStore.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
    }
}

/// Only the official sign-in page and its path after successful authentication participate.
enum LoginPolicy {
    static let loginURL = URL(string: PortalClient.origin + "/connexion-espace-client")!
    static let usagePath = "/espace-client-suivi-consommation"

    static func permits(_ url: URL?) -> Bool {
        guard let url else { return false }
        return url.scheme == "https" && url.host == "espace-client.youprice.fr" &&
            (url.port == nil || url.port == 443) && url.user == nil && url.password == nil
    }

    // WebKit applies these rules to subresources as well as navigation. Fail closed
    // if compilation fails. Each exception ends with a slash to enforce the exact host.
    static let rules = #"""
    [
      {"trigger":{"url-filter":".*"},"action":{"type":"block"}},
      {"trigger":{"url-filter":"^https://espace-client\\.youprice\\.fr/"},"action":{"type":"ignore-previous-rules"}},
      {"trigger":{"url-filter":"^https://api\\.youprice\\.fr/Vitrine/"},"action":{"type":"ignore-previous-rules"}},
      {"trigger":{"url-filter":"^data:"},"action":{"type":"ignore-previous-rules"}}
    ]
    """#

    // Limit connections even from inline scripts. No input, password, code or cookie is inspected.
    static let constrainPage = """
    (() => {
      const insert = () => {
        if (!document.head) return false;
        const meta = document.createElement('meta');
        meta.httpEquiv = 'Content-Security-Policy';
        meta.content = "default-src 'self' data:; connect-src 'self' https://api.youprice.fr; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; frame-src 'none'; form-action 'self'; base-uri 'self'; object-src 'none'";
        document.head.prepend(meta);
        return true;
      };
      if (!insert()) {
        const observer = new MutationObserver(() => { if (insert()) observer.disconnect(); });
        observer.observe(document, {childList:true, subtree:true});
      }
    })();
    """

    // Keep the portal's own device marker inside WebKit. A new login must never
    // inherit a previous session, including after an interrupted sign-in.
    private static let keepDevice = """
    for (const key of Object.keys(localStorage)) {
      if (key !== 'publicKey') localStorage.removeItem(key);
    }
    """

    static let prepareLogin = """
    (() => {
      if (location.origin !== '\(PortalClient.origin)' ||
          location.pathname.replace(/\\/$/, '') !== '\(loginURL.path)') return;
      \(keepDevice)
    })()
    """

    // The portal clips the form to one screen. Let it grow when the keyboard
    // reduces the viewport. A 16 px minimum prevents focus zoom without disabling pinch.
    static let loginLayout = """
    (() => {
      const style = document.createElement('style');
      style.textContent = `
        header.login, header.login .content.login {
          height: auto !important;
          min-height: 100dvh;
        }
        header.login input, header.login textarea, header.login select {
          font-size: max(16px, 1em) !important;
        }
      `;
      document.head.append(style);
      // Angular creates the form and the optional second step asynchronously.
      // Provide hints to iOS without reading or submitting any fields.
      const markFields = () => {
        if (location.origin !== '\(PortalClient.origin)' ||
            location.pathname.replace(/\\/$/, '') !== '\(loginURL.path)') return;
        const mark = (selector, hint) => {
          document.querySelectorAll(selector).forEach(field => {
            if (field.autocomplete !== hint) field.autocomplete = hint;
          });
        };
        mark('header.login input[formcontrolname="username"]', 'username');
        mark('header.login input[formcontrolname="password"]', 'current-password');
        mark('.auth-code-form input[name="codeConfirmation"]', 'one-time-code');
      };
      markFields();
      new MutationObserver(markFields).observe(document.body, { childList: true, subtree: true });
      const revealField = () => {
        const field = document.activeElement;
        if (!field?.matches('header.login :is(input, textarea, select)')) return;
        const viewport = window.visualViewport;
        if (viewport.scale !== 1) return;
        const rect = field.getBoundingClientRect();
        if (rect.top >= viewport.offsetTop && rect.bottom <= viewport.offsetTop + viewport.height) return;
        field.scrollIntoView({
          block: 'center', inline: 'nearest',
          behavior: matchMedia('(prefers-reduced-motion: reduce)').matches ? 'instant' : 'smooth'
        });
      };
      document.addEventListener('focusin', () => requestAnimationFrame(revealField));
      window.visualViewport.addEventListener('resize', revealField);
    })();
    """

    static let readSession = """
    (() => {
      if (location.origin !== '\(PortalClient.origin)' ||
          location.pathname.replace(/\\/$/, '') !== '\(usagePath)') return null;
      const value = localStorage.getItem('user_token');
      if (!value) return '';
      \(keepDevice)
      try {
        const token = JSON.parse(value);
        return typeof token === 'string' ? token : '';
      } catch { return value; }
    })();
    """
}

@MainActor
final class LoginBrowser: NSObject, ObservableObject, WKNavigationDelegate {
    @Published private(set) var webView: WKWebView?
    @Published private(set) var loading = true
    @Published private(set) var message: String?

    func run(in dataStore: WKWebsiteDataStore, onSession: @escaping (PortalSession) -> Void) async {
        stop()
        message = nil
        loading = true
        let config = WKWebViewConfiguration()
        config.websiteDataStore = dataStore
        config.preferences.javaScriptCanOpenWindowsAutomatically = false
        config.allowsAirPlayForMediaPlayback = false
        config.limitsNavigationsToAppBoundDomains = true
        let content = config.userContentController
        do {
            let rule = try await WKContentRuleListStore.default().compileContentRuleList(
                forIdentifier: "YouPriceOnly-v1", encodedContentRuleList: LoginPolicy.rules
            )
            guard !Task.isCancelled else { return }
            guard let rule else { throw PortalError.unavailable }
            content.add(rule)
        } catch {
            if !Task.isCancelled { message = "Le filtre de confidentialité n’a pas pu démarrer. Aucune page n’a été ouverte." }
            return
        }
        content.addUserScript(WKUserScript(source: LoginPolicy.constrainPage, injectionTime: .atDocumentStart,
                                           forMainFrameOnly: true, in: .defaultClient))
        content.addUserScript(WKUserScript(source: LoginPolicy.prepareLogin, injectionTime: .atDocumentStart,
                                           forMainFrameOnly: true, in: .defaultClient))
        content.addUserScript(WKUserScript(source: LoginPolicy.loginLayout, injectionTime: .atDocumentEnd,
                                           forMainFrameOnly: true, in: .defaultClient))
        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = self
        view.allowsLinkPreview = false
        view.scrollView.keyboardDismissMode = .interactive
        webView = view
        view.load(URLRequest(url: LoginPolicy.loginURL, timeoutInterval: 25))
        // Angular updates history without a full navigation. Observe the completed route
        // in an isolated content world only while this sheet is on screen.
        var missingSession = 0
        while !Task.isCancelled, message == nil {
            do { try await Task.sleep(for: .milliseconds(700)) } catch { return }
            guard view === webView else { return }
            guard !view.isLoading, LoginPolicy.permits(view.url) else { continue }
            let result = try? await view.evaluateJavaScript(LoginPolicy.readSession, in: nil, contentWorld: .defaultClient)
            guard !Task.isCancelled, view === webView else { return }
            guard let token = result as? String else { continue }
            if token.isEmpty {
                missingSession += 1
                if missingSession >= 10 {
                    message = "Le suivi s’est ouvert sans session lisible. Le portail a peut-être changé."
                }
                continue
            }
            guard let session = try? PortalSession(token: token) else {
                message = "La session YouPrice n’a pas pu être reconnue. Fermez la fenêtre et réessayez."
                return
            }
            if let expiry = session.expiresAt, expiry <= .now {
                message = "Cette session a déjà expiré. Reconnectez-vous à YouPrice."
                return
            }
            stop()
            onSession(session)
            return
        }
    }

    func stop() {
        webView?.navigationDelegate = nil
        webView?.stopLoading()
        webView = nil
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
        let trusted = navigationAction.targetFrame?.isMainFrame == true &&
            LoginPolicy.permits(navigationAction.request.url)
        decisionHandler(trusted ? .allow : .cancel)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        loading = false
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        failed(error)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        failed(error)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        message = "La fenêtre YouPrice s’est fermée. Relancez la connexion."
    }

    private func failed(_ error: Error) {
        guard (error as NSError).code != NSURLErrorCancelled else { return }
        message = "Connexion au portail impossible. Vérifiez le réseau puis réessayez."
    }
}

private struct PortalWebView: UIViewRepresentable {
    let webView: WKWebView
    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

struct PortalLogin: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var browser = LoginBrowser()
    @State private var attempt = 0
    let profile: LoginProfile
    let onSession: (PortalSession) -> Void

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let message = browser.message {
                    ContentUnavailableView {
                        Label("Connexion interrompue", systemImage: "wifi.exclamationmark")
                    } description: {
                        Text(message)
                    } actions: {
                        Button("Réessayer") { attempt += 1 }
                            .buttonStyle(.borderedProminent)
                            .tint(Palette.blue)
                            .foregroundStyle(Palette.midnight)
                    }
                } else {
                    if browser.loading { ProgressView().tint(Palette.blue).padding() }
                    if let view = browser.webView {
                        PortalWebView(webView: view).id(ObjectIdentifier(view))
                    } else { Spacer() }
                    Divider()
                    Text("YouPrice peut reconnaître cet iPhone à la prochaine connexion. L’app ne lit ni votre mot de passe ni votre code.")
                        .font(.footnote).foregroundStyle(Palette.caption(.light))
                        .padding(.horizontal).padding(.vertical, 10)
                }
            }
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Label("espace-client.youprice.fr", systemImage: "lock.fill")
                        .font(.subheadline.bold()).labelStyle(.titleAndIcon)
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
        .preferredColorScheme(.light)
        .presentationContentInteraction(.scrolls)
        .tint(Palette.link)
        .task(id: attempt) { await browser.run(in: profile.dataStore, onSession: onSession) }
        .onDisappear { browser.stop() }
    }
}
