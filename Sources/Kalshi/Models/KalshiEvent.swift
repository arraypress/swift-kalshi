//
//  KalshiEvent.swift
//  Kalshi
//
//  Created by David Sherlock on 2026.
//

import Foundation

/// A Kalshi event: one question with one market per answer.
///
/// "Fed decision in December?" holds a market for each of Hike 25bps, Hold,
/// Cut 25bps…; "Will Elon Musk visit Mars in his lifetime?" holds one.
public struct KalshiEvent: Sendable, Codable, Equatable, Identifiable {

    /// The event's ticker, e.g. `KXFEDDECISION-26DEC`.
    public let ticker: String
    /// The series it recurs in, e.g. `KXFEDDECISION`.
    public let seriesTicker: String?
    /// The question.
    public let title: String
    /// The qualifier Kalshi shows under it — "On Dec 9, 2026".
    public let subtitle: String?
    /// Kalshi's category — "Economics", "Sports"…
    public let category: String?
    /// Whether exactly one answer can win.
    public let mutuallyExclusive: Bool?
    /// One market per answer.
    public let markets: [KalshiMarket]
    /// Contracts traded across the event: Kalshi's own total when it sends
    /// one (search), else the sum of its markets (lookup by ticker).
    public let volume: Double?

    public var id: String { ticker }

    /// The answer the market backs most: the market with the highest chance
    /// of Yes. Every Kalshi market is a Yes/No, so comparing Yes is what
    /// ranks the answers.
    public var favourite: KalshiMarket? {
        markets.max { ($0.probability ?? 0) < ($1.probability ?? 0) }
    }

    /// When the first of its markets stops trading.
    public var closeTime: Date? { markets.compactMap(\.closeTime).min() }

    /// Whether every market has been decided.
    public var isSettled: Bool { !markets.isEmpty && markets.allSatisfy(\.isSettled) }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        guard let ticker = Decode.string(c, "event_ticker", "ticker") else {
            throw DecodingError.keyNotFound(AnyKey("event_ticker"), .init(codingPath: c.codingPath,
                                                                           debugDescription: "an event without a ticker"))
        }
        self.ticker = ticker
        self.seriesTicker = Decode.string(c, "series_ticker", "seriesTicker")
        self.title = Decode.string(c, "title", "event_title") ?? ""
        self.subtitle = Decode.string(c, "sub_title", "event_subtitle", "subtitle")
        self.category = Decode.string(c, "category")
        self.mutuallyExclusive = Decode.bool(c, "mutually_exclusive", "mutuallyExclusive")
        // One bad market should not cost the event the others.
        let markets = ((try? c.decodeIfPresent([Lenient<KalshiMarket>].self, forKey: AnyKey("markets"))) ?? nil) ?? []
        self.markets = markets.compactMap(\.value)
        let summed = self.markets.compactMap(\.volume)
        self.volume = Decode.double(c, "total_volume", "volume")
            ?? (summed.isEmpty ? nil : summed.reduce(0, +))
    }

    public init(ticker: String, title: String, markets: [KalshiMarket],
                seriesTicker: String? = nil, subtitle: String? = nil, category: String? = nil,
                mutuallyExclusive: Bool? = nil, volume: Double? = nil) {
        self.ticker = ticker
        self.seriesTicker = seriesTicker
        self.title = title
        self.subtitle = subtitle
        self.category = category
        self.mutuallyExclusive = mutuallyExclusive
        self.markets = markets
        self.volume = volume
    }
}

/// Decodes a value, or nil where it would have thrown.
struct Lenient<T: Decodable>: Decodable {
    let value: T?
    init(from decoder: Decoder) throws { value = try? T(from: decoder) }
}
