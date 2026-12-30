import XCTest
@testable import YouPriceWidget

final class PortalParserTests: XCTestCase {
    func testLinesRetainOrderAndPortalFormatWhileRemovingDuplicates() throws {
        let data = Data(#"["06 00 00 00 01", "+33700000002", "0033600000001", "33700000002"]"#.utf8)
        XCTAssertEqual(try PortalParser.lines(from: data), ["0600000001", "+33700000002"])
        XCTAssertEqual(try PortalParser.lines(from: Data("[]".utf8)), [])
        for invalid in [#"["0600000001&other=1"]"#, #"["06123"]"#, #"[600000001]"#, "{}"] {
            XCTAssertThrowsError(try PortalParser.lines(from: Data(invalid.utf8)))
        }
    }

    func testMetropolitanAndRoamingMetersRemainSeparate() throws {
        let data = Data(#"""
        {"categories":[
          {"libelle":"Europe / DOM","sousCategories":[{"libelle":"Data","detais":[
            {"valeur":"1 250,5 Mo","valeurRef":"20 Go"}]}]},
          {"libelle":"France métropolitaine","sousCategories":[
            {"libelle":"Appels","detais":[{"valeur":"1h 02min","valeurRef":"Illimité"}]},
            {"libelle":"Internet","detais":[{"valeur":"12,75 Go","valeurRef":"0.1 To"}]}
          ]}
        ]}
        """#.utf8)
        let report = try PortalParser.report(from: data)
        XCTAssertEqual(report.calls, CommunicationMeter(used: 3_720, quota: .unlimited))
        XCTAssertNil(report.sms)
        let meters = report.meters
        XCTAssertEqual(meters.count, 2)
        let first = try XCTUnwrap(meters.first)
        let last = try XCTUnwrap(meters.last)
        XCTAssertTrue(first.title.contains("France"))
        XCTAssertEqual(first.usedGB, 12.75)
        XCTAssertEqual(first.limitGB, 100)
        XCTAssertTrue(last.title.contains("Europe"))
        XCTAssertEqual(last.usedGB, 1.2505, accuracy: 1e-8)
        XCTAssertEqual(last.limitGB, 20)
        XCTAssertNotEqual(first.id, last.id)
    }

    func testFrenchPortalCountersWithUnspecifiedCommunicationQuotas() throws {
        for extra in ["", #",{"libelle":"MMS en France","valeur":"6"}"#] {
            let data = Data(#"""
            {"categories":[{"libelle":"En France métropolitaine","sousCategories":[
              {"libelle":"Internet mobile","detais":[
                {"valeur":"34,2 GO","valeurRef":"80 GO Ajustable jusqu'à 120 GO"}]},
              {"libelle":"Appels","detais":[
                {"libelle":"Heures d'appel en France","valeur":"01:23:45"}]},
              {"libelle":"MMS/SMS","detais":[
                {"libelle":"SMS en France","valeur":"57"}\#(extra)]}
            ]}]}
            """#.utf8)
            let report = try PortalParser.report(from: data)
            XCTAssertEqual(report.meters.map(\.usedGB), [34.2])
            XCTAssertEqual(report.meters.first?.limitGB, 80)
            XCTAssertEqual(report.calls, CommunicationMeter(used: 5_025, quota: .unknown))
            XCTAssertEqual(report.sms, CommunicationMeter(used: 57, quota: .unknown))
        }
    }

    func testAdjustableVolumeRequiresBothUnitsAndConsistentTiers() throws {
        let readings = try details(#"""
        {"valeur":"10 Go","valeurRef":"50 GO Ajustable jusqu’à 200 GO"},
        {"valeur":"10 Go","valeurRef":"200 GO Ajustable jusqu'à 50 GO"},
        {"valeur":"10 Go","valeurRef":"50 Ajustable jusqu'à 200 GO"},
        {"valeur":"10 Go","valeurRef":"50 GO Ajustable jusqu'à 200 GO + 5 GO"}
        """#)
        XCTAssertEqual(readings.map(\.limitGB), [50, nil, nil, nil])
    }

    func testPlanUsesOnlyUnambiguousDomesticBenefitsForMissingQuotas() {
        let sample = UsageReport(meters: [], sms: .init(used: 32, quota: .unknown), calls: .init(used: 95, quota: .unknown))
        var result = sample
        PortalParser.applyDomesticAllowances("100 SMS, 2 h d’appels vers la France métropolitaine.", to: &result)
        XCTAssertEqual(result.sms?.quota, .limited(100))
        XCTAssertEqual(result.calls?.quota, .limited(7200))
        PortalParser.applyDomesticAllowances("Appels et SMS/MMS illimités", to: &result)
        XCTAssertEqual(result.sms?.quota, .limited(100))
        XCTAssertEqual(result.calls?.quota, .limited(7200))

        for text in ["2h par appel, 200 destinataires SMS", "Appels et SMS/MMS illimités depuis l’étranger",
                     "Appels illimités, 120 min d'appels, 50 SMS, 200 SMS", "1,5 h d’appels, 25 SMS/MMS"] {
            var ambiguous = sample
            PortalParser.applyDomesticAllowances(text, to: &ambiguous)
            XCTAssertEqual(ambiguous, sample, text)
        }
    }

    func testReportKeepsNationalCountersSeparateFromRoamingAndMMS() throws {
        let data = Data(#"""
        {"categories":[
          {"libelle":"Europe / DOM","sousCategories":[{"detais":[
            {"libelle":"SMS","valeur":89,"valeurRef":100},
            {"libelle":"Voix","valeur":"00:10:01","valeurRef":"2 h"}]}]},
          {"libelle":"France métropolitaine","sousCategories":[
            {"libelle":"SMS / MMS","detais":[
              {"libelle":"SMS","valeur":42,"valeurRef":"100 SMS"},
              {"libelle":"MMS","valeur":7}]},
            {"libelle":"Appels","detais":[{"valeur":"1:05:12","valeurRef":"2 h"}]},
            {"libelle":"Internet","detais":[{"valeur":"37,9 Go","valeurRef":"100 Go"}]}
          ]},
          {"sousCategories":[{"detais":[{"libelle":"SMS","valeur":131}]}]}
        ]}
        """#.utf8)
        let report = try PortalParser.report(from: data)
        XCTAssertEqual(report.sms, CommunicationMeter(used: 42, quota: .limited(100)))
        XCTAssertEqual(report.calls, CommunicationMeter(used: 3_912, quota: .limited(7_200)))
        XCTAssertEqual(report.roaming?.sms, .init(used: 89, quota: .limited(100)))
        XCTAssertEqual(report.roaming?.calls, .init(used: 601, quota: .limited(7_200)))
        XCTAssertEqual(report.meters, try PortalParser.meters(from: data))
        XCTAssertEqual(report.meters.map(\.usedGB), [37.9])
    }

    func testRoamingBenefitsDoNotCreateConsumptionOrChangeDomesticUsage() throws {
        let domestic = try reportDetails(#"{"libelle":"SMS en France","valeur":15},{"libelle":"Appels en France","valeur":"1 h"}"#)
        for suffix in ["", "."] {
            var report = domestic
            let plan = "Jusqu’à 18 Go/mois (Go consommés sur votre enveloppe globale)\(suffix), Appels et SMS/MMS illimités vers la France métropolitaine et zones définies dans le tableau des communications internationales**\(suffix)"
            PortalParser.applyRoamingAllowances(plan, to: &report)
            XCTAssertEqual(report.roaming, RoamingUsage(limitGB: 18, smsQuota: .unlimited, callsQuota: .unlimited))
            XCTAssertEqual(report.meters, domestic.meters)
            XCTAssertEqual(report.sms, domestic.sms)
            XCTAssertEqual(report.calls, domestic.calls)
            var empty = UsageReport(meters: [])
            PortalParser.applyRoamingAllowances(plan, to: &empty)
            XCTAssertTrue(empty.isEmpty)
        }
    }

    func testRoamingOriginIsIndependentOfDestinationAndKeepsReportedAllowances() throws {
        let data = Data(#"""
        {"categories":[{"libelle":"Dans l’UE ou les DOM","sousCategories":[
          {"libelle":"Internet mobile","detais":[{"valeur":"15 Mo"}]},
          {"libelle":"Appels","detais":[{"libelle":"Heures d'appel vers la France métropolitaine","valeur":"00:16:23"}]},
          {"libelle":"MMS/SMS","detais":[{"libelle":"SMS vers la France","valeur":0,"valeurRef":100}]}
        ]}]}
        """#.utf8)
        var report = try PortalParser.report(from: data)
        PortalParser.applyRoamingAllowances("Jusqu'à 12,5 Go/mois, Appels et SMS/MMS illimités", to: &report)
        XCTAssertNil(report.sms)
        XCTAssertNil(report.calls)
        XCTAssertEqual(report.roaming?.sms, .init(used: 0, quota: .limited(100)))
        XCTAssertEqual(report.roaming?.calls, .init(used: 983, quota: .unlimited))
        let dataMeter = try XCTUnwrap(report.meters.first)
        XCTAssertTrue(dataMeter.isRoaming)
        XCTAssertTrue(dataMeter.isCombinedRoaming)
        XCTAssertEqual(dataMeter.usedGB, 0.015)
        XCTAssertEqual(dataMeter.limitGB, 12.5)
    }

    func testExcludedZonesAndDestinationsDoNotBecomeOrigins() throws {
        for row in [
            #"{"libelle":"SMS à destination de l’UE","valeur":4}"#,
            #"{"libelle":"SMS depuis le Canada","valeur":5}"#,
            #"{"libelle":"Appels hors UE","valeur":"9 min"}"#,
            #"{"libelle":"SMS hors UE et DOM","valeur":6}"#
        ] {
            XCTAssertTrue(try reportDetails(row).isEmpty, row)
        }
        let meter = try XCTUnwrap(details(#"{"libelle":"Internet hors UE","valeur":"10 Mo"}"#).first)
        XCTAssertFalse(meter.isRoaming)
        XCTAssertFalse(meter.isDomestic)
        let abroad = try reportDetails(#"{"libelle":"SMS depuis les DOM à destination de la France","valeur":3}"#)
        XCTAssertEqual(abroad.roaming?.sms?.used, 3)
        XCTAssertNil(abroad.sms)
    }

    func testDomesticOriginInBenefitCannotGrantRoamingAllowance() {
        let benefit = "Appels et SMS/MMS illimités en France métropolitaine"
        var report = UsageReport(meters: [], sms: .init(used: 9, quota: .unknown), calls: .init(used: 75, quota: .unknown))
        PortalParser.applyRoamingAllowances(benefit, to: &report)
        XCTAssertNil(report.roaming)
        PortalParser.applyDomesticAllowances(benefit, to: &report)
        XCTAssertEqual(report.sms?.quota, .unlimited)
        XCTAssertEqual(report.calls?.quota, .unlimited)
    }

    func testRoamingOnlyReadingsAndAmbiguousTotals() throws {
        let europe = try reportDetails(#"""
        {"libelle":"SMS en Europe","valeur":"32 SMS"},
        {"libelle":"Appels en itinérance depuis les DOM vers la France","valeur":"12 min"}
        """#)
        XCTAssertFalse(europe.isEmpty)
        XCTAssertNil(europe.sms)
        XCTAssertNil(europe.calls)
        XCTAssertEqual(europe.roaming?.sms?.used, 32)
        XCTAssertEqual(europe.roaming?.calls?.used, 720)

        let components = #"{"libelle":"SMS en Europe","valeur":3},{"libelle":"SMS dans les DOM","valeur":7}"#
        let separate = try reportDetails(components)
        XCTAssertNil(separate.roaming?.sms)
        let total = try reportDetails(components + #",{"libelle":"SMS UE / DOM","valeur":9}"#)
        XCTAssertEqual(total.roaming?.sms?.used, 9)
    }

    func testSharedAllowanceDoesNotOverwriteExplicitOrPartialInternetQuotas() throws {
        var report = try reportDetails(#"""
        {"libelle":"Internet en France","valeur":"7 Go"},
        {"libelle":"Internet UE ou DOM","valeur":"80 Mo","valeurRef":"8 Go"},
        {"libelle":"Internet en Europe","valeur":"6 Mo"},
        {"libelle":"Internet DOM","valeur":"37 Mo"}
        """#)
        PortalParser.applyRoamingAllowances("Jusqu’à 900 Mo par mois, 120 SMS, 2 h d'appels", to: &report)
        XCTAssertEqual(report.meters.map(\.limitGB), [nil, 8, nil, nil])
        XCTAssertEqual(report.meters.map(\.isRoaming), [false, true, true, true])
        XCTAssertEqual(report.meters.map(\.isCombinedRoaming), [false, true, false, false])
        XCTAssertEqual(report.roaming?.limitGB, 0.9)
        XCTAssertEqual(report.roaming?.smsQuota, .limited(120))
        XCTAssertEqual(report.roaming?.callsQuota, .limited(7_200))
        var empty = UsageReport(meters: [])
        PortalParser.applyRoamingAllowances("Jusqu’à 9 Go/mois, Jusqu’à 11 Go/mois, 2 h par appel", to: &empty)
        XCTAssertNil(empty.roaming)
    }

    func testSMSCountAndQuotaWithoutData() throws {
        for (row, expected) in [
            (#"{"libelle":"SMS","valeur":0,"valeurRef":10}"#, CommunicationMeter(used: 0, quota: .limited(10))),
            (#"{"valeur":56,"valeurRef":"100 SMS"}"#, CommunicationMeter(used: 56, quota: .limited(100))),
            (#"{"valeur":"1 250 SMS envoyés sur 1 000 SMS"}"#, CommunicationMeter(used: 1_250, quota: .limited(1_000))),
            (#"{"libelle":"SMS","valeur":"21 / illimités"}"#, CommunicationMeter(used: 21, quota: .unlimited)),
            (#"{"libelle":"SMS","valeur":"3","valeurRef":"∞"}"#, CommunicationMeter(used: 3, quota: .unlimited)),
            (#"{"libelle":"SMS illimités","valeur":"14"}"#, CommunicationMeter(used: 14, quota: .unlimited)),
            (#"{"libelle":"SMS · Quota de 150 SMS","valeur":8}"#, CommunicationMeter(used: 8, quota: .limited(150))),
            (#"{"libelle":"SMS · Plafond 120 SMS","valeur":8,"valeurRef":100}"#, CommunicationMeter(used: 8, quota: .unknown)),
            (#"{"libelle":"SMS","valeur":"23"}"#, CommunicationMeter(used: 23, quota: .unknown)),
            (#"{"libelle":"SMS","valeur":9,"valeurRef":0}"#, CommunicationMeter(used: 9, quota: .unknown)),
            (#"{"libelle":"SMS","valeur":"8/100","valeurRef":200}"#, CommunicationMeter(used: 8, quota: .unknown)),
            (#"{"libelle":"SMS illimités","valeur":8,"valeurRef":200}"#, CommunicationMeter(used: 8, quota: .unknown)),
            (#"{"libelle":"SMS","valeur":4,"valeurRef":"200 destinataires"}"#, CommunicationMeter(used: 4, quota: .unknown))
        ] {
            let report = try reportDetails(row)
            XCTAssertEqual(report, UsageReport(meters: [], sms: expected), row)
            XCTAssertFalse(report.isEmpty)
        }
    }

    func testCallsInWholeSecondsAndQuotaWithoutData() throws {
        for (row, expected) in [
            (#"{"libelle":"Appels","valeur":"0:00:00","valeurRef":"01:30:00"}"#, CommunicationMeter(used: 0, quota: .limited(5_400))),
            (#"{"libelle":"Voix","valeur":"28h05m10s / 30h"}"#, CommunicationMeter(used: 101_110, quota: .limited(108_000))),
            (#"{"libelle":"Appels","valeur":"1 heure 2 minutes 03 secondes sur 120 min"}"#, CommunicationMeter(used: 3_723, quota: .limited(7_200))),
            (#"{"libelle":"Appels (minutes)","valeur":90,"valeurRef":120}"#, CommunicationMeter(used: 5_400, quota: .limited(7_200))),
            (#"{"libelle":"Voix","valeur":"15 s","valeurRef":"Appels illimités"}"#, CommunicationMeter(used: 15, quota: .unlimited)),
            (#"{"libelle":"Appels nationaux illimités","valeur":"15 s"}"#, CommunicationMeter(used: 15, quota: .unlimited)),
            (#"{"libelle":"Appels · Forfait 2 heures d’appels","valeur":"35 min"}"#, CommunicationMeter(used: 2_100, quota: .limited(7_200))),
            (#"{"libelle":"Appels","valeur":"2 h 15","valeurRef":"3 h par appel"}"#, CommunicationMeter(used: 8_100, quota: .unknown)),
            (#"{"libelle":"Appels","valeur":"90 mn","valeurRef":120}"#, CommunicationMeter(used: 5_400, quota: .unknown))
        ] {
            XCTAssertEqual(try reportDetails(row), UsageReport(meters: [], calls: expected), row)
        }
        let data = Data(#"{"categories":[{"sousCategories":[{"libelle":"Appels","detais":[{"libelle":"Secondes","valeur":71}]}]}]}"#.utf8)
        XCTAssertEqual(try PortalParser.report(from: data).calls, CommunicationMeter(used: 71, quota: .unknown))
    }

    func testCommunicationCountersRequireUnambiguousUsage() throws {
        for row in [
            #"{"libelle":"SMS/MMS","valeur":28}"#, #"{"libelle":"SMS restants","valeur":55}"#,
            #"{"valeur":"90 SMS / MMS"}"#, #"{"libelle":"SMS+","valeur":3}"#,
            #"{"libelle":"SMS hors forfait","valeur":8}"#, #"{"libelle":"SMS vers l’Europe","valeur":"32 SMS"}"#,
            #"{"libelle":"SMS vers la France","valeur":7}"#, #"{"libelle":"Appels en itinérance","valeur":"20 min"}"#,
            #"{"libelle":"Appels depuis la France vers les DOM","valeur":"3 min"}"#,
            #"{"libelle":"SMS reçus","valeur":18}"#, #"{"libelle":"SMS","valeur":"12,80 €"}"#,
            #"{"libelle":"SMS","valeur":0.9}"#, #"{"libelle":"SMS","valeur":-1}"#,
            #"{"libelle":"SMS","valeur":null}"#, #"{"libelle":"Nombre de destinataires SMS","valeur":127}"#,
            #"{"libelle":"SMS","valeur":1},{"libelle":"SMS","valeur":2}"#,
            #"{"libelle":"Appels internationaux","valeur":"15 min"}"#,
            #"{"libelle":"Appels","valeur":"2:61:00"}"#, #"{"libelle":"Appels","valeur":"1h 90min"}"#,
            #"{"libelle":"Appels","valeur":"999999999999999999999 h"}"#,
            #"{"libelle":"Appels","valeur":120}"#, #"{"libelle":"Voix","valeur":"2,90 €"}"#
        ] {
            XCTAssertTrue(try reportDetails(row).isEmpty, row)
        }
    }

    func testAllowancesUnitsAndOverage() throws {
        let meters = try details(#"""
        {"valeur":"12.5GB","valeurRef":"10 GB"},
        {"valeur":"500 000 Ko","valeurRef":"Illimité"},
        {"valeur":1500,"libelle":"Volume (Mo)"},
        {"valeur":"0","valeurRef":"25 Go"},
        {"valeur":"80 MB","valeurRef":0}
        """#)
        XCTAssertEqual(meters.map(\.usedGB), [12.5, 0.5, 1.5, 0, 0.08])
        XCTAssertEqual(meters.map(\.limitGB), [10, nil, nil, 25, nil])
    }

    func testCompositeUsageAndDecoratedReferences() throws {
        let meters = try details(#"""
        {"valeur":"37,9 Go / 100 Go"},
        {"valeur":"850 Mo utilisés sur 25 Go"},
        {"valeur":"12,5/50 Go"},
        {"valeur":"8 Go","valeurRef":"sur 80 Go"},
        {"valeur":"1 Go","valeurRef":"0,1 To / mois"},
        {"valeur":"9 Go","valeurRef":"20 Go inclus"},
        {"valeur":"15 Go","valeurRef":"Forfait de 100 Go"}
        """#)
        XCTAssertEqual(meters.map(\.usedGB), [37.9, 0.85, 12.5, 8, 1, 9, 15])
        XCTAssertEqual(meters.map(\.limitGB), [100, 25, 50, 80, 100, 20, 100])
    }

    func testQuotaMustBeLabeledAndLocalToItsOwnMeter() throws {
        let meters = try details(#"""
        {"valeur":"37,9 Go","libelle":"Internet mobile · Forfait 100 Go"},
        {"valeur":"1 Go","libelle":"Limite : 25 000 Mo"},
        {"valeur":"1 Go","libelle":"Internet mobile 100 Go"},
        {"valeur":"1 Go","libelle":"Hors forfait 100 Go"},
        {"valeur":"1 Go","libelle":"Forfait 100 Go + 20 Go"},
        {"valeur":"1 Go / 10 Go","valeurRef":"20 Go"},
        {"valeur":"1 Go","libelle":"Forfait 100 Go consommés"},
        {"valeur":"1 Go","libelle":"Forfait 200 Go","valeurRef":"Illimité"}
        """#)
        XCTAssertEqual(meters.map(\.limitGB), [100, 25, nil, nil, nil, nil, nil, nil])

        let shared = Data(#"""
        {"categories":[{"libelle":"Forfait 100 Go","sousCategories":[
          {"libelle":"Internet mobile","detais":[
            {"libelle":"En France","valeur":"37,9 Go"},
            {"libelle":"En Europe","valeur":"1 Go","valeurRef":"20 Go"}
          ]}
        ]}]}
        """#.utf8)
        let areas = try PortalParser.meters(from: shared)
        XCTAssertEqual(areas.map(\.limitGB), [nil, 20])
        XCTAssertEqual(areas.map(\.shortTitle), ["Internet en France", "Internet en Europe"])
    }

    func testShortWidgetTitleDoesNotChangeStoredMeterIdentity() throws {
        let json = #"{"id":"en-france-metropolitaine-internet-mobile-en-france","title":"En France métropolitaine · Internet mobile · En France","usedGB":37.9}"#
        let cached = try JSONDecoder().decode(UsageMeter.self, from: Data(json.utf8))
        XCTAssertEqual(cached.shortTitle, "Internet en France")
        XCTAssertEqual(cached.selectorTitle, "En France")
        XCTAssertEqual(cached.title, "En France métropolitaine · Internet mobile · En France")
        XCTAssertEqual(cached.id, "en-france-metropolitaine-internet-mobile-en-france")
        XCTAssertNil(cached.limitGB)
        let mixed = UsageMeter(id: "mixed", title: "Internet en France et en Europe", usedGB: 1, limitGB: nil)
        XCTAssertEqual(mixed.shortTitle, mixed.title)
        let unknown = UsageMeter(id: "other", title: "Internet mobile", usedGB: 1, limitGB: nil)
        XCTAssertEqual(unknown.shortTitle, unknown.title)
    }

    func testSelectorKeepsAreaSuffixesAndOtherLabels() {
        for (title, expected) in [
            ("France métropolitaine (2)", "En France (2)"),
            ("Internet mobile · En Europe", "En Europe"),
            ("Internet Europe / DOM (3)", "Europe et DOM (3)"),
            ("Internet DOM", "DOM"),
            ("Internet en France et en Europe", "Internet en France et en Europe"),
            ("Internet mobile", "Internet mobile")
        ] {
            let meter = UsageMeter(id: "example", title: title, usedGB: 1, limitGB: nil)
            XCTAssertEqual(meter.selectorTitle, expected)
        }
    }

    func testIdentityExcludesNumbersAndChangingUsage() throws {
        let before = try details(#"""
        {"valeur":"120 Mo","valeurRef":"10 Go","libelle":"Internet 10 Go"},
        {"valeur":"8 Go","valeurRef":"10 Go","libelle":"Internet 10 Go"}
        """#)
        let after = try details(#"""
        {"valeur":"1,2 Go","valeurRef":"12 Go","libelle":"Internet 12 Go"},
        {"valeur":"9 Go","valeurRef":"12 Go","libelle":"Internet 12 Go"}
        """#)
        XCTAssertEqual(before.map(\.id), after.map(\.id))
        XCTAssertEqual(Set(before.map(\.id)).count, 2)
        XCTAssertEqual(Set(before.map(\.title)).count, 2)
        XCTAssertFalse(before.contains { $0.id.contains("10") || $0.title.contains("10") })
    }

    func testNoGuessingForMissingUnitsOrUnrelatedAmounts() throws {
        let meters = try details(#"""
        {"valeur":"12,70 €","valeurRef":"25 Go"},
        {"valeur":"42","libelle":"SMS"},
        {"valeur":"1:05:12","libelle":"Appels"},
        {"valeur":23,"valeurRef":40,"libelle":"Internet"},
        {"valeur":"13,5 Go","libelle":"Volume restant"},
        {"valeur":"-3 Go"},{"valeur":"12,3,4 Go"},{"valeur":null}
        """#)
        XCTAssertEqual(meters, [])
    }

    func testUnknownResponseAndEmptyListsAreDifferent() throws {
        XCTAssertEqual(try PortalParser.meters(from: Data(#"{"categories":[]}"#.utf8)), [])
        XCTAssertEqual(try details(""), [])
        XCTAssertThrowsError(try details(#"{"value":"12 Go"}"#))
        for invalid in ["<html>…</html>", "{}", #"{"categories":[{"unknown":[]}]} "#] {
            XCTAssertThrowsError(try PortalParser.meters(from: Data(invalid.utf8))) { error in
                guard case PortalError.invalidResponse = error else { return XCTFail("Unexpected error") }
            }
        }
    }

    private func reportDetails(_ rows: String) throws -> UsageReport {
        let report = #"{"categories":[{"sousCategories":[{"detais":[\#(rows)]}]}]}"#
        return try PortalParser.report(from: Data(report.utf8))
    }

    private func details(_ rows: String) throws -> [UsageMeter] {
        try reportDetails(rows).meters
    }
}
