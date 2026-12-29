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
        let result = await PortalClient.withPlanLimit(meters, line: "0600000001") { resource in
            switch resource {
            case .orders: return Data(orders.utf8)
            case .product(let id):
                XCTAssertEqual(id, "42")
                return Data(#"{"id":"42","tarifs":[{"volumeMax":0.5}]}"#.utf8)
            default: throw PortalError.invalidResponse
            }
        }
        XCTAssertEqual(result.map(\.id), meters.map(\.id))
        XCTAssertEqual(result.map(\.title), meters.map(\.title))
        XCTAssertEqual(result.map(\.usedGB), meters.map(\.usedGB))
        XCTAssertEqual(result.map(\.limitGB), [0.5, nil])
    }

    func testNoExtraRequestsForUnknownMixedDuplicateOrAlreadyCappedMeters() async {
        func meter(_ title: String, _ limit: Double? = nil) -> UsageMeter {
            UsageMeter(id: title, title: title, usedGB: 1.5, limitGB: limit)
        }
        let domestic = meter("Internet en France")
        for meters in [[], [meter("Internet")], [meter("Internet France + DOM")], [meter("Data Europe")],
                       [meter("Bonus Internet en France")], [meter("Appels en France")],
                       [domestic, meter("Data nationale")], [meter("Internet en France", 50)]] {
            let result = await PortalClient.withPlanLimit(meters, line: "0600000001") { _ in
                XCTFail("Unnecessary lookup")
                throw PortalError.invalidResponse
            }
            XCTAssertEqual(result, meters)
        }
    }

    func testWidgetShowsRemainingDataWhenQuotaIsOnlyInPlan() async throws {
        let usage = UsageMeter(id: "national", title: "En France métropolitaine · Internet mobile · En France",
                               usedGB: 37.9, limitGB: nil)
        let result = await PortalClient.withPlanLimit([usage], line: "0600000001") { resource in
            switch resource {
            case .orders:
                return Data(#"{"result":[{"items":[{"phoneNumber":"0600000001","etatLigne":"Active","productId":23}]}]}"#.utf8)
            case .product("23"):
                return Data(#"{"tarifs":[{"volumeMax":"100,0"}]}"#.utf8)
            default: throw PortalError.invalidResponse
            }
        }
        let meter = try XCTUnwrap(result.first)
        XCTAssertEqual(meter.shortTitle, "Internet en France")
        let limit = try XCTUnwrap(meter.limitGB)
        XCTAssertEqual(meter.usedGB / limit, 0.379, accuracy: 1e-8)
        XCTAssertEqual(limit - meter.usedGB, 62.1, accuracy: 1e-8)
    }

    func testPlanLookupFailuresAndAmbiguitiesPreserveTheReading() async {
        let meters = [UsageMeter(id: "national", title: "Données mobiles en France", usedGB: 42, limitGB: nil)]
        let item = #"{"phoneNumber":"0600000001","etatLigne":"Active","productId":"pack-A"}"#
        for rows in ["", item + "," + item, item.replacing("Active", with: "Pending"),
                     item.replacing("0600000001", with: "+33600000001")] {
            let result = await PortalClient.withPlanLimit(meters, line: "0600000001") { resource in
                guard case .orders = resource else {
                    XCTFail("No unique matching active product")
                    throw PortalError.invalidResponse
                }
                return Data(#"{"result":[{"items":[\#(rows)]}]}"#.utf8)
            }
            XCTAssertEqual(result, meters)
        }
        for plan in ["", "{}", #"{"tarifs":[]}"#, #"{"tarifs":[{"volumeMax":0}]}"#,
                     #"{"tarifs":[{"volumeMax":-2}]}"#, #"{"id":"pack-B","tarifs":[{"volumeMax":80}]}"#,
                     #"{"tarifs":[{"volumeMax":10},{"volumeMax":20}]}"#,
                     #"{"isAjustable":true,"tarifs":[{"volumeMax":80}]}"#] {
            let result = await PortalClient.withPlanLimit(meters, line: "0600000001") { resource in
                if case .orders = resource { return Data(#"{"result":[{"items":[\#(item)]}]}"#.utf8) }
                guard case .product("pack-A") = resource else { XCTFail(); throw PortalError.invalidResponse }
                if plan.isEmpty { throw PortalError.unavailable }
                return Data(plan.utf8)
            }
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
