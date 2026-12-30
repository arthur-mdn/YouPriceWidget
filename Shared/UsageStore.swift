import Foundation

struct UsageStore: Sendable {
    let vault: any UsageVault
    let api: any UsageAPI

    static let live = UsageStore(vault: KeychainVault.shared, api: PortalClient())

    static func cached(lineID: String?, fallbackLimitGB: Double?, zone: UsageZone = .app) -> WidgetSnapshot {
        live.load().viewing(lineID).widgetSnapshot(fallbackLimitGB: fallbackLimitGB, zone: zone)
    }

    static func refreshWidget(lineID: String?, fallbackLimitGB: Double?, zone: UsageZone = .app) async -> WidgetSnapshot {
        await live.refresh(automatic: true, lineID: lineID).widgetSnapshot(fallbackLimitGB: fallbackLimitGB, zone: zone)
    }

    func lineChoices() -> [LineChoice] {
        let state = load()
        return state.lines.compactMap { number in
            guard let record = state.records[UsageState.key(number)] else { return nil }
            return LineChoice(id: record.id, label: state.label(for: number))
        }
    }

    func load(now: Date = .now) -> UsageState {
        do {
            for _ in 0..<5 {
                guard var state = try vault.read() else { return UsageState(issue: .signedOut) }
                let expired = state.session?.expiresAt.map { $0 <= now } ?? false
                guard expired || state.needsMigration else { return state }
                if expired { state.expire() }
                state.needsMigration = false
                if try save(&state) { return state }
            }
            throw PortalError.storage
        } catch { return failure(error) }
    }

    func startDemo(now: Date = .now) -> UsageState {
        do {
            // Never replace a stored account, even if the welcome screen is stale.
            if let current = try vault.read() { return current }
            let state = UsageState.demo(at: now)
            try vault.replace(with: state)
            return state
        } catch { return failure(error) }
    }

    func connect(_ session: PortalSession, lineID: String? = nil) async -> UsageState {
        let previous = load()
        do {
            try vault.replace(with: previous.reconnecting(session))
            return await refresh(lineID: lineID)
        } catch { return failure(error) }
    }

    func disconnect() -> UsageState {
        do {
            try vault.clear()
            return UsageState(issue: .signedOut)
        } catch { return failure(error) }
    }

    func choose(line: String) async -> UsageState {
        let state = load()
        guard state.canBrowse, state.lines.contains(line) else { return state }
        let selected = change(state) { current in
            guard current.lines.contains(line) else { return }
            current.appLine = line
            current.accountIssue = nil
        }
        guard selected.line == line else { return selected }
        if selected.isDemo { return selected }
        return await refresh()
    }

    func choose(meterID: String, lineID: String? = nil) -> UsageState {
        let state = load().viewing(lineID)
        guard state.canBrowse, let line = state.line else { return state }
        let key = UsageState.key(line)
        return change(state) { current in
            guard var record = current.records[key], let meter = record.meters.first(where: { $0.id == meterID })
            else { return }
            record.meterID = meterID
            // The Internet row can disappear between two reports, e.g. at the start of the month.
            record.preferredZone = meter.isRoaming ? .europeDOM : (meter.isDomestic ? .france : nil)
            if record.issue == .selectMeter { record.issue = nil }
            current.records[key] = record
        }.viewing(lineID)
    }

    // A region can be selected before the first billable usage appears in the report.
    func choose(zone: UsageZone, lineID: String? = nil) -> UsageState {
        let state = load().viewing(lineID)
        guard state.canBrowse, let line = state.line else { return state }
        let key = UsageState.key(line)
        return change(state) { current in
            current.records[key]?.preferredZone = zone == .app ? nil : zone
        }.viewing(lineID)
    }

    func refresh(automatic: Bool = false, now: Date = .now, lineID: String? = nil) async -> UsageState {
        let state = load(now: now).viewing(lineID)
        if state.isDemo {
            guard state.line != nil else { return state }
            if automatic, let last = state.updatedAt, now.timeIntervalSince(last) < 900 { return state }
            return change(state) { current in
                guard let step = current.demoStep else { return }
                // One refresh advances both lines, even when several widgets request it.
                if automatic, current.demoStep != state.demoStep { return }
                current.simulate(step: step >= 28 ? 0 : step + 1, at: now)
            }.viewing(lineID)
        }
        guard let session = state.session else { return state }
        // Calls and SMS can refresh while the Internet zone is still undecided.
        if state.issue == .selectLine || (state.issue == .lineUnavailable && !state.lines.isEmpty) {
            return state
        }
        if let limit = state.rateLimitedAt, (0..<300).contains(now.timeIntervalSince(limit)) {
            return state
        }
        if automatic, let last = state.attemptedAt, (0..<900).contains(now.timeIntervalSince(last)) {
            return state
        }

        // Recheck membership before requesting a number. The ID from WidgetKit is never
        // used as a phone number and a missing line never falls back to another one.
        var target = state.line
        do {
            let active = try await api.activeLines(session: session)
            try Task.checkCancellation()
            let verified = change(state) { current in
                if let newer = current.discoveryAttempt, newer > now { return }
                current.applyLines(active)
                current.discoveryAttempt = now
            }.viewing(lineID)
            guard verified.session?.token == session.token, let number = verified.line,
                  let recordID = verified.record?.id, active.contains(number) else { return verified }
            target = number
            let report = try await api.report(line: number, session: session)
            guard !report.isEmpty else { throw PortalError.invalidResponse }
            let key = UsageState.key(number)
            return change(state) { current in
                guard var record = current.records[key], record.id == recordID,
                      (record.attemptedAt ?? .distantPast) <= now else { return }
                record.receive(report, at: now, preferDomestic: lineID != nil)
                record.attemptedAt = now
                current.records[key] = record
            }.viewing(lineID)
        } catch {
            if Task.isCancelled { return load().viewing(lineID) }
            let issue = error as? PortalError ?? .unavailable
            return change(state) { current in
                if issue == .expired { current.expire(); return }
                if issue == .rateLimited { current.rateLimitedAt = now }
                if let target {
                    let key = UsageState.key(target)
                    guard var record = current.records[key], (record.attemptedAt ?? .distantPast) <= now else { return }
                    record.attemptedAt = now
                    record.issue = issue
                    current.records[key] = record
                } else if current.lines.isEmpty {
                    current.accountIssue = issue
                    current.discoveryAttempt = now
                }
            }.viewing(lineID)
        }
    }

    // Concurrent widget requests can finish in either order. Merge only the affected
    // line into the latest revision, without reviving a signed-out or replaced session.
    private func change(_ expected: UsageState, apply: (inout UsageState) -> Void) -> UsageState {
        do {
            for _ in 0..<5 {
                guard var state = try vault.read() else { return UsageState(issue: .signedOut) }
                if expected.isDemo {
                    guard state.isDemo, let id = expected.record?.id,
                          state.viewing(id).line != nil else { return state }
                } else {
                    guard let session = expected.session, state.session?.token == session.token else { return state }
                }
                apply(&state)
                if try save(&state) { return state }
            }
            throw PortalError.storage
        } catch { return failure(error) }
    }

    private func save(_ state: inout UsageState) throws -> Bool {
        let previous = state.revision
        state.revision = UUID()
        return try vault.update(state, replacing: previous)
    }

    private func failure(_ error: Error) -> UsageState {
        UsageState(issue: error as? PortalError ?? .storage)
    }
}
