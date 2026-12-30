import SwiftUI
import XCTest
@testable import YouPriceWidget

private final class MemoryVault: UsageVault, @unchecked Sendable {
    private let lock = NSLock()
    private var state: UsageState?

    func read() -> UsageState? { lock.withLock { state } }
    func replace(with value: UsageState) { lock.withLock { state = value } }
    func clear() { lock.withLock { state = nil } }

    func update(_ value: UsageState, replacing revision: UUID) -> Bool {
        lock.withLock {
            guard state?.revision == revision else { return false }
            state = value
            return true
        }
    }
}

private struct StubAPI: UsageAPI {
    var lines: @Sendable (PortalSession) throws -> [String] = { _ in
        XCTFail("Unexpected request for lines")
        return []
    }
    var usage: @Sendable (String) throws -> UsageReport = { _ in
        XCTFail("Unexpected request for usage")
        return UsageReport(meters: [])
    }

    func activeLines(session: PortalSession) async throws -> [String] { try lines(session) }
    func report(line: String, session: PortalSession) async throws -> UsageReport { try usage(line) }
}

private let firstLine = "0600001234"
private let otherLine = "0700011234"
private let france = UsageMeter(id: "fr", title: "France", usedGB: 12, limitGB: 50)
private let europe = UsageMeter(id: "ue", title: "Europe", usedGB: 0.75, limitGB: 10)
private let texts = CommunicationMeter(used: 37, quota: .unlimited)
private let voice = CommunicationMeter(used: 3725, quota: .limited(7200))

final class UsageStoreTests: XCTestCase {
    private let vault = MemoryVault()
    private let now = Date(timeIntervalSinceReferenceDate: 0)

    private func store(_ api: StubAPI = StubAPI()) -> UsageStore {
        UsageStore(vault: vault, api: api)
    }

    private func seed(token: String = "fixture") throws {
        let session = try PortalSession(token: token)
        vault.replace(with: UsageState(session: session, lines: [firstLine], line: firstLine, meters: [france],
                                       meterID: france.id, updatedAt: now, attemptedAt: now))
    }

    @MainActor
    func testDashboardAdaptsToAvailableSpace() throws {
        let model = DashboardModel(store: store())

        // Les tailles proposées sont celles du contenu, après retrait des marges système.
        func check(_ width: CGFloat, _ height: CGFloat, name: String, scheme: ColorScheme = .light) {
            let size = CGSize(width: width, height: height)
            let content = DashboardContent(model: model, size: size)
                .background(Palette.canvas(scheme))
                .environment(\.colorScheme, scheme)
                .dynamicTypeSize(.large)
                .fixedSize(horizontal: false, vertical: true)
            let host = UIHostingController(rootView: content)
            host.safeAreaRegions = []
            let measured = host.sizeThatFits(in: size)
            XCTAssertEqual(measured.width, width, accuracy: 1, name)
            XCTAssertEqual(measured.height, height, accuracy: 1, name)
            host.view.frame = CGRect(origin: .zero, size: measured)
            host.view.layoutIfNeeded()
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let image = UIGraphicsImageRenderer(size: measured, format: format).image { _ in
                host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
            }
            let attachment = XCTAttachment(image: image)
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        check(382, 644, name: "Accueil-ferme")
        check(594, 432, name: "Accueil-paysage")
        check(867, 635, name: "Accueil-ouvert")
        check(390, 763, name: "Accueil-demo")
        model.format = .small
        check(382, 644, name: "Accueil-sombre", scheme: .dark)
        model.format = .lockScreen
        check(390, 763, name: "Accueil-verrouille")
        model.format = .medium
        model.startDemo()
        XCTAssertTrue(model.state.isDemo)
        check(390, 763, name: "Demo")
        check(360, 592, name: "Demo-compact")
        check(382, 644, name: "Demo-court", scheme: .dark)
        model.leaveDemo()
        XCTAssertEqual(model.state.issue, .signedOut)
        try seed()
        model.showDefaultLine()
        XCTAssertTrue(model.snapshot.hasReadings)
        check(867, 635, name: "Suivi-ouvert", scheme: .dark)
        check(382, 644, name: "Suivi-ferme")
        check(594, 432, name: "Suivi-ferme-paysage")
        check(360, 592, name: "Suivi-partage")
        check(640, 348, name: "Suivi-paysage")
    }

    @MainActor
    func testAboutLayout() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true }
        for scheme in [ColorScheme.light, .dark] {
            let host = UIHostingController(rootView: AboutView(model: DashboardModel(store: store())))
            window.overrideUserInterfaceStyle = scheme == .light ? .light : .dark
            window.rootViewController = host
            window.isHidden = false
            try await Task.sleep(for: .milliseconds(200))
            let renderer = UIGraphicsImageRendererFormat()
            renderer.scale = 1
            let image = UIGraphicsImageRenderer(size: window.bounds.size, format: renderer).image { _ in
                XCTAssertTrue(window.drawHierarchy(in: window.bounds, afterScreenUpdates: true))
            }
            let attachment = XCTAttachment(image: image)
            attachment.name = scheme == .light ? "About-light" : "About-dark"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }

    @MainActor
    func testWidgetGuideFormats() {
        for format in WidgetPreviewFormat.allCases {
            let size = CGSize(width: 375, height: 740)
            let guide = WidgetGuide(snapshot: .example, counter: .internet, format: .constant(format))
                .environment(\.colorScheme, format == .lockScreen ? .dark : .light)
                .frame(width: size.width, height: size.height)
            let host = UIHostingController(rootView: guide)
            host.safeAreaRegions = []
            host.view.frame = CGRect(origin: .zero, size: size)
            host.view.layoutIfNeeded()
            let renderer = UIGraphicsImageRendererFormat()
            renderer.scale = 1
            let image = UIGraphicsImageRenderer(size: size, format: renderer).image { _ in
                host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
            }
            let attachment = XCTAttachment(image: image)
            attachment.name = "Guide-\(format)"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }

    func testDemoWorksOfflineAcrossAppAndWidgets() async throws {
        let app = store()
        let demo = app.startDemo(now: now)
        XCTAssertNil(demo.session)
        XCTAssertTrue(demo.snapshot.isDemo)
        XCTAssertEqual(demo.snapshot.meter?.usedGB, 32.4)
        let widget = store() // Shares only the vault. StubAPI fails the test on any request.
        let lines = widget.lineChoices()
        XCTAssertEqual(lines.map(\.label), ["Démo 1", "Démo 2"])
        let pinned = try XCTUnwrap(lines.last?.id)
        let restored = try JSONDecoder().decode(UsageState.self, from: JSONEncoder().encode(demo))
        XCTAssertTrue(restored.isDemo)
        vault.replace(with: restored)
        let automatic = await widget.refresh(automatic: true, now: now, lineID: pinned)
        XCTAssertEqual(automatic.snapshot.meter?.usedGB, 0.675)
        let eu = automatic.widgetSnapshot(fallbackLimitGB: nil, zone: .europeDOM)
        XCTAssertEqual(eu.meter?.limitGB, 5)
        XCTAssertEqual(eu.sms?.used, 4)
        XCTAssertEqual(eu.calls?.used, 180)
        XCTAssertTrue(eu.actionURL(for: .all, zone: .europeDOM).absoluteString.contains(pinned))
        let chosen = await app.choose(line: "Démo 2")
        let meter = try XCTUnwrap(chosen.meters.first(where: { $0.isRoaming }))
        XCTAssertEqual(app.choose(meterID: meter.id).snapshot, chosen.widgetSnapshot(fallbackLimitGB: nil, zone: .europeDOM))
        let updated = await app.refresh(now: now.addingTimeInterval(1))
        XCTAssertNotEqual(updated.snapshot.meter, eu.meter)
        XCTAssertEqual(updated.snapshot.sms?.used, 5)
        XCTAssertEqual(updated.snapshot.calls?.used, 240)
        XCTAssertEqual(widget.load().snapshot, updated.snapshot)
        let later = await widget.refresh(automatic: true, now: now.addingTimeInterval(1800), lineID: pinned)
        XCTAssertEqual(later.snapshot.sms?.used, 6)
        XCTAssertEqual(later.snapshot.lineID, pinned)
        XCTAssertEqual(app.disconnect().issue, .signedOut)
        XCTAssertNil(widget.load().snapshot.meter)
        XCTAssertEqual(app.startDemo().viewing(pinned).issue, .lineUnavailable)
    }

    @MainActor
    func testDemoWidgetLinkUsesSharedStorageWithoutLogin() async throws {
        let service = "test.demo." + UUID().uuidString
        let group = KeychainVault.shared.accessGroup
        let appVault = KeychainVault(service: service, accessGroup: group)
        defer { try? appVault.clear() }
        let model = DashboardModel(store: UsageStore(vault: appVault, api: StubAPI()))
        let widget = UsageStore(vault: KeychainVault(service: service, accessGroup: group), api: StubAPI())
        model.startDemo()
        let id = try XCTUnwrap(widget.lineChoices().last?.id)
        let reading = await widget.refresh(automatic: true, lineID: id)
        model.sheet = .widgetGuide
        model.open(reading.snapshot.actionURL(for: .calls, zone: .europeDOM))
        for _ in 0..<100 where model.busy { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertFalse(model.busy)
        XCTAssertNil(model.sheet)
        XCTAssertEqual(model.preview, .calls)
        XCTAssertEqual(model.snapshot.lineID, id)
        XCTAssertEqual(model.snapshot.calls?.used, 240)
        XCTAssertEqual(widget.load().appLine, "Démo 1")
        model.leaveDemo()
        XCTAssertNil(try appVault.read())
        XCTAssertEqual(widget.load().issue, .signedOut)
    }

    func testDemoNeverReplacesAccountOrTransfersDemoPreferences() throws {
        try seed()
        XCTAssertEqual(store().startDemo().session?.token, "fixture")
        XCTAssertEqual(store().load().line, firstLine)
        let fresh = UsageState.demo(at: now).reconnecting(try PortalSession(token: "real"))
        XCTAssertFalse(fresh.isDemo)
        XCTAssertTrue(fresh.records.isEmpty)
        XCTAssertNil(fresh.pendingAppKey)
    }

    func testLinePickerGroupsDigitsAndPreservesThePrefix() {
        XCTAssertEqual(UsageState.formattedLine("0600001234"), "06 00 00 12 34")
        XCTAssertEqual(UsageState.formattedLine("+33700005678"), "+33 7 00 00 56 78")
        XCTAssertEqual(UsageState.formattedLine("0033600001234"), "0033 6 00 00 12 34")
    }

    func testMaskedLineLabelsAndWidgetPreview() {
        let masked = "•• •• •• 12 34"
        for line in [firstLine, "+33600001234"] {
            XCTAssertEqual(UsageState(lines: [line], line: line).snapshot.lineLabel, masked)
        }
        XCTAssertEqual(WidgetSnapshot.example.lineLabel, masked)
        let state = UsageState(lines: [firstLine, otherLine])
        XCTAssertNil(state.lineAlias(for: firstLine))
        XCTAssertNil(state.lineAlias(for: otherLine))
        XCTAssertEqual(state.label(for: firstLine), "•• •• 00 12 34")
        XCTAssertEqual(state.label(for: otherLine), "•• •• 01 12 34")
    }

    func testMultipleLinesAndMetersRequireExplicitSelections() async throws {
        let sut = store(StubAPI(lines: { _ in [firstLine, otherLine] }, usage: { line in
            XCTAssertEqual(line, otherLine)
            return UsageReport(meters: [france, europe])
        }))
        let connected = await sut.connect(try PortalSession(token: "fixture"))
        XCTAssertEqual(connected.issue, .selectLine)
        XCTAssertNil(connected.line)
        XCTAssertNotEqual(connected.label(for: firstLine), connected.label(for: otherLine))
        let ignored = await store().choose(line: "0600009999")
        XCTAssertNil(ignored.line)
        let chosen = await sut.choose(line: otherLine)
        XCTAssertEqual(chosen.issue, .selectMeter)
        XCTAssertEqual(chosen.meters, [france, europe])
        XCTAssertNil(chosen.snapshot.meter)
        XCTAssertNil(sut.choose(meterID: "unknown").selectedMeter)
        let selected = sut.choose(meterID: europe.id)
        XCTAssertNil(selected.issue)
        XCTAssertEqual(store().load().snapshot.meter, europe)
        let json = String(decoding: try JSONEncoder().encode(selected.snapshot), as: UTF8.self)
        for secret in [firstLine, otherLine, "fixture"] { XCTAssertFalse(json.contains(secret)) }
    }

    func testNoLinesThenOneLineAndOneMeterSelectsAutomatically() async throws {
        let empty = store(StubAPI(lines: { _ in [] }))
        let result = await empty.connect(try PortalSession(token: "fixture"))
        XCTAssertEqual(result.issue, .noLines)
        XCTAssertNil(result.snapshot.meter)
        let available = store(StubAPI(lines: { _ in [firstLine] }, usage: { _ in .init(meters: [france]) }))
        let state = await available.refresh()
        XCTAssertNil(state.issue)
        XCTAssertEqual(state.line, firstLine)
        XCTAssertEqual(state.selectedMeter, france)
    }

    func testLineDisappearingClearsReadingWithoutSwitchingToAnotherLine() async throws {
        try seed()
        let state = await store(StubAPI(lines: { _ in [otherLine] })).refresh()
        XCTAssertEqual(state.issue, .selectLine)
        XCTAssertEqual(state.lines, [otherLine])
        XCTAssertNil(state.line)
        XCTAssertNil(state.updatedAt)
        XCTAssertTrue(state.meters.isEmpty)
        XCTAssertNil(state.meterID)
    }

    func testFailedSwitchCannotShowFormerConsumptionOnNewLine() async throws {
        try seed()
        let sut = store(StubAPI(lines: { _ in [firstLine, otherLine] }, usage: { line in
            if line == otherLine { throw PortalError.offline }
            return UsageReport(meters: [france])
        }))
        let ready = await sut.refresh()
        XCTAssertEqual(ready.snapshot.meter, france)
        let changed = await sut.choose(line: otherLine)
        XCTAssertEqual(changed.issue, .offline)
        XCTAssertEqual(changed.line, otherLine)
        XCTAssertNil(changed.snapshot.meter)
        XCTAssertNil(changed.updatedAt)
        XCTAssertTrue(changed.meters.isEmpty)
    }

    func testMeterDisappearingRequiresNewChoiceAndDoesNotShowOldValue() async throws {
        try seed()
        let state = await store(StubAPI(lines: { _ in [firstLine] }, usage: { _ in .init(meters: [europe]) })).refresh()
        XCTAssertEqual(state.issue, .selectMeter)
        XCTAssertNil(state.snapshot.meter)
        XCTAssertEqual(store().choose(meterID: europe.id).snapshot.meter, europe)
    }

    func testCommunicationCountersRefreshIndependentlyOfInternetSelection() async throws {
        vault.replace(with: UsageState(session: try PortalSession(token: "fixture"), lines: [firstLine], line: firstLine))
        let initial = store(StubAPI(lines: { _ in [firstLine] }, usage: { _ in
            UsageReport(meters: [france, europe], sms: texts)
        }))
        let pending = await initial.refresh(now: now)
        XCTAssertEqual(pending.issue, .selectMeter)
        XCTAssertEqual(pending.snapshot.sms, texts)
        XCTAssertNil(pending.snapshot.meter)

        let next = store(StubAPI(lines: { _ in [firstLine] }, usage: { _ in
            UsageReport(meters: [france, europe], calls: voice)
        }))
        let updated = await next.refresh(automatic: true, now: now.addingTimeInterval(900))
        XCTAssertEqual(updated.issue, .selectMeter)
        XCTAssertNil(updated.snapshot.sms)
        XCTAssertEqual(updated.snapshot.calls, voice)
        let selected = next.choose(meterID: europe.id)
        XCTAssertEqual(selected.snapshot.meter, europe)
        XCTAssertNil(selected.snapshot.calls)
        XCTAssertEqual(selected.widgetSnapshot(fallbackLimitGB: nil, zone: .france).calls, voice)
        XCTAssertNil(selected.issue)
    }

    func testRoamingSelectionSurvivesAReportWithoutInternet() async throws {
        try seed()
        let both = store(StubAPI(lines: { _ in [firstLine] }, usage: { _ in
            UsageReport(meters: [france, europe], sms: texts, calls: voice)
        }))
        _ = await both.refresh(now: now)
        _ = both.choose(meterID: europe.id)
        let abroad = CommunicationMeter(used: 3, quota: .limited(20))
        let partial = store(StubAPI(lines: { _ in [firstLine] }, usage: { _ in
            UsageReport(meters: [], sms: texts, calls: voice, roaming: .init(sms: abroad))
        }))
        let state = await partial.refresh(now: now.addingTimeInterval(60))
        XCTAssertEqual(state.snapshot.sms, abroad)
        XCTAssertNil(state.snapshot.calls)
        XCTAssertEqual(state.widgetSnapshot(fallbackLimitGB: nil, zone: .france).calls, voice)
        let reconnected = await partial.connect(try PortalSession(token: "renewed"))
        XCTAssertEqual(reconnected.snapshot.sms, abroad)
        XCTAssertNil(reconnected.snapshot.meter)
    }

    func testFirstReportWithOnlyRoamingCallsShowsThem() async throws {
        let sut = store(StubAPI(lines: { _ in [firstLine] }, usage: { _ in
            UsageReport(meters: [], roaming: .init(calls: voice))
        }))
        let state = await sut.connect(try PortalSession(token: "fixture"))
        XCTAssertEqual(state.snapshot.calls, voice)
        XCTAssertNil(state.widgetSnapshot(fallbackLimitGB: nil, zone: .france).calls)
    }

    func testCommunicationOnlyReportClearsMissingValuesAndPreservesZonePreference() async throws {
        try seed()
        let sut = store(StubAPI(lines: { _ in [firstLine] }, usage: { _ in
            UsageReport(meters: [], sms: texts, calls: voice)
        }))
        let state = await sut.refresh(now: now)
        XCTAssertNil(state.issue)
        XCTAssertNil(state.snapshot.meter)
        XCTAssertEqual(state.snapshot.sms, texts)
        XCTAssertEqual(state.snapshot.calls, voice)
        let encoded = try JSONEncoder().encode(state)
        let decoded = try JSONDecoder().decode(UsageState.self, from: encoded)
        XCTAssertEqual(decoded.snapshot, state.snapshot)

        let failed = store(StubAPI(lines: { _ in throw PortalError.offline }))
        let stale = await failed.refresh(now: now.addingTimeInterval(60))
        XCTAssertEqual(stale.issue, .offline)
        XCTAssertEqual(stale.snapshot.updatedAt, now)
        XCTAssertEqual(stale.snapshot.sms, texts)
        XCTAssertEqual(stale.snapshot.calls, voice)

        let next = store(StubAPI(lines: { _ in [firstLine] }, usage: { _ in
            UsageReport(meters: [europe, france])
        }))
        let restored = await next.refresh(now: now.addingTimeInterval(120))
        XCTAssertNil(restored.issue)
        XCTAssertEqual(restored.snapshot.meter, france)
        XCTAssertNil(restored.snapshot.sms)
        XCTAssertNil(restored.snapshot.calls)
    }

    func testRefreshFailuresPreserveLastKnownReadingAndTimestamp() async throws {
        try seed()
        for error in [PortalError.offline, .unavailable, .invalidResponse, .expired] {
            let sut = store(StubAPI(lines: { _ in [firstLine] }, usage: { _ in
                if error == .invalidResponse { return UsageReport(meters: []) }
                throw error
            }))
            let state = await sut.refresh(now: now.addingTimeInterval(60))
            XCTAssertEqual(state.issue, error)
            XCTAssertEqual(state.snapshot.meter, france)
            XCTAssertEqual(state.updatedAt, now)
            XCTAssertEqual(state.session == nil, error == .expired)
            XCTAssertEqual(state.snapshot.actionURL.host, error == .expired ? "login" : "refresh")
        }
        let expired = await store().refresh()
        XCTAssertNil(expired.session)
        XCTAssertEqual(expired.issue, .expired)
    }

    func testLocalExpiryRevokesSessionWithoutCallingPortal() async throws {
        let payload = Data(#"{"exp":978307200}"#.utf8).base64EncodedString()
        try seed(token: "test.\(payload).test")
        let state = await store().refresh(now: now)
        XCTAssertEqual(state.issue, .expired)
        XCTAssertEqual(state.snapshot.meter, france)
        XCTAssertNil(vault.read()?.session)
    }

    func testSwitchAccountNeverRequestsFormerLineOrReusesItsReading() async throws {
        try seed()
        let sut = store(StubAPI(lines: { session in
            XCTAssertEqual(session.token, "new-account")
            return [otherLine, "0700005678"]
        }))
        let state = await sut.connect(try PortalSession(token: "new-account"))
        XCTAssertEqual(state.issue, .selectLine)
        XCTAssertNil(state.snapshot.lineLabel)
        XCTAssertNil(state.snapshot.meter)
        XCTAssertNil(state.meterID)
        XCTAssertFalse(state.lines.contains(firstLine))
    }

    func testFailingFirstRefreshHidesPreviousAccountUntilValidated() async throws {
        try seed()
        let sut = store(StubAPI(lines: { _ in throw PortalError.offline }))
        let state = await sut.connect(try PortalSession(token: "new-account"))
        XCTAssertEqual(state.issue, .offline)
        XCTAssertNil(state.snapshot.lineLabel)
        XCTAssertNil(state.snapshot.meter)
        XCTAssertTrue(state.lines.isEmpty)
        XCTAssertNil(vault.read()?.line)
    }

    func testReconnectRestoresSelectionWhenLineAndMeterAreStillAvailable() async throws {
        try seed()
        let sut = store(StubAPI(lines: { _ in [otherLine, firstLine] }, usage: { line in
            XCTAssertEqual(line, firstLine)
            return UsageReport(meters: [europe, france])
        }))
        let state = await sut.connect(try PortalSession(token: "new-session"))
        XCTAssertNil(state.issue)
        XCTAssertEqual(state.line, firstLine)
        XCTAssertEqual(state.selectedMeter, france)
    }

    func testAutomaticRefreshWaitsFifteenMinutesAndManualRefreshCanRunEarlier() async throws {
        try seed()
        let cache = await store().refresh(automatic: true, now: now.addingTimeInterval(899))
        XCTAssertEqual(cache.updatedAt, now)
        let sut = store(StubAPI(lines: { _ in [firstLine] }, usage: { _ in .init(meters: [france]) }))
        let next = await sut.refresh(automatic: true, now: now.addingTimeInterval(900))
        XCTAssertEqual(next.updatedAt, now.addingTimeInterval(900))
        let forced = await sut.refresh(now: now.addingTimeInterval(910))
        XCTAssertEqual(forced.updatedAt, now.addingTimeInterval(910))
    }

    func testRateLimitAlsoBlocksManualRetryForFiveMinutes() async throws {
        try seed()
        let sut = store(StubAPI(lines: { _ in throw PortalError.rateLimited }))
        let limited = await sut.refresh(now: now)
        XCTAssertEqual(limited.issue, .rateLimited)
        let skipped = await store().refresh(now: now.addingTimeInterval(299))
        XCTAssertEqual(skipped.attemptedAt, now)
        let retry = await sut.refresh(now: now.addingTimeInterval(300))
        XCTAssertEqual(retry.attemptedAt, now.addingTimeInterval(300))
    }

    func testReselectingLineCannotBypassRateLimit() async throws {
        try seed()
        let sut = store(StubAPI(lines: { _ in throw PortalError.rateLimited }))
        let limited = await sut.refresh()
        let skipped = await store().choose(line: firstLine)
        XCTAssertEqual(skipped.issue, .rateLimited)
        XCTAssertEqual(skipped.attemptedAt, limited.attemptedAt)
    }

    func testDisconnectDuringFetchDiscardsLateResponse() async throws {
        try seed()
        let local = store()
        let sut = store(StubAPI(lines: { _ in [firstLine] }, usage: { _ in
            XCTAssertEqual(local.disconnect().issue, .signedOut)
            return UsageReport(meters: [france])
        }))
        let result = await sut.refresh()
        XCTAssertEqual(result.issue, .signedOut)
        XCTAssertNil(vault.read())
        XCTAssertEqual(local.load().snapshot, .signedOut)
    }

    func testLogoutDuringLineRefreshStopsNextRequest() async throws {
        try seed()
        let local = store()
        let sut = store(StubAPI(lines: { _ in
            _ = local.disconnect()
            return [firstLine]
        }))
        let result = await sut.refresh()
        XCTAssertEqual(result.issue, .signedOut)
        XCTAssertNil(vault.read())
    }

    @MainActor
    func testAppLoginDefaultsToInternetUsageAndWidgetLoginKeepsItsCounter() async throws {
        let sut = store(StubAPI(lines: { _ in [firstLine] }, usage: { _ in
            UsageReport(meters: [france], sms: texts, calls: voice)
        }))
        let model = DashboardModel(store: sut)
        XCTAssertEqual(model.preview, .internet)
        model.preview = .all
        model.action()
        XCTAssertEqual(model.sheet, .login)
        model.connected(try PortalSession(token: "fixture"))
        for _ in 0..<100 where model.busy { try await Task.sleep(for: .milliseconds(5)) }
        XCTAssertEqual(model.preview, .internet)
        XCTAssertEqual(model.snapshot.meter, france)
        XCTAssertEqual(ConsoCard(snapshot: model.snapshot, date: now, compact: false).gaugeMode, .used)

        var expired = sut.load()
        expired.expire()
        vault.replace(with: expired)
        model.open(expired.snapshot.actionURL(for: .sms))
        XCTAssertEqual(model.sheet, .login)
        model.connected(try PortalSession(token: "renewed"))
        for _ in 0..<100 where model.busy { try await Task.sleep(for: .milliseconds(5)) }
        XCTAssertEqual(model.preview, .sms)
        XCTAssertEqual(model.snapshot.sms, texts)
    }

    @MainActor
    func testWidgetOpensLoginEvenWhenItStillShowsAnOldReading() throws {
        try seed()
        var expired = try XCTUnwrap(vault.read())
        expired.expire()
        vault.replace(with: expired)
        let model = DashboardModel(store: store())
        model.open(try XCTUnwrap(URL(string: "maconso-yp://refresh")))
        XCTAssertEqual(model.sheet, .login)
        XCTAssertEqual(model.state.selectedMeter, france)
        model.sheet = nil
        model.open(expired.snapshot.actionURL)
        XCTAssertEqual(model.sheet, .login)
    }

    @MainActor
    func testWidgetOffersPendingSelectionAndIgnoresUnrecognizedURLs() throws {
        let selection = UsageState(session: try PortalSession(token: "fixture"),
                                   lines: [firstLine, otherLine], issue: .selectLine)
        vault.replace(with: selection)
        let model = DashboardModel(store: store())
        model.open(try XCTUnwrap(URL(string: "maconso-yp://login?other=true")))
        XCTAssertNil(model.sheet)
        model.open(selection.snapshot.actionURL)
        XCTAssertEqual(model.sheet, .lines)
    }

    func testConflictingSixDigitSuffixesDoNotRevealMoreDigits() {
        let state = UsageState(lines: ["0600001234", "0700001234"])
        XCTAssertEqual(state.lineAlias(for: "0600001234"), "Ligne 1")
        XCTAssertEqual(state.lineAlias(for: "0700001234"), "Ligne 2")
        XCTAssertEqual(state.label(for: "0600001234"), "Ligne 1")
        XCTAssertEqual(state.label(for: "0700001234"), "Ligne 2")
    }

    func testQuotaResetUsesParisCalendarAcrossYearAndDaylightSavingChanges() throws {
        let iso = ISO8601DateFormatter()
        for (now, next) in [
            ("2026-12-31T22:59:59Z", "2026-12-31T23:00:00Z"),
            ("2026-12-31T23:00:00Z", "2027-01-31T23:00:00Z"),
            ("2026-03-01T00:00:00Z", "2026-03-31T22:00:00Z"),
            ("2026-10-01T00:00:00Z", "2026-10-31T23:00:00Z")
        ] {
            let date = try XCTUnwrap(iso.date(from: now))
            XCTAssertEqual(WidgetSnapshot.nextQuotaReset(after: date), iso.date(from: next))
        }
    }

    func testReadingExpiresAtSixHoursOrStartOfMonthInParis() throws {
        try seed()
        var snapshot = store().load().snapshot
        XCTAssertFalse(snapshot.isStale(at: now.addingTimeInterval(6 * 3600 - 1)))
        XCTAssertTrue(snapshot.isStale(at: now.addingTimeInterval(6 * 3600)))
        let midnight = try XCTUnwrap(ISO8601DateFormatter().date(from: "2025-01-31T23:00:00Z"))
        snapshot.updatedAt = midnight.addingTimeInterval(-1)
        XCTAssertTrue(snapshot.isStale(at: midnight))
        XCTAssertTrue(WidgetSnapshot.signedOut.isStale(at: now))
    }

    private func seedWidgets() throws -> (first: String, second: String) {
        vault.replace(with: UsageState(session: try PortalSession(token: "fixture"),
                                       lines: [firstLine, otherLine], line: firstLine))
        let choices = store().lineChoices()
        let first = try XCTUnwrap(choices.first?.id)
        let second = try XCTUnwrap(choices.last?.id)
        XCTAssertNotEqual(first, second)
        return (first, second)
    }

    func testParallelWidgetRefreshesMergeReadingsAndKeepIndependentCaches() async throws {
        let ids = try seedWidgets()
        let sut = store(StubAPI(lines: { _ in [firstLine, otherLine] }, usage: { line in
            line == firstLine ? UsageReport(meters: [france], sms: texts)
                : UsageReport(meters: [europe], roaming: .init(calls: voice))
        }))
        let start = now
        async let first = sut.refresh(automatic: true, now: start, lineID: ids.first)
        async let second = sut.refresh(automatic: true, now: start.addingTimeInterval(60), lineID: ids.second)
        let results = await (first, second)
        XCTAssertEqual(results.0.selectedMeter, france)
        XCTAssertEqual(results.1.selectedMeter, europe)
        let saved = sut.load()
        XCTAssertEqual(saved.line, firstLine)
        XCTAssertEqual(saved.viewing(ids.first).selectedMeter, france)
        XCTAssertEqual(saved.viewing(ids.second).selectedMeter, europe)
        XCTAssertEqual(saved.viewing(ids.first).snapshot.sms, texts)
        XCTAssertNil(saved.viewing(ids.first).snapshot.calls)
        XCTAssertEqual(saved.viewing(ids.second).snapshot.calls, voice)
        XCTAssertNil(saved.viewing(ids.second).snapshot.sms)

        let next = start.addingTimeInterval(900)
        let fresh = await sut.refresh(automatic: true, now: next, lineID: ids.first)
        let cached = await store().refresh(automatic: true, now: next, lineID: ids.second)
        XCTAssertEqual(fresh.updatedAt, next)
        XCTAssertEqual(cached.updatedAt, start.addingTimeInterval(60))
        XCTAssertEqual(cached.selectedMeter, europe)
    }

    func testWidgetMeterPreferencesAndIdentifiersSurviveReorderedInternationalNumbers() async throws {
        let ids = try seedWidgets()
        let sut = store(StubAPI(lines: { _ in [firstLine, otherLine] }, usage: { _ in .init(meters: [europe, france]) }))
        for id in [ids.first, ids.second] {
            let pinned = await sut.refresh(lineID: id)
            XCTAssertEqual(pinned.selectedMeter, france)
        }
        let changed = sut.choose(meterID: europe.id, lineID: ids.second)
        XCTAssertEqual(changed.selectedMeter, europe)
        XCTAssertEqual(sut.load().selectedMeter, france)
        let renewed = store(StubAPI(lines: { _ in ["+33700011234", "+33600001234"] }, usage: { line in
            XCTAssertEqual(line, "+33700011234")
            return UsageReport(meters: [france, europe])
        }))
        let restored = await renewed.connect(try PortalSession(token: "new-session"), lineID: ids.second)
        XCTAssertEqual(renewed.lineChoices().map(\.id), [ids.second, ids.first])
        XCTAssertEqual(restored.selectedMeter, europe)
        XCTAssertEqual(renewed.load().meterID, france.id)
        XCTAssertNil(renewed.load().selectedMeter)
    }

    func testUnavailableWidgetNeverUsesTheDefaultLine() async throws {
        let ids = try seedWidgets()
        let sut = store(StubAPI(lines: { _ in [firstLine] }))
        let removed = await sut.refresh(lineID: ids.second)
        XCTAssertEqual(removed.issue, .lineUnavailable)
        XCTAssertNil(removed.line)
        XCTAssertNil(removed.snapshot.meter)
        XCTAssertEqual(sut.load().line, firstLine)
        XCTAssertEqual(sut.lineChoices().map(\.id), [ids.first])
    }

    func testReconnectionKeepsPinsAfterTransientFailureButHidesTheOldAccount() async throws {
        let ids = try seedWidgets()
        let disconnected = store(StubAPI(lines: { _ in throw PortalError.offline }))
        let failed = await disconnected.connect(try PortalSession(token: "new-session"), lineID: ids.second)
        XCTAssertEqual(failed.issue, .offline)
        XCTAssertNil(failed.line)
        XCTAssertNil(failed.snapshot.lineLabel)
        XCTAssertTrue(disconnected.lineChoices().isEmpty)
        let restored = store(StubAPI(lines: { _ in [otherLine, firstLine] }, usage: { line in
            XCTAssertEqual(line, otherLine)
            return UsageReport(meters: [europe])
        }))
        let widget = await restored.refresh(lineID: ids.second)
        XCTAssertEqual(widget.line, otherLine)
        XCTAssertEqual(restored.lineChoices().map(\.id), [ids.second, ids.first])
        XCTAssertEqual(restored.load().line, firstLine)
    }

    @MainActor
    func testOpeningACommunicationWidgetSelectsItsPreviewWithoutForcingAZone() async throws {
        let ids = try seedWidgets()
        let sut = store(StubAPI(lines: { _ in [firstLine, otherLine] }, usage: { _ in
            UsageReport(meters: [france, europe], sms: texts, calls: voice)
        }))
        let pending = await sut.refresh()
        XCTAssertEqual(pending.issue, .selectMeter)
        let model = DashboardModel(store: sut)
        for invalid in ["counter=bad", "counter=sms&counter=calls", "counter=sms&line=123"] {
            model.open(try XCTUnwrap(URL(string: "maconso-yp://refresh?" + invalid)))
            XCTAssertFalse(model.busy)
            XCTAssertEqual(model.preview, .internet)
        }
        let link = pending.viewing(ids.first).snapshot.actionURL(for: .calls)
        XCTAssertFalse(link.absoluteString.contains(firstLine))
        model.open(link)
        for _ in 0..<100 where model.busy { try await Task.sleep(for: .milliseconds(5)) }
        XCTAssertEqual(model.preview, .calls)
        XCTAssertNil(model.sheet)
        XCTAssertNil(model.snapshot.issue)
        XCTAssertEqual(model.snapshot.calls, voice)
        XCTAssertEqual(sut.load().issue, .selectMeter)
    }

    @MainActor
    func testTapOpensPinnedLineWithoutMovingDefaultWidget() async throws {
        let ids = try seedWidgets()
        let sut = store(StubAPI(lines: { _ in [firstLine, otherLine] }, usage: { line in
            XCTAssertEqual(line, otherLine)
            return UsageReport(meters: [europe])
        }))
        let model = DashboardModel(store: sut)
        model.open(sut.load().viewing(ids.second).snapshot.actionURL)
        for _ in 0..<100 where model.busy { try await Task.sleep(for: .milliseconds(5)) }
        XCTAssertEqual(model.state.selectedMeter, europe)
        XCTAssertEqual(model.state.line, otherLine)
        XCTAssertEqual(sut.load().line, firstLine)
        XCTAssertNil(sut.load().selectedMeter)
    }

    func testWidgetURLsUseOnlyLocalUUIDsEvenWhenLoginIsRequired() throws {
        let ids = try seedWidgets()
        var state = store().load().viewing(ids.second)
        let uuid = try XCTUnwrap(UUID(uuidString: ids.second))
        XCTAssertEqual(state.snapshot.actionURL.absoluteString, "maconso-yp://refresh?line=\(uuid.uuidString)")
        state.expire()
        XCTAssertEqual(state.snapshot.actionURL.absoluteString, "maconso-yp://login?line=\(uuid.uuidString)")
        XCTAssertNil(state.viewing(otherLine).snapshot.actionURL.query)
    }

    func testWidgetZoneOverridesAreIndependentOfAppChoiceAcrossReconnection() async throws {
        try seed()
        let abroad = RoamingUsage(limitGB: 10, sms: .init(used: 0, quota: .limited(50)),
                                  calls: .init(used: 90, quota: .unlimited))
        let sut = store(StubAPI(lines: { _ in [firstLine] }, usage: { _ in
            UsageReport(meters: [france, europe], sms: texts, calls: voice, roaming: abroad)
        }))
        let initial = await sut.refresh(now: now)
        let regional = initial.widgetSnapshot(fallbackLimitGB: nil, zone: .europeDOM)
        XCTAssertEqual(regional.meter, europe)
        XCTAssertEqual(regional.sms, abroad.sms)
        XCTAssertEqual(regional.calls, abroad.calls)
        XCTAssertEqual(sut.load().snapshot.meter, france)

        let choice = sut.choose(zone: .europeDOM)
        XCTAssertEqual(choice.widgetSnapshot(fallbackLimitGB: nil, zone: .app), regional)
        let encoded = try JSONEncoder().encode(choice)
        let restored = try JSONDecoder().decode(UsageState.self, from: encoded)
        XCTAssertEqual(restored.snapshot, regional)
        let reconnected = await sut.connect(try PortalSession(token: "new-session"))
        let domestic = reconnected.widgetSnapshot(fallbackLimitGB: nil, zone: .france)
        XCTAssertEqual(domestic.meter, france)
        XCTAssertEqual(domestic.sms, texts)
        XCTAssertEqual(domestic.calls, voice)
        XCTAssertNil(domestic.roaming)
        XCTAssertEqual(sut.load().snapshot.meter, europe)
        XCTAssertEqual(sut.choose(meterID: france.id).snapshot, domestic)
    }

    func testMissingRoamingReadingsKeepOnlyCurrentQuotasAndNeverBorrowDomesticUsage() async throws {
        try seed()
        let data = UsageMeter(id: "ue", title: "Europe", usedGB: 1.5, limitGB: nil)
        let sut = store(StubAPI(lines: { _ in [firstLine] }, usage: { _ in
            UsageReport(meters: [france, data], sms: texts, calls: voice,
                        roaming: .init(sms: .init(used: 0, quota: .unlimited),
                                       calls: .init(used: 60, quota: .limited(3600))))
        }))
        _ = sut.choose(zone: .europeDOM)
        let full = await sut.refresh(now: now)
        let widget = full.widgetSnapshot(fallbackLimitGB: 100, zone: .europeDOM)
        XCTAssertEqual(widget.meter, data)
        XCTAssertEqual(widget.sms?.used, 0)
        XCTAssertEqual(widget.calls?.quota, .limited(3600))

        let quotas = RoamingUsage(limitGB: 18, smsQuota: .limited(100), callsQuota: .unlimited)
        let partial = store(StubAPI(lines: { _ in [firstLine] }, usage: { _ in
            UsageReport(meters: [france], sms: texts, calls: voice, roaming: quotas)
        }))
        let updated = await partial.refresh(now: now.addingTimeInterval(60))
        XCTAssertEqual(updated.snapshot.roaming, quotas)
        XCTAssertTrue(updated.snapshot.hasReadings)
        XCTAssertNil(updated.snapshot.meter)
        XCTAssertNil(updated.snapshot.sms)
        XCTAssertNil(updated.snapshot.calls)

        let domesticOnly = store(StubAPI(lines: { _ in [firstLine] }, usage: { _ in
            UsageReport(meters: [france], sms: texts, calls: voice)
        }))
        let missing = await domesticOnly.refresh(now: now.addingTimeInterval(120))
        XCTAssertEqual(missing.snapshot.roaming, RoamingUsage())
        XCTAssertNil(missing.snapshot.meter)
        XCTAssertNil(missing.snapshot.sms)
        XCTAssertNil(missing.snapshot.calls)
        XCTAssertEqual(missing.widgetSnapshot(fallbackLimitGB: nil, zone: .france).calls, voice)
    }

    @MainActor
    func testWidgetDeepLinkOpensTemporaryZoneAndCounterOnPinnedLine() async throws {
        let ids = try seedWidgets()
        let calls = CommunicationMeter(used: 45, quota: .limited(600))
        let sut = store(StubAPI(lines: { _ in [firstLine, otherLine] }, usage: { _ in
            UsageReport(meters: [france, europe], calls: voice, roaming: .init(calls: calls))
        }))
        let pinned = sut.choose(zone: .france, lineID: ids.second)
        let model = DashboardModel(store: sut)
        for invalid in ["zone=invalid", "zone=france&zone=europeDOM"] {
            model.open(try XCTUnwrap(URL(string: "maconso-yp://refresh?" + invalid)))
            XCTAssertFalse(model.busy)
            XCTAssertEqual(model.widgetZone, .app)
        }
        XCTAssertEqual(pinned.snapshot.actionURL(for: .internet, zone: .app), pinned.snapshot.actionURL)
        model.open(pinned.snapshot.actionURL(for: .calls, zone: .europeDOM))
        for _ in 0..<100 where model.busy { try await Task.sleep(for: .milliseconds(5)) }
        XCTAssertNil(model.sheet)
        XCTAssertEqual(model.state.line, otherLine)
        XCTAssertEqual(model.preview, .calls)
        XCTAssertEqual(model.widgetZone, .europeDOM)
        XCTAssertEqual(model.snapshot.calls, calls)
        XCTAssertEqual(sut.load().viewing(ids.second).record?.preferredZone, .france)
        XCTAssertEqual(sut.load().viewing(ids.second).snapshot.calls, voice)
        model.showDefaultLine()
        XCTAssertEqual(model.widgetZone, .app)
        XCTAssertEqual(model.state.line, firstLine)
    }

    func testManualLimitIsOnlyAWidgetFallbackAndNeverChangesStoredData() async throws {
        let ids = try seedWidgets()
        let missing = UsageMeter(id: "fr", title: "France", usedGB: 37.9, limitGB: nil)
        let sut = store(StubAPI(lines: { _ in [firstLine, otherLine] }, usage: { line in
            UsageReport(meters: [line == firstLine ? missing : france], sms: texts, calls: voice)
        }))
        let first = await sut.refresh(lineID: ids.first)
        let second = await sut.refresh(lineID: ids.second)
        XCTAssertEqual(first.widgetSnapshot(fallbackLimitGB: 100).meter?.limitGB, 100)
        XCTAssertEqual(first.widgetSnapshot(fallbackLimitGB: 80).meter?.limitGB, 80)
        XCTAssertEqual(first.widgetSnapshot(fallbackLimitGB: 80).sms, texts)
        XCTAssertEqual(first.widgetSnapshot(fallbackLimitGB: 80).calls, voice)
        XCTAssertEqual(second.widgetSnapshot(fallbackLimitGB: 100).meter, france)
        for invalid in [0.0, -1, .infinity, .nan] {
            XCTAssertNil(first.widgetSnapshot(fallbackLimitGB: invalid).meter?.limitGB)
        }
        XCTAssertEqual(sut.load().viewing(ids.first).selectedMeter, missing)
        XCTAssertEqual(sut.load().viewing(ids.second).selectedMeter, france)
    }

    func testLegacyJSONMigratesOnceAndPersistsIdentifiersWithoutWidgetContext() throws {
        let json = Data(#"""
        {"revision":"1B398E51-AA30-4FBB-8CB2-37A609EB22A6","session":{"token":"fixture"},
         "lines":["0600001234","0700011234"],"line":"0600001234","meterID":"fr",
         "meters":[{"id":"fr","title":"France","usedGB":12,"limitGB":50}],
         "updatedAt":0,"attemptedAt":60,"issue":"offline"}
        """#.utf8)
        let legacy = try JSONDecoder().decode(UsageState.self, from: json)
        XCTAssertTrue(legacy.needsMigration)
        vault.replace(with: legacy)
        let migrated = store().load()
        XCTAssertFalse(migrated.needsMigration)
        XCTAssertNotEqual(migrated.revision, legacy.revision)
        XCTAssertEqual(store().load().revision, migrated.revision)
        XCTAssertEqual(migrated.selectedMeter, france)
        XCTAssertEqual(migrated.issue, .offline)
        XCTAssertEqual(migrated.updatedAt, now)
        XCTAssertEqual(migrated.attemptedAt, now.addingTimeInterval(60))
        let id = try XCTUnwrap(store().lineChoices().last?.id)
        let encoded = try JSONEncoder().encode(migrated.viewing(id))
        let decoded = try JSONDecoder().decode(UsageState.self, from: encoded)
        XCTAssertFalse(decoded.needsMigration)
        XCTAssertNil(decoded.snapshot.sms)
        XCTAssertNil(decoded.snapshot.calls)
        XCTAssertEqual(decoded.line, firstLine)
        XCTAssertEqual(decoded.viewing(id).line, otherLine)
        XCTAssertNil(decoded.viewing(id).selectedMeter)
    }
}
