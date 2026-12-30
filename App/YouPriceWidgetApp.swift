import SwiftUI
import WidgetKit

@main
struct YouPriceWidgetApp: App {
    var body: some Scene {
        WindowGroup {
            Dashboard()
        }
    }
}

@MainActor
final class DashboardModel: ObservableObject {
    enum Sheet: String, Identifiable {
        case about, login, lines, meters, widgetGuide
        var id: String { rawValue }
    }

    @Published var sheet: Sheet?
    @Published var format = WidgetPreviewFormat.medium
    @Published var preview: WidgetCounter = .internet
    @Published private(set) var widgetZone: UsageZone = .app
    @Published private(set) var state = UsageState(issue: .signedOut)
    @Published private(set) var busy = false
    private var widgetTap = false
    private var pendingURL: URL?
    private let store: UsageStore
    let loginProfile: LoginProfile
    var snapshot: WidgetSnapshot {
        state.widgetSnapshot(fallbackLimitGB: nil, zone: widgetZone).forCounter(preview)
    }

    init(store: UsageStore = .live, loginProfile: LoginProfile = .youPrice) {
        self.store = store
        self.loginProfile = loginProfile
    }

    func activated() {
        guard !busy, sheet == nil else { return }
        #if DEBUG
        if NSClassFromString("XCTestCase") != nil { return }
        #endif
        let lineID = state.displayedID
        state = store.load().viewing(lineID)
        if state.canBrowse { run { await self.store.refresh(automatic: true, lineID: lineID) } }
    }

    func checkExpiry() async {
        guard let expiry = state.session?.expiresAt else { return }
        do {
            while expiry > .now {
                try await Task.sleep(for: .seconds(min(86_400, max(0, expiry.timeIntervalSinceNow))))
            }
        } catch { return }
        if !busy {
            if sheet == .lines || sheet == .meters { sheet = nil }
            publish(store.load().viewing(state.displayedID))
        }
    }

    func open(_ url: URL) {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme == "maconso-yp", ["login", "refresh"].contains(components.host),
              components.path.isEmpty, components.port == nil, components.user == nil,
              components.password == nil, components.fragment == nil else { return }
        var lineID: String?
        var counter: WidgetCounter?
        var zone: UsageZone?
        for item in components.queryItems ?? [] {
            guard let value = item.value else { return }
            switch item.name {
            case "line" where lineID == nil:
                guard let id = UUID(uuidString: value) else { return }
                lineID = id.uuidString
            case "counter" where counter == nil:
                guard let choice = WidgetCounter(rawValue: value) else { return }
                counter = choice
            case "zone" where zone == nil:
                guard let choice = UsageZone(rawValue: value) else { return }
                zone = choice
            default: return
            }
        }
        // A foreground refresh may already be running when iOS delivers a widget deep link.
        if busy { pendingURL = url; return }
        if sheet == .widgetGuide { sheet = nil }
        widgetTap = true
        preview = counter ?? .internet
        widgetZone = zone ?? .app
        state = store.load().viewing(lineID)
        if state.issue?.needsLogin == true || state.issue == .selectLine || snapshot.issue == .selectMeter {
            followUp()
        } else {
            run { await self.store.refresh(lineID: lineID) }
        }
    }

    func action() {
        guard !busy else { return }
        if state.issue?.needsLogin == true {
            // Une connexion lancée depuis un widget conserve son compteur via followUp().
            preview = .internet
            sheet = .login
        } else if state.issue == .selectLine { sheet = .lines }
        else if snapshot.issue == .selectMeter { sheet = .meters }
        else if state.issue == .lineUnavailable { showDefaultLine() }
        else { run { await self.store.refresh(lineID: self.state.displayedID) } }
    }

    func showDefaultLine() {
        widgetZone = .app
        state = store.load()
        activated()
    }

    func connected(_ session: PortalSession) {
        sheet = nil
        run { await self.store.connect(session, lineID: self.state.displayedID) }
    }

    func choose(line: String) {
        sheet = nil
        widgetZone = .app
        run { await self.store.choose(line: line) }
    }

    func choose(meter: UsageMeter) {
        sheet = nil
        widgetZone = .app
        publish(store.choose(meterID: meter.id, lineID: state.record?.id).viewing(state.displayedID))
    }

    func choose(zone: UsageZone) {
        sheet = nil
        widgetZone = .app
        publish(store.choose(zone: zone, lineID: state.record?.id).viewing(state.displayedID))
    }

    func startDemo() {
        guard !busy, state.issue == .signedOut else { return }
        preview = .internet
        widgetZone = .app
        publish(store.startDemo())
    }

    func leaveDemo() {
        guard !busy, state.isDemo else { return }
        preview = .internet
        widgetZone = .app
        publish(store.disconnect())
    }

    func signOut() {
        guard !busy, state.issue != .locked else { return }
        widgetTap = false
        widgetZone = .app
        run {
            let result = self.store.disconnect()
            await self.loginProfile.clear()
            return result
        }
    }

    private func run(_ operation: @escaping () async -> UsageState) {
        guard !busy else { return }
        busy = true
        Task {
            let result = await operation()
            busy = false
            publish(result)
            if let url = pendingURL {
                pendingURL = nil
                open(url)
            } else if widgetTap { followUp() }
        }
    }

    private func followUp() {
        widgetTap = false
        if state.issue?.needsLogin == true { sheet = .login }
        else if state.issue == .selectLine { sheet = .lines }
        else if snapshot.issue == .selectMeter { sheet = .meters }
    }

    private func publish(_ result: UsageState) {
        if result.snapshot != state.snapshot || result.record?.roaming != state.record?.roaming ||
            result.meters != state.meters || result.lines != state.lines || result.issue == .signedOut {
            WidgetCenter.shared.reloadTimelines(ofKind: "ConsoWidget")
        }
        state = result
    }
}
