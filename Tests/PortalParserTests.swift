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
        let meters = try PortalParser.meters(from: data)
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

    private func details(_ rows: String) throws -> [UsageMeter] {
        let report = #"{"categories":[{"sousCategories":[{"detais":[\#(rows)]}]}]}"#
        return try PortalParser.meters(from: Data(report.utf8))
    }
}
