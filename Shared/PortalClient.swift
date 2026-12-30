import Foundation

struct PortalSession: Codable, Sendable {
    let token: String
    let expiresAt: Date?

    // The local expiry is only a hint to stop making requests. YouPrice authorizes every read.
    init(token: String) throws {
        let alphabet = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~+/=")
        guard !token.isEmpty, token.utf8.count <= 16_384, token.unicodeScalars.allSatisfy(alphabet.contains)
        else { throw PortalError.invalidResponse }
        self.token = token
        self.expiresAt = Self.expiry(of: token)
    }

    private static func expiry(of token: String) -> Date? {
        let parts = token.split(separator: ".")
        guard parts.count == 3 else { return nil }
        var payload = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        payload += String(repeating: "=", count: (4 - payload.count % 4) % 4)
        struct Claims: Decodable { let exp: Double }
        guard let data = Data(base64Encoded: payload),
              let claims = try? JSONDecoder().decode(Claims.self, from: data) else { return nil }
        return Date(timeIntervalSince1970: claims.exp)
    }
}

protocol UsageAPI: Sendable {
    func activeLines(session: PortalSession) async throws -> [String]
    func report(line: String, session: PortalSession) async throws -> UsageReport
}

struct PortalClient: UsageAPI {
    enum Resource {
        case lines
        case usage(String)
        case orders
        case product(String)
    }

    static let origin = "https://espace-client.youprice.fr"
    static let api = "https://api.youprice.fr/Vitrine"

    private final class NoRedirect: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask,
                        willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest,
                        completionHandler: @escaping (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }

    private static let transport = makeTransport(timeout: 15)
    private static let planTransport = makeTransport(timeout: 2)

    private static func makeTransport(timeout: TimeInterval) -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.urlCredentialStorage = nil
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.timeoutIntervalForRequest = min(10, timeout)
        config.timeoutIntervalForResource = timeout
        return URLSession(configuration: config, delegate: NoRedirect(), delegateQueue: nil)
    }

    func activeLines(session: PortalSession) async throws -> [String] {
        try await PortalParser.lines(from: fetch(.lines, session: session))
    }

    func report(line: String, session: PortalSession) async throws -> UsageReport {
        let report = try await PortalParser.report(from: fetch(.usage(line), session: session))
        return await Self.withPlanLimits(report, line: line, includeRoaming: true) { resource in
            try await fetch(resource, session: session)
        }
    }

    // Mirror the portal's read operations. Only the usage request has a plain-text POST body.
    static func request(for resource: Resource, session: PortalSession) throws -> URLRequest {
        var request: URLRequest
        switch resource {
        case .lines:
            request = URLRequest(url: URL(string: api + "/msisdn/getActiveNumero")!)
        case .orders:
            request = URLRequest(url: URL(string: api + "/Order/GetCustomerOrderInfo")!)
        case .product(let id):
            guard id.wholeMatch(of: #/[a-zA-Z0-9][a-zA-Z0-9_-]{0,63}/#) != nil else {
                throw PortalError.invalidResponse
            }
            request = URLRequest(url: URL(string: api + "/Product/GetDetail?id=" + id)!)
        case .usage(let number):
            guard (9...15).contains(number.count),
                  number.dropFirst(number.hasPrefix("+") ? 1 : 0).allSatisfy({ $0.isASCII && $0.isNumber })
            else { throw PortalError.invalidResponse }
            let value = number.replacingOccurrences(of: "+", with: "%2B")
            request = URLRequest(url: URL(string: api + "/invoice/getSuiviConsoInfo?phoneNumber=" + value)!)
            request.httpMethod = "POST"
            request.httpBody = Data(number.utf8)
            request.setValue("text/plain;charset=UTF-8", forHTTPHeaderField: "Content-Type")
        }
        request.setValue("Bearer " + session.token, forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(origin, forHTTPHeaderField: "Origin")
        request.setValue(origin + "/", forHTTPHeaderField: "Referer")
        return request
    }

    private func fetch(_ resource: Resource, session: PortalSession) async throws -> Data {
        do {
            try Task.checkCancellation()
            let request = try Self.request(for: resource, session: session)
            let transport: URLSession
            switch resource {
            case .orders, .product: transport = Self.planTransport
            case .lines, .usage: transport = Self.transport
            }
            let (data, response) = try await transport.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw PortalError.unavailable }
            try Self.validate(status: http.statusCode)
            guard !data.isEmpty, data.count <= 1_048_576 else { throw PortalError.invalidResponse }
            return data
        } catch let error as URLError {
            switch error.code {
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff:
                throw PortalError.offline
            default: throw PortalError.unavailable
            }
        }
    }

    static func validate(status: Int) throws {
        switch status {
        case 200...299: break
        case 401, 403: throw PortalError.expired
        case 429: throw PortalError.rateLimited
        case 400, 404, 422: throw PortalError.invalidResponse
        default: throw PortalError.unavailable
        }
    }
}

extension PortalClient {
    // Keep the summary when a plan is ambiguous or either optional request fails.
    // One lookup for all missing allowances. The order and product data stays transient.
    static func withPlanLimits(_ report: UsageReport, line: String, includeRoaming: Bool = false,
                               load: (Resource) async throws -> Data) async -> UsageReport {
        guard !report.isEmpty, let number = mobileNumber(line) else { return report }
        let meters = report.meters
        let candidates = meters.indices.filter { isDomesticInternet(meters[$0].title) }
        let domestic = candidates.count == 1 ? candidates.first : nil
        let needsVolume = domestic.map { meters[$0].limitGB == nil } ?? false
        let needsCommunications = report.sms?.quota == .unknown || report.calls?.quota == .unknown
        guard needsVolume || needsCommunications || (includeRoaming && needsRoamingPlan(report)) else {
            return report
        }
        do {
            let decoder = JSONDecoder()
            let orders = try await decoder.decode(Orders.self, from: load(.orders))
            let active = orders.result.flatMap(\.items).filter {
                $0.etatLigne == "Active" && $0.phoneNumber.flatMap(mobileNumber) == number
            }
            guard active.count == 1, let id = active.first?.productId?.value else { return report }
            let plan = try await decoder.decode(Plan.self, from: load(.product(id)))
            guard plan.id == nil || plan.id?.value == id else { return report }
            var result = report
            if needsVolume, let index = domestic, let limit = plan.fixedLimitGB {
                let meter = meters[index]
                result.meters[index] = UsageMeter(id: meter.id, title: meter.title, usedGB: meter.usedGB, limitGB: limit)
            }
            if needsCommunications, let text = plan.inFrance {
                PortalParser.applyDomesticAllowances(text, to: &result)
            }
            if let text = plan.inEurope {
                PortalParser.applyRoamingAllowances(text, to: &result)
            }
            return result
        } catch {
            return report
        }
    }

    private static func needsRoamingPlan(_ report: UsageReport) -> Bool {
        guard let roaming = report.roaming else { return true }
        let sms = roaming.sms?.quota ?? roaming.smsQuota ?? .unknown
        let calls = roaming.calls?.quota ?? roaming.callsQuota ?? .unknown
        let hasLimit = roaming.limitGB != nil || report.meters.contains { $0.isCombinedRoaming && $0.limitGB != nil }
        return !hasLimit || sms == .unknown || calls == .unknown
    }

    // Validate the full French mobile prefix before comparing national digits.
    private static func mobileNumber(_ value: String) -> Substring? {
        let number = value.filter { !$0.isWhitespace }
        return number.wholeMatch(of: #/(?:0|(?:\+|00)?33)([67][0-9]{8})/#)?.1
    }

    private static func isDomesticInternet(_ title: String) -> Bool {
        let text = title.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR"))
        let words = Set(text.split { !$0.isLetter })
        let data: Set<Substring> = ["internet", "data", "donnees"]
        let domestic: Set<Substring> = ["france", "metropole", "metropolitaine", "national", "nationale", "nationales"]
        // A mixed heading (e.g. France + DOM) or an unfamiliar option is not a domestic allowance.
        let allowed = data.union(domestic).union(["en", "mobile", "mobiles", "volume", "conso", "consommation"])
        return !words.isDisjoint(with: data) && !words.isDisjoint(with: domestic) && words.isSubset(of: allowed)
    }

    private struct ProductID: Decodable {
        let value: String

        init(from decoder: Decoder) throws {
            let field = try decoder.singleValueContainer()
            if let number = try? field.decode(Int.self) {
                value = String(number)
            } else {
                value = try field.decode(String.self)
            }
        }
    }

    private struct Orders: Decodable {
        let result: [Order]
        struct Order: Decodable { let items: [Item] }
        struct Item: Decodable {
            let phoneNumber: String?
            let etatLigne: String?
            let productId: ProductID?
        }
    }

    private struct Plan: Decodable {
        let id: ProductID?
        let inFrance: String?
        let inEurope: String?
        let fixedLimitGB: Double?

        enum CodingKeys: CodingKey { case id, inFrance, inEurope, isAjustable, tarifs }

        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            id = try values.decodeIfPresent(ProductID.self, forKey: .id)
            inFrance = try? values.decode(String.self, forKey: .inFrance)
            inEurope = try? values.decode(String.self, forKey: .inEurope)
            // Adjustable data tiers do not affect the domestic calls and SMS benefits.
            let fixed = !values.contains(.isAjustable) || (try? values.decode(Bool.self, forKey: .isAjustable)) == false
            if fixed,
               let tiers = try? values.decode([Tariff].self, forKey: .tarifs), tiers.count == 1,
               let limit = tiers.first?.volumeMax, limit.isFinite, limit > 0 {
                fixedLimitGB = limit
            } else {
                fixedLimitGB = nil
            }
        }

        struct Tariff: Decodable {
            let volumeMax: Double
            enum CodingKeys: CodingKey { case volumeMax }

            init(from decoder: Decoder) throws {
                let values = try decoder.container(keyedBy: CodingKeys.self)
                if let number = try? values.decode(Double.self, forKey: .volumeMax) {
                    volumeMax = number
                } else {
                    let text = try values.decode(String.self, forKey: .volumeMax)
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                        .replacing(",", with: ".")
                    guard let number = Double(text) else { throw PortalError.invalidResponse }
                    volumeMax = number
                }
            }
        }
    }
}
