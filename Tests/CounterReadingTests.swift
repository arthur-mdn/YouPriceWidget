import SwiftUI
import XCTest
@testable import YouPriceWidget

final class CounterReadingTests: XCTestCase {
    func testRoamingBenefitsDoNotCreateReadingsOrGauges() throws {
        var snapshot = WidgetSnapshot(updatedAt: .now)
        snapshot.roaming = RoamingUsage(limitGB: 18, smsQuota: .unlimited, callsQuota: .unlimited)
        for kind in [WidgetCounter.internet, .sms, .calls] {
            XCTAssertNil(CounterReading(kind, in: snapshot))
            let allowance = try XCTUnwrap(RoamingAllowance(kind, in: snapshot.roaming))
            XCTAssertEqual(allowance.text(compact: true), kind == .internet ? "18 Go" : "∞")
            XCTAssertEqual(allowance.text(compact: false), kind == .internet ? "18 Go" : "Illimité")
        }
        snapshot.sms = .init(used: 0, quota: .unlimited)
        let sms = try XCTUnwrap(CounterReading(.sms, in: snapshot))
        XCTAssertEqual(sms.title, "SMS · UE et DOM")
        XCTAssertEqual(sms.amount(sms.used).text, "0")
        XCTAssertNil(UsageQuota(sms))
    }

    func testRoamingLimitFormattingWithoutUsage() {
        let plan = RoamingUsage(limitGB: 0.25, smsQuota: .limited(75), callsQuota: .limited(5400))
        XCTAssertEqual(RoamingAllowance(.internet, in: plan)?.text(compact: true), "250 Mo")
        XCTAssertEqual(RoamingAllowance(.sms, in: plan)?.label(for: .sms), "75 SMS inclus")
        XCTAssertEqual(RoamingAllowance(.calls, in: plan)?.text(compact: false), "1 h 30")
        XCTAssertNil(RoamingAllowance(.internet, in: RoamingUsage(limitGB: 0)))
        XCTAssertNil(RoamingAllowance(.calls, in: RoamingUsage(callsQuota: .unknown)))
    }

    func testCommunicationWidgetsDoNotRequireAnInternetZone() throws {
        var snapshot = WidgetSnapshot.example
        snapshot.meter = nil
        snapshot.issue = .selectMeter
        for counter in [WidgetCounter.calls, .sms] {
            XCTAssertNil(snapshot.forCounter(counter).issue)
            XCTAssertNotNil(CounterReading(counter, in: snapshot.forCounter(counter)))
        }
        XCTAssertEqual(snapshot.forCounter(.all).issue, .selectMeter)
        XCTAssertEqual(snapshot.forCounter(.internet).issue, .selectMeter)
        snapshot.issue = .expired
        for counter in WidgetCounter.allCases {
            XCTAssertEqual(snapshot.forCounter(counter).issue, .expired)
        }
    }

    func testCallsUseSecondsForGaugesAndFormatTheDuration() throws {
        let calls = try XCTUnwrap(CounterReading(.calls, in: .example))
        let quota = try XCTUnwrap(UsageQuota(calls))
        XCTAssertEqual(quota.limitText, "2 h")
        XCTAssertEqual(calls.amount(calls.used).text, "1 h 23")
        XCTAssertEqual(calls.amount(quota.reading(for: .remaining).value).text, "37 min")
        XCTAssertEqual(quota.fraction(for: .used), 83.0 / 120, accuracy: 1e-8)
        XCTAssertEqual(calls.amount(0).text, "0 s")
        XCTAssertEqual(calls.amount(9).text, "9 s")
        XCTAssertEqual(calls.amount(65).text, "1 min 5 s")
        XCTAssertEqual(calls.amount(3601).text, "1:00:01")
        XCTAssertEqual(calls.amount(100 * 3600 + 60).text, "100 h 01")
    }

    func testSMSUnlimitedUnknownMissingAndZeroAreDistinct() throws {
        var snapshot = WidgetSnapshot.example
        let sms = try XCTUnwrap(CounterReading(.sms, in: snapshot))
        XCTAssertTrue(sms.unlimited)
        XCTAssertNil(UsageQuota(sms))
        XCTAssertEqual(sms.usageDescription, "124, forfait illimité")
        snapshot.sms = CommunicationMeter(used: 0, quota: .unknown)
        let zero = try XCTUnwrap(CounterReading(.sms, in: snapshot))
        XCTAssertNil(UsageQuota(zero))
        XCTAssertFalse(zero.unlimited)
        XCTAssertEqual(zero.usageDescription, "0, plafond inconnu")
        snapshot.sms = nil
        XCTAssertNil(CounterReading(.sms, in: snapshot))
        XCTAssertNotNil(CounterReading(.calls, in: snapshot))
        XCTAssertNotNil(CounterReading(.internet, in: snapshot))
    }

    func testSMSQuotaAndOverage() throws {
        var snapshot = WidgetSnapshot.example
        snapshot.sms = CommunicationMeter(used: 1, quota: .limited(3))
        let reading = try XCTUnwrap(CounterReading(.sms, in: snapshot))
        let quota = try XCTUnwrap(UsageQuota(reading))
        XCTAssertEqual(quota.reading(for: .used).label, "envoyé")
        XCTAssertEqual(quota.reading(for: .remaining).value, 2)
        XCTAssertEqual(quota.reading(for: .remaining).label, "restants")
        snapshot.sms = CommunicationMeter(used: 8, quota: .limited(3))
        let over = try XCTUnwrap(CounterReading(.sms, in: snapshot).flatMap(UsageQuota.init))
        XCTAssertTrue(over.isOver)
        XCTAssertEqual(over.reading(for: .remaining).value, 5)
        XCTAssertEqual(over.fraction(for: .remaining), 0)
    }

    @MainActor
    func testWidgetPreviews() throws {
        let date = try XCTUnwrap(Calendar.current.date(from: DateComponents(year: 2026, month: 8, day: 3, hour: 16, minute: 38)))
        var sample = WidgetSnapshot.example
        sample.updatedAt = date
        var limited = sample
        limited.sms = CommunicationMeter(used: 36, quota: .limited(100))
        limited.calls = CommunicationMeter(used: 4604, quota: .unlimited)
        var stale = sample
        stale.lineLabel = "•• •• 11 22 33"
        stale.issue = .expired
        stale.calls = CommunicationMeter(used: 12645, quota: .limited(27000))
        stale.sms = CommunicationMeter(used: 1245, quota: .limited(5000))
        stale.meter = UsageMeter(id: "test", title: "Internet en Europe", usedGB: 0.175, limitGB: 20)

        func card(_ kind: WidgetCounter, _ data: WidgetSnapshot, _ size: CGFloat, _ small: Bool,
                  mode: GaugeMode = .used) -> some View {
            ConsoCard(snapshot: data, date: date, compact: small, gaugeMode: mode, counter: kind)
                .frame(width: small ? size : size * 2 + 16, height: size)
                .background(ConsoCard.background)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        for scheme in [ColorScheme.light, .dark] {
            let cards = VStack(spacing: 16) {
                HStack(spacing: 16) {
                    card(.all, sample, 158, true)
                    card(.all, sample, 158, false)
                }
                HStack(spacing: 16) {
                    card(.sms, sample, 158, true)
                    card(.calls, sample, 158, false)
                }
                HStack(spacing: 16) {
                    card(.calls, limited, 158, true)
                    card(.sms, limited, 158, false, mode: .remaining)
                }
            }
            .padding(20)
            .background(Palette.canvas(scheme))
            .environment(\.colorScheme, scheme)
            let renderer = ImageRenderer(content: cards)
            renderer.scale = 2
            let attachment = XCTAttachment(image: try XCTUnwrap(renderer.uiImage))
            attachment.name = scheme == .light ? "Compteurs-Clair" : "Compteurs-Sombre"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        var unlimited = sample
        unlimited.calls = CommunicationMeter(used: 4987, quota: .unlimited)
        let pair = HStack(spacing: 16) {
            card(.all, unlimited, 158, true).environment(\.colorScheme, .light)
            card(.all, unlimited, 158, true).environment(\.colorScheme, .dark)
        }.padding(16)
        let pairRenderer = ImageRenderer(content: pair)
        pairRenderer.scale = 2
        let pairAttachment = XCTAttachment(image: try XCTUnwrap(pairRenderer.uiImage))
        pairAttachment.name = "Compteurs-Illimites"
        pairAttachment.lifetime = .keepAlways
        add(pairAttachment)

        var abroad = WidgetSnapshot(lineLabel: sample.lineLabel, updatedAt: date)
        abroad.roaming = RoamingUsage(limitGB: 18, smsQuota: .unlimited, callsQuota: .unlimited)
        var partiallyReported = abroad
        partiallyReported.sms = .init(used: 3, quota: .unlimited)
        partiallyReported.issue = .expired
        let roamingViews = VStack(spacing: 12) {
            HStack(spacing: 12) {
                card(.all, abroad, 141, true)
                card(.all, abroad, 141, false)
            }
            HStack(spacing: 12) {
                card(.internet, abroad, 141, true)
                card(.calls, abroad, 141, false)
            }.environment(\.colorScheme, .dark)
            HStack(spacing: 12) {
                card(.all, partiallyReported, 141, true)
                card(.sms, partiallyReported, 141, false)
            }
        }.padding(12).environment(\.colorScheme, .light)
        let roamingRenderer = ImageRenderer(content: roamingViews)
        roamingRenderer.scale = 2
        let roamingAttachment = XCTAttachment(image: try XCTUnwrap(roamingRenderer.uiImage))
        roamingAttachment.name = "Compteurs-UE-DOM"
        roamingAttachment.lifetime = .keepAlways
        add(roamingAttachment)

        let edgeCases = VStack(spacing: 12) {
            ForEach([WidgetCounter.all, .calls, .sms, .internet], id: \.self) { kind in
                HStack(spacing: 12) {
                    card(kind, stale, 141, true, mode: .remaining)
                    card(kind, stale, 141, false, mode: .remaining)
                }
            }
        }
        .padding(12)
        .background(Color.gray)
        let renderer = ImageRenderer(content: edgeCases)
        renderer.scale = 2
        let attachment = XCTAttachment(image: try XCTUnwrap(renderer.uiImage))
        attachment.name = "Compteurs-141"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
