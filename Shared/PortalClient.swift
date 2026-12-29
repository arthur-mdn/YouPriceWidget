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
    func meters(line: String, session: PortalSession) async throws -> [UsageMeter]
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

    func meters(line: String, session: PortalSession) async throws -> [UsageMeter] {
        let meters = try await PortalParser.meters(from: fetch(.usage(line), session: session))
        return await Self.withPlanLimit(meters, line: line) { resource in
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
    // Only the limit is retained. The rest of the order and product data stays transient.
    static func withPlanLimit(_ meters: [UsageMeter], line: String,
                              load: (Resource) async throws -> Data) async -> [UsageMeter] {
        let candidates = meters.indices.filter { isDomesticInternet(meters[$0].title) }
        guard candidates.count == 1, let index = candidates.first, meters[index].limitGB == nil else {
            return meters
        }
        do {
            let decoder = JSONDecoder()
            let orders = try await decoder.decode(Orders.self, from: load(.orders))
            let active = orders.result.flatMap(\.items).filter { $0.etatLigne == "Active" && $0.phoneNumber == line }
            guard active.count == 1, let id = active.first?.productId?.value else { return meters }
            let plan = try await decoder.decode(Plan.self, from: load(.product(id)))
            // The portal displays fractional GB in MB and uses multiple tariffs for adjustable plans.
            guard plan.id == nil || plan.id?.value == id, plan.isAjustable != true, plan.tarifs.count == 1,
                  let limit = plan.tarifs.first?.volumeMax, limit.isFinite, limit > 0 else { return meters }
            let meter = meters[index]
            var result = meters
            result[index] = UsageMeter(id: meter.id, title: meter.title, usedGB: meter.usedGB, limitGB: limit)
            return result
        } catch {
            return meters
        }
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
        let isAjustable: Bool?
        let tarifs: [Tariff]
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
