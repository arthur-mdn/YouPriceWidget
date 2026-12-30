import XCTest
import WebKit
@testable import YouPriceWidget

final class IntegrationTests: XCTestCase {
    func testReadingRequestsUseFirstPartyHTTPSAndFixedMethods() throws {
        let session = try PortalSession(token: "only-a-fixture")
        let lines = try PortalClient.request(for: .lines, session: session)
        XCTAssertEqual(lines.httpMethod, "GET")
        XCTAssertEqual(lines.url?.absoluteString, "https://api.youprice.fr/Vitrine/msisdn/getActiveNumero")
        XCTAssertEqual(lines.value(forHTTPHeaderField: "Authorization"), "Bearer only-a-fixture")
        let reading = try PortalClient.request(for: .usage("+33600000000"), session: session)
        XCTAssertEqual(reading.httpMethod, "POST")
        XCTAssertEqual(reading.url?.absoluteString, "https://api.youprice.fr/Vitrine/invoice/getSuiviConsoInfo?phoneNumber=%2B33600000000")
        XCTAssertEqual(reading.httpBody, Data("+33600000000".utf8))
        XCTAssertThrowsError(try PortalClient.request(for: .usage("0600000000&x=y"), session: session))
        XCTAssertThrowsError(try PortalSession(token: "not-valid\r\n"))
        try PortalClient.validate(status: 200)
        for (code, expected) in [(401, PortalError.expired), (403, .expired), (429, .rateLimited),
                                 (404, .invalidResponse), (500, .unavailable), (302, .unavailable)] {
            XCTAssertThrowsError(try PortalClient.validate(status: code)) {
                XCTAssertEqual($0 as? PortalError, expected)
            }
        }
    }

    func testPlanRequestsUseFirstPartyGETAndValidatedProductID() throws {
        let session = try PortalSession(token: "plan-fixture")
        let orders = try PortalClient.request(for: .orders, session: session)
        let plan = try PortalClient.request(for: .product("pack_42-A"), session: session)
        XCTAssertEqual(orders.url?.absoluteString, "https://api.youprice.fr/Vitrine/Order/GetCustomerOrderInfo")
        XCTAssertEqual(plan.url?.absoluteString, "https://api.youprice.fr/Vitrine/Product/GetDetail?id=pack_42-A")
        for request in [orders, plan] {
            XCTAssertEqual(request.httpMethod, "GET")
            XCTAssertNil(request.httpBody)
            XCTAssertEqual(request.value(forHTTPHeaderField: "Origin"), PortalClient.origin)
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer plan-fixture")
        }
        for id in ["", "-5", "42&other=1", "x%2Fy", "../anything", "a#1", String(repeating: "a", count: 65)] {
            XCTAssertThrowsError(try PortalClient.request(for: .product(id), session: session))
        }
    }

    func testMissingDomesticLimitUsesOnlyTheActiveProductForTheSelectedLine() async throws {
        let report = #"""
        {"categories":[
          {"libelle":"En France métropolitaine","sousCategories":[{"libelle":"Internet mobile",
           "detais":[{"libelle":"En France","valeur":"175 Mo"}]}]},
          {"libelle":"Europe / DOM","sousCategories":[{"libelle":"Internet","detais":[{"valeur":"10 Mo"}]}]}
        ]}
        """#
        let meters = try PortalParser.meters(from: Data(report.utf8))
        let orders = #"""
        {"result":[{"items":[
          {"phoneNumber":"0600000001","etatLigne":"Inactive","productId":1},
          {"phoneNumber":"0600000002","etatLigne":"Active","productId":2}
        ]},{"items":[{"phoneNumber":"0600000001","etatLigne":"Active","productId":42}]}]}
        """#
        let result = await PortalClient.withPlanLimits(.init(meters: meters), line: "0600000001") { resource in
            switch resource {
            case .orders: return Data(orders.utf8)
            case .product(let id):
                XCTAssertEqual(id, "42")
                return Data(#"{"id":"42","tarifs":[{"volumeMax":0.5}]}"#.utf8)
            default: throw PortalError.invalidResponse
            }
        }.meters
        XCTAssertEqual(result.map(\.id), meters.map(\.id))
        XCTAssertEqual(result.map(\.title), meters.map(\.title))
        XCTAssertEqual(result.map(\.usedGB), meters.map(\.usedGB))
        XCTAssertEqual(result.map(\.limitGB), [0.5, nil])
        XCTAssertEqual(DisplayVolume(try XCTUnwrap(result.first?.usedGB)).text, "175 Mo")
        XCTAssertEqual(DisplayVolume(try XCTUnwrap(result.first?.limitGB)).text, "500 Mo")
    }

    func testMissingCommunicationQuotasUseOneDomesticPlanLookupForTheActiveLine() async throws {
        let data = Data(#"""
        {"categories":[{"libelle":"En France métropolitaine","sousCategories":[
          {"libelle":"Internet mobile","detais":[{"valeur":"23,5 GO","valeurRef":"70 GO Ajustable jusqu'à 90 GO"}]},
          {"libelle":"Appels","detais":[{"libelle":"Heures d'appel en France","valeur":"00:16:07"}]},
          {"libelle":"MMS/SMS","detais":[{"libelle":"SMS en France","valeur":"48"}]}
        ]}]}
        """#.utf8)
        let report = try PortalParser.report(from: data)
        var requests: [String] = []
        let result = await PortalClient.withPlanLimits(report, line: "0600000001") { resource in
            switch resource {
            case .orders:
                requests.append("orders")
                return Data(#"""
                {"result":[{"items":[
                  {"phoneNumber":"0600000002","etatLigne":"Active","productId":31},
                  {"phoneNumber":"0600000001","etatLigne":"Active","productId":32}
                ]}]}
                """#.utf8)
            case .product(let id):
                requests.append(id)
                return Data(#"""
                {"id":32,"isAjustable":true,"tarifs":[{"volumeMax":70},{"volumeMax":90}],
                 "inFrance":"Appels et SMS/MMS illimités vers la France métropolitaine., Jusqu’à 90 Go/mois.",
                 "inEurope":"Jusqu’à 13 Go/mois, 200 SMS, 2 h d'appels"}
                """#.utf8)
            default: throw PortalError.invalidResponse
            }
        }
        XCTAssertEqual(requests, ["orders", "32"])
        XCTAssertEqual(result.meters.first?.limitGB, 70)
        XCTAssertEqual(result.calls, .init(used: 967, quota: .unlimited))
        XCTAssertEqual(result.sms, .init(used: 48, quota: .unlimited))
        XCTAssertEqual(result.roaming, .init(limitGB: 13, smsQuota: .limited(200), callsQuota: .limited(7200)))
        let complete = await PortalClient.withPlanLimits(result, line: "0600000001", includeRoaming: true) { _ in
            XCTFail("No lookup for known allowances")
            throw PortalError.unavailable
        }
        XCTAssertEqual(complete, result)
    }

    func testCommunicationPlanLookupCannotInventUsageOrUseOtherBenefits() async {
        let report = UsageReport(meters: [], sms: .init(used: 25, quota: .unknown))
        for plan in ["", #"{"id":7,"inFrance":"SMS illimités"}"#,
                     #"{"id":8,"inEurope":"Appels et SMS/MMS illimités","inFrance":"Appels illimités"}"#] {
            let result = await PortalClient.withPlanLimits(report, line: "0600000001") { resource in
                if case .orders = resource {
                    return Data(#"{"result":[{"items":[{"phoneNumber":"0600000001","etatLigne":"Active","productId":8}]}]}"#.utf8)
                }
                if plan.isEmpty { throw PortalError.offline }
                return Data(plan.utf8)
            }
            XCTAssertEqual(result.sms, report.sms)
            XCTAssertNil(result.calls)
            if plan.contains("inEurope") {
                XCTAssertEqual(result.roaming, .init(smsQuota: .unlimited, callsQuota: .unlimited))
            } else {
                XCTAssertEqual(result, report)
            }
        }
    }

    func testMissingRoamingOnlyUsesOnePlanLookupAcrossFrenchMobileFormats() async {
        let meter = UsageMeter(id: "national", title: "Internet en France", usedGB: 1, limitGB: 75)
        let report = UsageReport(meters: [meter], sms: .init(used: 9, quota: .limited(50)),
                                 calls: .init(used: 90, quota: .limited(3600)))
        let formats = ["0700000002", "+33700000002", "0033700000002", "33700000002", "07 00 00 00 02"]
        for (line, orderNumber) in zip(formats, formats.dropFirst() + [formats[0]]) {
            var requests: [String] = []
            let result = await PortalClient.withPlanLimits(report, line: line, includeRoaming: true) { resource in
                switch resource {
                case .orders:
                    requests.append("orders")
                    return Data(#"""
                    {"result":[{"items":[
                      {"phoneNumber":"+44700000002","etatLigne":"Active","productId":31},
                      {"phoneNumber":"0700000003","etatLigne":"Active","productId":32},
                      {"phoneNumber":"\#(orderNumber)","etatLigne":"Active","productId":33}
                    ]}]}
                    """#.utf8)
                case .product(let id):
                    requests.append(id)
                    return Data(#"""
                    {"id":33,"inFrance":"Appels et SMS/MMS illimités",
                     "inEurope":"Jusqu’à 18 Go/mois (Go consommés sur votre enveloppe globale)., Appels et SMS/MMS illimités vers la France métropolitaine et zones définies dans le tableau des communications internationales**."}
                    """#.utf8)
                default: throw PortalError.invalidResponse
                }
            }
            XCTAssertEqual(requests, ["orders", "33"])
            XCTAssertEqual(result.roaming, .init(limitGB: 18, smsQuota: .unlimited, callsQuota: .unlimited))
            XCTAssertEqual(result.meters, report.meters)
            XCTAssertEqual(result.sms, report.sms)
            XCTAssertEqual(result.calls, report.calls)
        }
    }

    func testNoRoamingLookupForEmptyReportOrMalformedNumbers() async {
        let nonempty = UsageReport(meters: [], calls: .init(used: 15, quota: .unlimited))
        for line in ["", "600000001", "+44600000001", "+330600000001", "0600000001", "x0600000001"] {
            let report = line == "0600000001" ? UsageReport(meters: []) : nonempty
            let result = await PortalClient.withPlanLimits(report, line: line, includeRoaming: true) { _ in
                XCTFail("Unnecessary lookup")
                throw PortalError.unavailable
            }
            XCTAssertEqual(result, report)
        }
    }

    func testNoExtraRequestsForUnknownMixedDuplicateOrAlreadyCappedMeters() async {
        func meter(_ title: String, _ limit: Double? = nil) -> UsageMeter {
            UsageMeter(id: title, title: title, usedGB: 1.5, limitGB: limit)
        }
        let domestic = meter("Internet en France")
        for meters in [[], [meter("Internet")], [meter("Internet France + DOM")], [meter("Data Europe")],
                       [meter("Bonus Internet en France")], [meter("Appels en France")],
                       [domestic, meter("Data nationale")], [meter("Internet en France", 50)]] {
            let result = await PortalClient.withPlanLimits(.init(meters: meters), line: "0600000001") { _ in
                XCTFail("Unnecessary lookup")
                throw PortalError.invalidResponse
            }.meters
            XCTAssertEqual(result, meters)
        }
    }

    func testWidgetShowsRemainingDataWhenQuotaIsOnlyInPlan() async throws {
        let usage = UsageMeter(id: "national", title: "En France métropolitaine · Internet mobile · En France",
                               usedGB: 37.9, limitGB: nil)
        let result = await PortalClient.withPlanLimits(.init(meters: [usage]), line: "0600000001") { resource in
            switch resource {
            case .orders:
                return Data(#"{"result":[{"items":[{"phoneNumber":"0600000001","etatLigne":"Active","productId":23}]}]}"#.utf8)
            case .product("23"):
                return Data(#"{"tarifs":[{"volumeMax":"100,0"}]}"#.utf8)
            default: throw PortalError.invalidResponse
            }
        }.meters
        let meter = try XCTUnwrap(result.first)
        XCTAssertEqual(meter.shortTitle, "Internet en France")
        let quota = try XCTUnwrap(CounterReading(.internet, in: WidgetSnapshot(meter: meter)).flatMap(UsageQuota.init))
        XCTAssertEqual(quota.limit, 100)
        XCTAssertEqual(quota.fraction(for: .used), 0.379, accuracy: 1e-8)
        XCTAssertEqual(quota.usageLabel(for: .used), "38 % utilisés")
        XCTAssertEqual(quota.reading(for: .used).value, 37.9, accuracy: 1e-8)
        XCTAssertEqual(quota.reading(for: .used).label, "utilisés")
        XCTAssertEqual(quota.fraction(for: .remaining), 0.621, accuracy: 1e-8)
        XCTAssertEqual(quota.usageLabel(for: .remaining), "62 % restants")
        XCTAssertEqual(quota.reading(for: .remaining).value, 62.1, accuracy: 1e-8)
        XCTAssertEqual(quota.reading(for: .remaining).label, "restants")
    }

    func testWidgetVolumeUnitsAndAgreement() throws {
        XCTAssertEqual(DisplayVolume(0, limitGB: 20).text, "0 Go")
        XCTAssertEqual(DisplayVolume(0, limitGB: 0.5).text, "0 Mo")
        XCTAssertEqual(DisplayVolume(0.000_001).text, "< 0,01 Mo")
        XCTAssertEqual(DisplayVolume(0.000_5).text, "0,5 Mo")
        XCTAssertEqual(DisplayVolume(0.999).text, "999 Mo")
        XCTAssertEqual(DisplayVolume(1.0).text, "1 Go")
        XCTAssertEqual(DisplayVolume(8.6).text, "8,6 Go")
        XCTAssertEqual(DisplayVolume(Double.nan).text, "—")
        XCTAssertEqual(GaugeMode.used.volumeLabel(for: 0.001), "utilisé")
        XCTAssertEqual(GaugeMode.used.volumeLabel(for: 0.175), "utilisés")
        let meter = UsageMeter(id: "fr", title: "France", usedGB: 19.998, limitGB: 20)
        let quota = try XCTUnwrap(CounterReading(.internet, in: WidgetSnapshot(meter: meter)).flatMap(UsageQuota.init))
        let remaining = quota.reading(for: .remaining)
        XCTAssertEqual(DisplayVolume(remaining.value).text, "2 Mo")
        XCTAssertEqual(remaining.label, "restants")
        XCTAssertEqual(quota.usageLabel(for: .remaining), "< 1 % restant")
    }

    func testWidgetDistinguishesNearlyEmptyAndExceededAllowances() throws {
        func quota(_ used: Double, limit: Double? = 20) -> UsageQuota? {
            let meter = UsageMeter(id: "fr", title: "France", usedGB: used, limitGB: limit)
            return CounterReading(.internet, in: WidgetSnapshot(meter: meter)).flatMap(UsageQuota.init)
        }
        XCTAssertNil(quota(5, limit: nil))
        XCTAssertNil(quota(5, limit: 0))
        XCTAssertEqual(quota(0)?.usageLabel(for: .used), "0 % utilisé")
        XCTAssertEqual(quota(0)?.usageLabel(for: .remaining), "100 % restants")
        XCTAssertEqual(quota(0.001)?.usageLabel(for: .used), "< 1 % utilisé")
        XCTAssertEqual(quota(0.001)?.usageLabel(for: .remaining), "> 99 % restants")
        XCTAssertEqual(quota(19.999)?.usageLabel(for: .used), "> 99 % utilisés")
        XCTAssertEqual(quota(19.999)?.usageLabel(for: .remaining), "< 1 % restant")
        XCTAssertEqual(quota(20)?.usageLabel(for: .used), "100 % utilisés")
        XCTAssertEqual(quota(20)?.usageLabel(for: .remaining), "0 % restant")
        XCTAssertEqual(quota(20)?.reading(for: .remaining).value, 0)

        let over = try XCTUnwrap(quota(20.3))
        XCTAssertEqual(over.fraction(for: .used), 1)
        XCTAssertEqual(over.fraction(for: .remaining), 0)
        XCTAssertEqual(over.usageLabel(for: .used), "Dépassement")
        XCTAssertEqual(over.usageLabel(for: .remaining), "Dépassement")
        XCTAssertEqual(over.reading(for: .used).value, 20.3)
        XCTAssertEqual(DisplayVolume(over.reading(for: .remaining).value).text, "300 Mo")
        XCTAssertEqual(over.reading(for: .remaining).label, "de plus")
    }

    func testPlanLookupFailuresAndAmbiguitiesPreserveTheReading() async {
        let meters = [UsageMeter(id: "national", title: "Données mobiles en France", usedGB: 42, limitGB: nil)]
        let item = #"{"phoneNumber":"0600000001","etatLigne":"Active","productId":"pack-A"}"#
        let alias = item.replacing("0600000001", with: "+33600000001")
        for rows in ["", item + "," + item, item + "," + alias, item.replacing("Active", with: "Pending"),
                     item.replacing("0600000001", with: "+44600000001"),
                     item.replacing("0600000001", with: "600000001")] {
            let result = await PortalClient.withPlanLimits(.init(meters: meters), line: "0600000001") { resource in
                guard case .orders = resource else {
                    XCTFail("No unique matching active product")
                    throw PortalError.invalidResponse
                }
                return Data(#"{"result":[{"items":[\#(rows)]}]}"#.utf8)
            }.meters
            XCTAssertEqual(result, meters)
        }
        for plan in ["", "{}", #"{"tarifs":[]}"#, #"{"tarifs":[{"volumeMax":0}]}"#,
                     #"{"tarifs":[{"volumeMax":-2}]}"#, #"{"id":"pack-B","tarifs":[{"volumeMax":80}]}"#,
                     #"{"tarifs":[{"volumeMax":10},{"volumeMax":20}]}"#,
                     #"{"isAjustable":true,"tarifs":[{"volumeMax":80}]}"#] {
            let result = await PortalClient.withPlanLimits(.init(meters: meters), line: "0600000001") { resource in
                if case .orders = resource { return Data(#"{"result":[{"items":[\#(item)]}]}"#.utf8) }
                guard case .product("pack-A") = resource else { XCTFail(); throw PortalError.invalidResponse }
                if plan.isEmpty { throw PortalError.unavailable }
                return Data(plan.utf8)
            }.meters
            XCTAssertEqual(result, meters)
        }
    }

    func testKeychainSharingAndConcurrentLogout() throws {
        // Never use the actual account record, even on a developer's personal iPhone.
        let vault = KeychainVault(service: "test." + UUID().uuidString,
                                  accessGroup: KeychainVault.shared.accessGroup)
        defer { try? vault.clear() }
        XCTAssertFalse(vault.accessGroup.isEmpty)
        let record = UsageState(session: try PortalSession(token: "local-test"))
        try vault.replace(with: record)
        XCTAssertEqual(try vault.read()?.session?.token, "local-test")
        var changed = record
        changed.revision = UUID()
        XCTAssertTrue(try vault.update(changed, replacing: record.revision))
        XCTAssertFalse(try vault.update(record, replacing: record.revision))
        XCTAssertEqual(try vault.read()?.revision, changed.revision)
        try vault.clear()
        XCTAssertFalse(try vault.update(record, replacing: changed.revision))
        XCTAssertNil(try vault.read())
    }

    func testNavigationAllowlist() {
        XCTAssertTrue(LoginPolicy.permits(LoginPolicy.loginURL))
        for url in ["http://espace-client.youprice.fr", "https://espace-client.youprice.fr.example.org/",
                    "https://espace-client.youprice.fr:9000/", "https://api.youprice.fr",
                    "https://example.org@espace-client.youprice.fr/", "data:text/html,test"] {
            XCTAssertFalse(LoginPolicy.permits(URL(string: url)))
        }
    }

    @MainActor
    private func loginWebView(frame: CGRect = .zero, in store: WKWebsiteDataStore = .nonPersistent()) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = store
        config.userContentController.addUserScript(WKUserScript(source: LoginPolicy.prepareLogin,
            injectionTime: .atDocumentStart, forMainFrameOnly: true, in: .defaultClient))
        config.userContentController.addUserScript(WKUserScript(source: LoginPolicy.loginLayout,
            injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: .defaultClient))
        return WKWebView(frame: frame, configuration: config)
    }

    @MainActor
    func testReopeningPortalKeepsDeviceButNeverReusesSessionAndResetForgetsDevice() async throws {
        let profile = LoginProfile(id: UUID())
        XCTAssertTrue(profile.dataStore.isPersistent)
        XCTAssertNotEqual(profile.id, LoginProfile.youPrice.id)
        func openForm() async throws -> WKWebView {
            let view = loginWebView(in: profile.dataStore)
            view.loadHTMLString("<html><body>Fixture</body></html>", baseURL: LoginPolicy.loginURL)
            for _ in 0..<100 {
                try await Task.sleep(for: .milliseconds(50))
                if !view.isLoading { break }
            }
            return view
        }

        // Simulate closing the sheet after the portal wrote its data but before handoff.
        do {
            let first = try await openForm()
            _ = try await first.evaluateJavaScript("""
                localStorage.setItem('publicKey', 'device-fixture');
                localStorage.setItem('user_token', 'previous');
                localStorage.setItem('hasconnexionok', 'true');
                true
                """)
        }
        do {
            let second = try await openForm()
            let kept = try await second.evaluateJavaScript("""
                localStorage.length === 1 && localStorage.getItem('publicKey') === 'device-fixture'
                """)
            XCTAssertEqual(kept as? Bool, true)
            _ = try await second.evaluateJavaScript("""
                localStorage.setItem('user_token', JSON.stringify('fresh'));
                history.replaceState(null, '', '/espace-client-suivi-consommation'); true
                """)
            let session = try await second.evaluateJavaScript(LoginPolicy.readSession, in: nil, contentWorld: .defaultClient)
            XCTAssertEqual(session as? String, "fresh")
            let cleaned = try await second.evaluateJavaScript("""
                localStorage.getItem('user_token') === null && localStorage.getItem('publicKey') === 'device-fixture'
                """)
            XCTAssertEqual(cleaned as? Bool, true)
        }
        let hasData = await profile.hasData()
        XCTAssertTrue(hasData)
        let vault = KeychainVault(service: "test." + UUID().uuidString, accessGroup: KeychainVault.shared.accessGroup)
        defer { try? vault.clear() }
        try vault.replace(with: UsageState(session: try PortalSession(token: "fresh")))
        let model = DashboardModel(store: UsageStore(vault: vault, api: PortalClient()), loginProfile: profile)
        model.signOut()
        for _ in 0..<100 where model.busy { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertFalse(model.busy)
        XCTAssertNil(try vault.read())
        let remaining = await profile.hasData()
        XCTAssertFalse(remaining)
        let third = try await openForm()
        let forgotten = try await third.evaluateJavaScript("localStorage.getItem('publicKey') === null")
        XCTAssertEqual(forgotten as? Bool, true)
    }

    @MainActor
    func testLoginAutoFillIncludesDynamicallyAddedConfirmationCode() async throws {
        let view = loginWebView()
        view.loadHTMLString("""
            <!doctype html>
            <header class="login"><form>
              <input type="text" formcontrolname="username">
              <input type="password" formcontrolname="password">
            </form></header>
            <form><input type="password" autocomplete="off"></form>
            """, baseURL: LoginPolicy.loginURL)
        for _ in 0..<100 {
            try await Task.sleep(for: .milliseconds(50))
            if !view.isLoading { break }
        }
        let initial = try await view.evaluateJavaScript("""
            Array.from(document.querySelectorAll('input'), field => field.autocomplete)
            """)
        XCTAssertEqual(initial as? [String], ["username", "current-password", "off"])
        let form = try await view.evaluateJavaScript("""
            const [account, password] = document.querySelectorAll('header.login input');
            account.type === 'email' && account.inputMode === 'email' &&
              account.autocapitalize === 'none' && account.spellcheck === false &&
              !!account.id && !!password.id && account.id !== password.id &&
              !account.name && !password.name && account.form.autocomplete === 'on'
            """)
        XCTAssertEqual(form as? Bool, true)

        _ = try await view.evaluateJavaScript("""
            password.type = 'text';
            document.querySelector('header.login').insertAdjacentHTML('beforeend',
              '<form class="auth-code-form"><input type="text" name="codeConfirmation"></form>');
            true
            """)
        let code = try await view.evaluateJavaScript("document.querySelector('[name=codeConfirmation]').autocomplete")
        XCTAssertEqual(code as? String, "one-time-code")
        let revealed = try await view.evaluateJavaScript("password.type")
        XCTAssertEqual(revealed as? String, "text")
    }

    @MainActor
    func testAutoFillIgnoresPasswordResetAndNonLoginPages() async throws {
        let view = loginWebView()
        view.loadHTMLString("""
            <!doctype html>
            <header class="login"><form>
              <input type="text" formcontrolname="username">
              <input type="password" formcontrolname="password" autocomplete="new-password">
              <input type="password" formcontrolname="password_cnfrm">
            </form></header>
            """, baseURL: LoginPolicy.loginURL)
        for _ in 0..<100 {
            try await Task.sleep(for: .milliseconds(50))
            if !view.isLoading { break }
        }
        let attributes = "Array.from(document.querySelectorAll('input'), field => field.autocomplete)"
        let before = try await view.evaluateJavaScript(attributes)
        XCTAssertEqual(before as? [String], ["", "new-password", ""])
        _ = try await view.evaluateJavaScript("""
            history.replaceState(null, '', '/autre-page');
            document.querySelector('[formcontrolname="password_cnfrm"]').remove();
            true
            """)
        let after = try await view.evaluateJavaScript(attributes)
        XCTAssertEqual(after as? [String], ["", "new-password"])
    }

    @MainActor
    private func visibleLoginPage() async throws -> WKWebView {
        let view = loginWebView(frame: CGRect(x: 0, y: 80, width: 375, height: 360))
        let window = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first?.keyWindow)
        window.addSubview(view)
        view.loadHTMLString("""
            <!doctype html>
            <meta name="viewport" content="width=device-width, initial-scale=1">
            <header class="login"><div class="content login"></div></header>
            <template><form>
              <input type="text" formcontrolname="username" placeholder="Adresse mail">
              <input type="password" formcontrolname="password" placeholder="Mot de passe">
              <button type="submit">Se connecter</button>
            </form></template>
            <script>
              function showForm() {
                document.querySelector('.content.login').append(document.querySelector('template').content);
              }
            </script>
            """, baseURL: LoginPolicy.loginURL)
        for _ in 0..<100 {
            try await Task.sleep(for: .milliseconds(50))
            if !view.isLoading { break }
        }
        return view
    }

    @MainActor
    func testLoginFocusWaitsForFormAndDoesNotReopenKeyboardAfterBlur() async throws {
        let view = try await visibleLoginPage()
        defer { view.removeFromSuperview() }
        let waiting = try await view.evaluateJavaScript(LoginPolicy.focusLogin, in: nil, contentWorld: .defaultClient)
        XCTAssertEqual(waiting as? Bool, false)
        _ = try await view.evaluateJavaScript("showForm(); true")
        let ready = try await view.evaluateJavaScript(LoginPolicy.focusLogin, in: nil, contentWorld: .defaultClient)
        XCTAssertEqual(ready as? Bool, true)
        let focused = try await view.evaluateJavaScript("document.activeElement.getAttribute('formcontrolname')")
        XCTAssertEqual(focused as? String, "username")
        let next = try await view.evaluateJavaScript("""
            const event = new KeyboardEvent('keydown', {key: 'Enter', bubbles: true, cancelable: true});
            const account = document.activeElement;
            account.enterKeyHint === 'next' && !account.dispatchEvent(event) &&
              document.activeElement.getAttribute('formcontrolname') === 'password'
            """)
        XCTAssertEqual(next as? Bool, true)
        _ = try await view.evaluateJavaScript("document.activeElement.blur(); true")
        _ = try await view.evaluateJavaScript(LoginPolicy.focusLogin, in: nil, contentWorld: .defaultClient)
        let dismissed = try await view.evaluateJavaScript("document.activeElement === document.body")
        XCTAssertEqual(dismissed as? Bool, true)
    }

    @MainActor
    func testLoginFocusRespectsInteractionConfirmationAndNavigation() async throws {
        for scenario in [
            "const password = document.querySelector('input[type=password]'); password.focus(); password.blur()",
            "document.querySelector('header.login').insertAdjacentHTML('beforeend', '<form class=auth-code-form><input name=codeConfirmation></form>')",
            "history.replaceState(null, '', '/autre-page')"
        ] {
            let view = try await visibleLoginPage()
            defer { view.removeFromSuperview() }
            _ = try await view.evaluateJavaScript("showForm(); \(scenario); true")
            let done = try await view.evaluateJavaScript(LoginPolicy.focusLogin, in: nil, contentWorld: .defaultClient)
            XCTAssertEqual(done as? Bool, true, scenario)
            let untouched = try await view.evaluateJavaScript("document.activeElement === document.body")
            XCTAssertEqual(untouched as? Bool, true, scenario)
        }
    }

    @MainActor
    func testLoginFieldsStayReadableAndReachableInShortViewport() async throws {
        let view = loginWebView(frame: CGRect(x: 0, y: 80, width: 375, height: 240))
        let window = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first?.keyWindow)
        window.addSubview(view)
        defer { view.removeFromSuperview() }
        view.loadHTMLString("""
            <!doctype html>
            <meta name="viewport" content="width=device-width, initial-scale=1">
            <style>
              header.login, .content.login { height: 100vh; }
              header.login { overflow: hidden; }
              input { font-size: 11px; }
            </style>
            <header class="login"><div class="content login">
              <form style="padding: 380px 0"><input type="email"><input type="password"></form>
            </div></header>
            """, baseURL: LoginPolicy.loginURL)
        for _ in 0..<100 {
            try await Task.sleep(for: .milliseconds(50))
            if !view.isLoading { break }
        }
        let belowFold = try await view.evaluateJavaScript("""
            const field = document.querySelector('input[type=password]');
            field.getBoundingClientRect().top > window.innerHeight
            """)
        XCTAssertEqual(belowFold as? Bool, true)
        _ = try await view.evaluateJavaScript("field.focus(); true")
        for _ in 0..<40 {
            try await Task.sleep(for: .milliseconds(50))
            let visible = try await view.evaluateJavaScript("""
                document.activeElement === field && window.visualViewport.scale === 1 &&
                  parseFloat(getComputedStyle(field).fontSize) >= 16 && window.scrollY > 0 &&
                  field.getBoundingClientRect().top >= 0 && field.getBoundingClientRect().bottom <= window.innerHeight
                """)
            if visible as? Bool == true { return }
        }
        XCTFail("Le champ doit rester à échelle normale et devenir visible dès le focus.")
    }

    @MainActor
    func testIsolatedBrowserSessionReadOnSuccessfulRouteOnly() async throws {
        let rules = try await WKContentRuleListStore.default().compileContentRuleList(
            forIdentifier: "TestPortalOnly", encodedContentRuleList: LoginPolicy.rules)
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.userContentController.add(try XCTUnwrap(rules))
        config.userContentController.addUserScript(WKUserScript(source: LoginPolicy.constrainPage,
            injectionTime: .atDocumentStart, forMainFrameOnly: true, in: .defaultClient))
        let view = WKWebView(frame: .zero, configuration: config)
        view.loadHTMLString("<html><head></head><body>Fixture</body></html>", baseURL: LoginPolicy.loginURL)
        for _ in 0..<100 {
            try await Task.sleep(for: .milliseconds(50))
            if !view.isLoading { break }
        }
        let policy = try await view.evaluateJavaScript("document.querySelector('meta[http-equiv]').content")
        XCTAssertTrue((policy as? String)?.contains("connect-src 'self' https://api.youprice.fr") == true)
        _ = try await view.evaluateJavaScript("localStorage.setItem('user_token',JSON.stringify('fixture')); true")
        let login = try await view.evaluateJavaScript(LoginPolicy.readSession, in: nil, contentWorld: .defaultClient)
        XCTAssertNil(login as? String)
        _ = try await view.evaluateJavaScript("history.replaceState(null, '', '/espace-client-suivi-consommation'); true")
        let ready = try await view.evaluateJavaScript(LoginPolicy.readSession, in: nil, contentWorld: .defaultClient)
        XCTAssertEqual(ready as? String, "fixture")
    }
}
