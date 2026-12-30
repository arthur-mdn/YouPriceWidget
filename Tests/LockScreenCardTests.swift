import SwiftUI
import XCTest
@testable import YouPriceWidget

final class LockScreenCardTests: XCTestCase {
    func testRemainingValueAndGaugeUseTheSameMode() throws {
        let value = LockScreenReading(.internet, snapshot: .example, mode: .remaining)
        XCTAssertEqual(value.amount.text, "67,6 Go")
        XCTAssertEqual(value.caption, "restants")
        XCTAssertEqual(try XCTUnwrap(value.fraction), 0.676, accuracy: 1e-8)
        XCTAssertEqual(value.detail, "Restants sur 100 Go")

        var over = WidgetSnapshot.example
        over.sms = .init(used: 110, quota: .limited(100))
        let excess = LockScreenReading(.sms, snapshot: over, mode: .remaining)
        XCTAssertTrue(excess.over)
        XCTAssertEqual(excess.fraction, 0)
        XCTAssertEqual(excess.amount.number, "10")
        XCTAssertEqual(excess.caption, "de plus")
    }

    func testUnlimitedAndUnknownQuotasAlwaysShowUsageWithoutGauge() {
        let sms = LockScreenReading(.sms, snapshot: .example, mode: .remaining)
        XCTAssertEqual(sms.amount.text, "124")
        XCTAssertEqual(sms.limit, "∞")
        XCTAssertNil(sms.fraction)
        var sample = WidgetSnapshot.example
        sample.calls = .init(used: 69, quota: .unknown)
        let calls = LockScreenReading(.calls, snapshot: sample, mode: .remaining)
        XCTAssertEqual(calls.compactText, "1 min 9 s")
        XCTAssertNil(calls.limit)
        XCTAssertNil(calls.fraction)
    }

    func testMissingRoamingUsageNeverBecomesZeroOrAFullRemainingQuota() {
        var sample = WidgetSnapshot(updatedAt: .now, roaming: .init(limitGB: 18, smsQuota: .unlimited))
        let internet = LockScreenReading(.internet, snapshot: sample, mode: .remaining)
        XCTAssertEqual(internet.amount.text, "—")
        XCTAssertEqual(internet.compactText, "—/18 Go")
        XCTAssertNil(internet.fraction)
        XCTAssertEqual(LockScreenReading(.sms, snapshot: sample, mode: .used).compactText, "—/∞")
        sample.sms = .init(used: 0, quota: .unlimited)
        XCTAssertEqual(LockScreenReading(.sms, snapshot: sample, mode: .used).compactText, "0")
    }

    @MainActor
    func testLockScreenWidgetPreviews() throws {
        let date = try XCTUnwrap(Calendar.current.date(from: DateComponents(
            year: 2026, month: 8, day: 3, hour: 16, minute: 38
        )))
        var sample = WidgetSnapshot.example
        sample.updatedAt = date

        func row(_ snapshot: WidgetSnapshot, _ counter: WidgetCounter,
                 mode: GaugeMode = .used, small: Bool = false) -> some View {
            let size: CGFloat = small ? 58 : 64
            let width: CGFloat = small ? 135 : 156
            let data = snapshot.forCounter(counter)
            return HStack(spacing: 24) {
                LockScreenCard(snapshot: data, date: date, circular: true, gaugeMode: mode, counter: counter)
                    .frame(width: size, height: size)
                    .clipShape(Circle())
                LockScreenCard(snapshot: data, date: date, circular: false, gaugeMode: mode, counter: counter)
                    .frame(width: width, height: size)
                    .clipped()
            }
        }

        let roaming = WidgetSnapshot(lineLabel: sample.lineLabel, updatedAt: date,
                                     roaming: .init(limitGB: 18, smsQuota: .unlimited, callsQuota: .unlimited))
        let previews = VStack(spacing: 20) {
            row(sample, .internet)
            row(sample, .internet, mode: .remaining)
            row(sample, .sms)
            row(sample, .calls)
            row(sample, .all)
            row(roaming, .all)
        }
        try attach(previews, name: "Ecran-Verrouille")
        let demo = UsageState.demo(at: date).snapshot
        try attach(VStack(spacing: 18) {
            row(demo, .internet, small: true)
            row(demo, .calls, mode: .remaining, small: true)
            row(demo, .all, small: true)
        }, name: "Demo-verrouille")

        var expired = sample
        expired.lineLabel = "•• •• 11 22 33"
        expired.updatedAt = date.addingTimeInterval(-86_400)
        expired.issue = .expired
        expired.meter = UsageMeter(id: "old", title: "Internet en France", usedGB: 0.175, limitGB: 20)
        var over = sample
        over.meter = UsageMeter(id: "over", title: "Internet en France", usedGB: 20.25, limitGB: 20)
        over.sms = .init(used: 115, quota: .limited(100))
        var longCalls = sample
        longCalls.calls = .init(used: 100 * 3600 + 59 * 60 + 12, quota: .unlimited)
        let edgeCases = VStack(spacing: 18) {
            row(expired, .internet, small: true)
            row(over, .internet, mode: .remaining, small: true)
            row(over, .sms, small: true)
            row(longCalls, .calls, small: true)
            row(longCalls, .all, small: true)
            row(roaming, .internet, small: true)
            row(.init(issue: .unavailable), .internet, small: true)
            row(.signedOut, .all, small: true)
        }
        try attach(edgeCases, name: "Verrouillage-Limites")
    }

    @MainActor
    func testLockScreenPreviewGallery() throws {
        func column(width: CGFloat, scheme: ColorScheme) -> some View {
            VStack(spacing: 32) {
                PreviewGallery(format: .constant(.lockScreen))
                PreviewGallery(snapshot: .example, counter: .all, format: .constant(.lockScreen))
            }
            .frame(width: width)
            .padding(24)
            .background(Palette.canvas(scheme))
            .clipped()
            .fontDesign(.rounded)
            .foregroundStyle(scheme == .dark ? Color.white : Palette.ink)
            .tint(Palette.tint(scheme))
            .environment(\.colorScheme, scheme)
        }

        let board = HStack(alignment: .top, spacing: 0) {
            column(width: 342, scheme: .light)
            column(width: 272, scheme: .dark)
        }
        // Le carrousel natif de TabView nécessite un rendu UIKit.
        let host = UIHostingController(rootView: board)
        host.safeAreaRegions = []
        let size = host.sizeThatFits(in: CGSize(width: 710, height: 800))
        host.view.frame = CGRect(origin: .zero, size: size)
        host.view.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            XCTAssertTrue(host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true))
        }
        XCTAssertEqual(image.cgImage?.width, (390 + 320) * 2)
        let attachment = XCTAttachment(image: image)
        attachment.name = "Galerie-Verrouillage"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    private func attach(_ content: some View, name: String) throws {
        let board = content
            .padding(24)
            .foregroundStyle(.white)
            .background(LinearGradient(colors: [Palette.ink, Palette.midnight],
                                       startPoint: .topLeading, endPoint: .bottomTrailing))
            .environment(\.colorScheme, .dark)
        let renderer = ImageRenderer(content: board)
        renderer.scale = 3
        let attachment = XCTAttachment(image: try XCTUnwrap(renderer.uiImage))
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
