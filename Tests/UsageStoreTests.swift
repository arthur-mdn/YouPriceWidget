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
    var usage: @Sendable (String) throws -> [UsageMeter] = { _ in
        XCTFail("Unexpected request for usage")
        return []
    }

    func activeLines(session: PortalSession) async throws -> [String] { try lines(session) }
    func meters(line: String, session: PortalSession) async throws -> [UsageMeter] { try usage(line) }
}

private let firstLine = "0600001234"
private let otherLine = "0700011234"
private let france = UsageMeter(id: "fr", title: "France", usedGB: 12, limitGB: 50)
private let europe = UsageMeter(id: "ue", title: "Europe", usedGB: 0.75, limitGB: 10)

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
            return [france, europe]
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
        let available = store(StubAPI(lines: { _ in [firstLine] }, usage: { _ in [france] }))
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
            return [france]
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
        let state = await store(StubAPI(lines: { _ in [firstLine] }, usage: { _ in [europe] })).refresh()
        XCTAssertEqual(state.issue, .selectMeter)
        XCTAssertNil(state.snapshot.meter)
        XCTAssertEqual(store().choose(meterID: europe.id).snapshot.meter, europe)
    }

    func testRefreshFailuresPreserveLastKnownReadingAndTimestamp() async throws {
        try seed()
        for error in [PortalError.offline, .unavailable, .invalidResponse, .expired] {
            let sut = store(StubAPI(lines: { _ in [firstLine] }, usage: { _ in
                if error == .invalidResponse { return [] }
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
            return [europe, france]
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
        let sut = store(StubAPI(lines: { _ in [firstLine] }, usage: { _ in [france] }))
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
            return [france]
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
            [line == firstLine ? france : europe]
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

        let next = start.addingTimeInterval(900)
        let fresh = await sut.refresh(automatic: true, now: next, lineID: ids.first)
        let cached = await store().refresh(automatic: true, now: next, lineID: ids.second)
        XCTAssertEqual(fresh.updatedAt, next)
        XCTAssertEqual(cached.updatedAt, start.addingTimeInterval(60))
        XCTAssertEqual(cached.selectedMeter, europe)
    }

    func testWidgetMeterPreferencesAndIdentifiersSurviveReorderedInternationalNumbers() async throws {
        let ids = try seedWidgets()
        let sut = store(StubAPI(lines: { _ in [firstLine, otherLine] }, usage: { _ in [europe, france] }))
        for id in [ids.first, ids.second] {
            let pinned = await sut.refresh(lineID: id)
            XCTAssertEqual(pinned.selectedMeter, france)
        }
        let changed = sut.choose(meterID: europe.id, lineID: ids.second)
        XCTAssertEqual(changed.selectedMeter, europe)
        XCTAssertEqual(sut.load().selectedMeter, france)
        let renewed = store(StubAPI(lines: { _ in ["+33700011234", "+33600001234"] }, usage: { line in
            XCTAssertEqual(line, "+33700011234")
            return [france, europe]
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
            return [europe]
        }))
        let widget = await restored.refresh(lineID: ids.second)
        XCTAssertEqual(widget.line, otherLine)
        XCTAssertEqual(restored.lineChoices().map(\.id), [ids.second, ids.first])
        XCTAssertEqual(restored.load().line, firstLine)
    }

    @MainActor
    func testTapOpensPinnedLineWithoutMovingDefaultWidget() async throws {
        let ids = try seedWidgets()
        let sut = store(StubAPI(lines: { _ in [firstLine, otherLine] }, usage: { line in
            XCTAssertEqual(line, otherLine)
            return [europe]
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

    func testManualLimitIsOnlyAWidgetFallbackAndNeverChangesStoredData() async throws {
        let ids = try seedWidgets()
        let missing = UsageMeter(id: "fr", title: "France", usedGB: 37.9, limitGB: nil)
        let sut = store(StubAPI(lines: { _ in [firstLine, otherLine] }, usage: { line in
            [line == firstLine ? missing : france]
        }))
        let first = await sut.refresh(lineID: ids.first)
        let second = await sut.refresh(lineID: ids.second)
        XCTAssertEqual(first.widgetSnapshot(fallbackLimitGB: 100).meter?.limitGB, 100)
        XCTAssertEqual(first.widgetSnapshot(fallbackLimitGB: 80).meter?.limitGB, 80)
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
        XCTAssertEqual(decoded.line, firstLine)
        XCTAssertEqual(decoded.viewing(id).line, otherLine)
        XCTAssertNil(decoded.viewing(id).selectedMeter)
    }
}
