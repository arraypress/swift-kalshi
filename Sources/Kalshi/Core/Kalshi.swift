//
//  Kalshi.swift
//  Kalshi
//
//  Created by David Sherlock on 2026.
//
//  Kalshi, keyless: the US-regulated prediction market.
//
//  A Kalshi contract pays $1 if its question resolves Yes, so its price IS
//  the market's probability — Yes at $0.62 means 62%. Reading needs no key;
//  only trading does, and this library does not trade.
//
//  Two APIs, used for what each does well:
//
//    /trade-api/v2/…        Kalshi's documented API: an event or market by
//                           ticker. It has no search, and lists events in no
//                           useful order (4,000+ open ones).
//    /v1/search/series      What kalshi.com's own search box calls: words in,
//                           events out, ranked by relevance and volume. It is
//                           the website's endpoint, not a documented one. It
//                           honours `query` and `page_size`; add `status` or
//                           `order_by` and it ignores the query (checked
//                           2026-12-06), so those are never sent.
//

import Foundation

public struct Kalshi: Sendable {

    /// Sends one request; replaceable so tests run offline.
    public typealias Transport = @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)

    public static let defaultUserAgent = "swift-kalshi/0.1 (+https://github.com/arraypress/swift-kalshi)"
    public static let defaultHost = "api.elections.kalshi.com"

    public let userAgent: String
    private let host: String
    private let transport: Transport

    public init(userAgent: String = Kalshi.defaultUserAgent,
                host: String = Kalshi.defaultHost,
                transport: Transport? = nil) {
        self.userAgent = userAgent
        self.host = host
        self.transport = transport ?? { request in
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw KalshiError.malformed("not an HTTP response")
            }
            return (data, http)
        }
    }

    // MARK: - Events

    /// Open events matching `query`, best match first — what kalshi.com's
    /// search box returns, each with its markets priced.
    public func search(_ query: String, limit: Int = 20) async throws -> [KalshiEvent] {
        let data = try await get("/v1/search/series", query: [
            "query": query,
            "page_size": String(min(max(limit, 1), 100)),
        ], allowEmpty: ["query"])
        struct Response: Decodable { let current_page: [Lenient<KalshiEvent>]? }
        let events = try decode(Response.self, from: data).current_page ?? []
        return Array(events.compactMap(\.value).prefix(limit))
    }

    /// The events Kalshi ranks first with no query: what is trading most
    /// right now, open questions only.
    public func events(limit: Int = 20) async throws -> [KalshiEvent] {
        try await search("", limit: limit)
    }

    /// One event and all its markets, by ticker (`KXFEDDECISION-26DEC`).
    /// Case does not matter; kalshi.com's URLs write tickers in lower case.
    public func event(ticker: String) async throws -> KalshiEvent {
        let ticker = ticker.uppercased()
        let data = try await get("/trade-api/v2/events/\(ticker)",
                                 query: ["with_nested_markets": "true"],
                                 missing: "event '\(ticker)'")
        struct Response: Decodable { let event: KalshiEvent }
        return try decode(Response.self, from: data).event
    }

    /// One market, by ticker (`KXFEDDECISION-26DEC-H25`).
    public func market(ticker: String) async throws -> KalshiMarket {
        let ticker = ticker.uppercased()
        let data = try await get("/trade-api/v2/markets/\(ticker)", query: [:],
                                 missing: "market '\(ticker)'")
        struct Response: Decodable { let market: KalshiMarket }
        return try decode(Response.self, from: data).market
    }

    // MARK: - Transport

    private func get(_ path: String, query: [String: String?],
                     allowEmpty: Set<String> = [], missing: String? = nil) async throws -> Data {
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        components.path = path
        let items = query
            .compactMap { key, value -> URLQueryItem? in
                guard let value, !value.isEmpty || allowEmpty.contains(key) else { return nil }
                return URLQueryItem(name: key, value: value)
            }
            .sorted { $0.name < $1.name }
        components.queryItems = items.isEmpty ? nil : items

        guard let url = components.url else {
            throw KalshiError.malformed("could not build a URL for \(path)")
        }
        var request = URLRequest(url: url)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await transport(request)
        switch response.statusCode {
        case 200:
            return data
        case 404 where missing != nil:
            throw KalshiError.notFound(missing!)
        case 429:
            let after = response.value(forHTTPHeaderField: "Retry-After").flatMap(Int.init)
            throw KalshiError.rateLimited(retryAfter: after)
        default:
            throw KalshiError.http(response.statusCode)
        }
    }

    private func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw KalshiError.malformed(error.localizedDescription)
        }
    }
}
