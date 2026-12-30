import AuthenticationServices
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

    // Keep the portal's controls, messages and validation. Only compact the login pair.
    // A 16 px minimum prevents focus zoom without disabling pinch.
    private static let formStyle = """
    header.login, header.login .content.login {
      height: auto !important;
      min-height: 100dvh;
    }
    header.login input, header.login textarea, header.login select {
      font-size: max(16px, 1em) !important;
    }
    header.login .content.login:has(form[data-yp-login]) {
      display: flex;
      flex-direction: column;
    }
    header.login .container.login:has(form[data-yp-login]) { margin: auto 0; }
    header.login .form_login:has(form[data-yp-login]) {
      box-sizing: border-box;
      width: min(100%, 440px);
      margin: 0 auto !important;
      padding: 18px 22px;
    }
    header.login .form_login:has(form[data-yp-login]) > h2 {
      font-size: 32px;
      margin: 0;
    }
    header.login .form_login:has(form[data-yp-login]) > h2 + p {
      font-size: 14px;
      line-height: 1.4;
      margin: 6px 0 22px;
      text-wrap: balance;
    }
    header.login .form_login form[data-yp-login] {
      --field-height: 48px;
      width: 100%;
      display: flex;
      flex-direction: column;
    }
    header.login form[data-yp-login] input[formcontrolname] {
      box-sizing: border-box;
      width: 100%;
      height: var(--field-height);
      padding: 0 14px;
      margin: 0 0 10px;
      border-radius: 12px;
    }
    header.login form[data-yp-login] input[formcontrolname="password"] { padding-right: 50px; }
    header.login form[data-yp-login] input::placeholder { color: #536780; opacity: 1; }
    header.login form[data-yp-login] input:focus { outline: 2px solid #99ccff; outline-offset: 1px; }
    header.login form[data-yp-login] .eye {
      /* Keep the portal's visibility switch aligned with the 48px password field. */
      display: grid;
      place-items: center;
      width: 48px;
      height: var(--field-height);
      margin: calc(-10px - var(--field-height)) 0 10px auto !important;
    }
    header.login form[data-yp-login] .reset_pass {
      margin: 0 0 12px !important;
      font-size: 13px !important;
      line-height: 22px;
    }
    header.login form[data-yp-login] button.login-submit {
      margin: 0;
      width: 100%;
      min-height: var(--field-height);
      border-radius: 12px;
      font-size: 16px;
    }
    header.login form[data-yp-login] .sendMail {
      order: 1;
      margin: 14px 0 0;
      font-size: 12px;
      line-height: 1.4;
    }
    @media (max-height: 490px) {
      header.login .form_login:has(form[data-yp-login]) { padding-block: 10px; }
      header.login .form_login:has(form[data-yp-login]) > :is(h2, h2 + p) { display: none; }
    }
    @media (max-height: 335px) {
      /* With the keyboard open on small phones, prioritize the form over the store navigation. */
      header.login .content.login:has(form[data-yp-login]) > app-navbar { display: none; }
    }
    @media (max-height: 270px) {
      header.login .form_login:has(form[data-yp-login]) { padding: 8px 16px; }
      header.login .form_login form[data-yp-login] { --field-height: 44px; }
      header.login form[data-yp-login] .reset_pass { margin-bottom: 6px !important; }
      header.login form[data-yp-login] .sendMail { margin-top: 8px; line-height: 1.25; }
    }
    """

    static let loginLayout = """
    (() => {
      const style = document.createElement('style');
      style.textContent = `\(formStyle)`;
      document.head.append(style);
      const onLoginPage = () => location.origin === '\(PortalClient.origin)' &&
        location.pathname.replace(/\\/$/, '') === '\(loginURL.path)';
      // Angular creates the form and the optional second step asynchronously.
      // Provide hints to iOS without reading or submitting any fields.
      const hint = (element, attribute, value) => {
        if (element.getAttribute(attribute) !== value) element.setAttribute(attribute, value);
      };
      const nextField = event => {
        if (event.key !== 'Enter' || event.isComposing || !onLoginPage()) return;
        const form = event.currentTarget.form;
        if (!form || form.querySelector('[formcontrolname="password_cnfrm"]')) return;
        const password = form.querySelector('input[formcontrolname="password"]');
        if (!password || password.disabled || !password.getClientRects().length) return;
        event.preventDefault();
        password.focus();
      };
      const markFields = () => {
        if (!onLoginPage()) return;
        const account = document.querySelector('header.login input[formcontrolname="username"]');
        const form = account?.form;
        const password = form?.querySelector('input[formcontrolname="password"]');
        if (password && !form.querySelector('[formcontrolname="password_cnfrm"]')) {
          // Stable IDs help password managers match the pair. Do not add names
          // to these controls: native form submission would serialize them.
          hint(form, 'autocomplete', 'on');
          hint(form, 'data-yp-login', '');
          if (!account.id) account.id = 'youprice-username';
          if (!password.id) password.id = 'youprice-current-password';
          if (account.type === 'text') account.type = 'email';
          hint(account, 'inputmode', 'email');
          hint(account, 'autocapitalize', 'none');
          hint(account, 'autocorrect', 'off');
          hint(account, 'spellcheck', 'false');
          hint(account, 'autocomplete', 'username');
          hint(account, 'enterkeyhint', 'next');
          account.addEventListener('keydown', nextField);
          hint(password, 'autocomplete', 'current-password');
        }
        const code = document.querySelector('.auth-code-form input[name="codeConfirmation"]');
        if (code) hint(code, 'autocomplete', 'one-time-code');
      };
      markFields();
      new MutationObserver(markFields).observe(document.body, { childList: true, subtree: true });

      // Only the app's isolated content world can call this function. Wait for
      // Angular, but never override a tap, typing, a dismissed keyboard or a new step.
      let pending = true;
      const cancel = () => { pending = false; };
      for (const event of ['pointerdown', 'keydown', 'focusin']) {
        document.addEventListener(event, cancel, {capture: true, once: true});
      }
      window.focusLogin = () => {
        if (!pending || !onLoginPage() || document.hidden ||
            (document.activeElement && document.activeElement !== document.body) ||
            document.querySelector('.auth-code-form, [formcontrolname="password_cnfrm"], [aria-modal="true"]')) {
          cancel();
          return true;
        }
        const account = document.querySelector('header.login form[data-yp-login] input[formcontrolname="username"]');
        if (!account || !account.getClientRects().length || account.disabled || account.readOnly) return false;
        cancel();
        account.focus();
        return true;
      };

      const revealField = () => {
        const field = document.activeElement;
        if (!field?.matches('header.login :is(input, textarea, select)')) return;
        const viewport = window.visualViewport;
        if (viewport.scale !== 1) return;
        const rect = field.getBoundingClientRect();
        const form = field.closest('form[data-yp-login]');
        const first = form?.querySelector('[formcontrolname="username"]')?.getBoundingClientRect();
        const submit = form?.querySelector('.login-submit')?.getBoundingClientRect();
        if (first && submit && submit.bottom - first.top + 16 <= viewport.height) {
          const overflow = submit.bottom + 8 - viewport.offsetTop - viewport.height;
          const start = first.top - 8 - viewport.offsetTop;
          if (start < 0 || overflow > 0) window.scrollBy(0, start < 0 ? start : overflow);
          return;
        }
        if (rect.top >= viewport.offsetTop && rect.bottom <= viewport.offsetTop + viewport.height) return;
        field.scrollIntoView({
          block: 'center', inline: 'nearest',
          behavior: matchMedia('(prefers-reduced-motion: reduce)').matches ? 'instant' : 'smooth'
        });
      };
      document.addEventListener('focusin', () => requestAnimationFrame(revealField));
      window.visualViewport.addEventListener('resize', revealField);
      window.addEventListener('resize', revealField);
    })();
    """

    // Focus synchronously from WebKit's native JS entry point, not the DOM observer.
    static let focusLogin = "window.focusLogin?.() ?? false"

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
        // Bound retries after the page loads. Slow network requests shouldn't
        // consume the time needed by the portal to create the form.
        var focusAttempts = 20
        while !Task.isCancelled, message == nil {
            do { try await Task.sleep(for: .milliseconds(focusAttempts > 0 ? 150 : 700)) } catch { return }
            guard view === webView else { return }
            guard !view.isLoading, LoginPolicy.permits(view.url) else { continue }
            if focusAttempts > 0, view.url?.path == LoginPolicy.loginURL.path, !UIAccessibility.isVoiceOverRunning {
                focusAttempts -= 1
                guard let window = view.window, window.isKeyWindow,
                      window.windowScene?.activationState == .foregroundActive, !view.bounds.isEmpty else { continue }
                // DOM focus alone can leave the software keyboard closed.
                if !view.isFirstResponder { view.becomeFirstResponder() }
                let done = try? await view.evaluateJavaScript(LoginPolicy.focusLogin, in: nil, contentWorld: .defaultClient)
                guard !Task.isCancelled, view === webView else { return }
                if done as? Bool == false { continue }
            }
            focusAttempts = 0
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
    @State private var showAutoFillHelp = false
    @State private var settingsUnavailable = false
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
                }
            }
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Label("espace-client.youprice.fr", systemImage: "lock.fill")
                        .font(.subheadline.bold()).labelStyle(.titleAndIcon)
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: {
                        Label("Fermer", systemImage: "xmark")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showAutoFillHelp = true } label: {
                        Label("Aide au remplissage automatique", systemImage: "questionmark.circle")
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
        .preferredColorScheme(.light)
        .presentationContentInteraction(.scrolls)
        .tint(Palette.link)
        .alert("Remplissage automatique", isPresented: $showAutoFillHelp) {
            Button("Réglages du remplissage") {
                Task {
                    do { try await ASSettingsHelper.openCredentialProviderAppSettings() }
                    catch { settingsUnavailable = true }
                }
            }
            Button("Fermer", role: .cancel) {}
        } message: {
            Text("Touchez la clé « Mots de passe » au-dessus du clavier. Si nécessaire, choisissez « Autres mots de passe » et recherchez « YouPrice ». Si le clavier est fermé, touchez « Adresse mail ».\n\nYouPrice peut reconnaître cet iPhone. L’app ne lit ni votre mot de passe ni votre code.")
        }
        .alert("Ouvrez les réglages de l’iPhone", isPresented: $settingsUnavailable) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Recherchez « Remplissage automatique » dans Réglages, puis activez votre gestionnaire de mots de passe.")
        }
        .task(id: attempt) { await browser.run(in: profile.dataStore, onSession: onSession) }
        .onDisappear { browser.stop() }
    }
}
