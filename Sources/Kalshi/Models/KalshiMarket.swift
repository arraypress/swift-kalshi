//
//  KalshiMarket.swift
//  Kalshi
//
//  Created by David Sherlock on 2026.
//

import Foundation

/// One Kalshi contract: a Yes/No question that pays $1 if Yes happens.
///
/// Its price IS the market's probability: Yes at $0.62 means 62%. On an event
/// with several markets ("Fed decision in December?") each market is one
/// answer, named by `yesSubtitle` ("Hike 25bps"), and its Yes price is the
/// chance of that answer.
public struct KalshiMarket: Sendable, Codable, Equatable, Identifiable {

    /// The market's ticker, e.g. `KXFEDDECISION-26DEC-H25`.
    public let ticker: String
    /// The event it belongs to, e.g. `KXFEDDECISION-26DEC`.
    public let eventTicker: String?
    /// The full question.
    public let title: String
    /// The answer this market's Yes stands for — "Hike 25bps", "Mars".
    public let yesSubtitle: String?
    /// The last traded Yes price, 0…1.
    public let lastPrice: Double?
    /// The best bid for Yes, 0…1.
    public let yesBid: Double?
    /// The best offer for Yes, 0…1.
    public let yesAsk: Double?
    /// Contracts traded, all time. Kalshi shows this as dollars: each
    /// contract's payout is $1.
    public let volume: Double?
    /// Contracts traded in the last 24 hours (v2 responses only).
    public let volume24h: Double?
    /// Contracts held open (v2 responses only).
    public let openInterest: Double?
    /// When trading stops.
    public let closeTime: Date?
    /// `active`, `closed`, `settled`, `finalized`… (v2 responses only).
    public let status: String?
    /// `yes` or `no` once settled; nil while open.
    public let result: String?

    public var id: String { ticker }

    /// The market's chance of Yes, 0…1: the last trade, or the middle of the
    /// spread when nothing has traded (a last price of 0 with an offer above
    /// it is "no trade yet", not "impossible").
    public var probability: Double? {
        if let lastPrice, lastPrice > 0 { return lastPrice }
        if let yesBid, let yesAsk, yesAsk > 0 { return (yesBid + yesAsk) / 2 }
        return lastPrice
    }

    /// The probability as a percentage to one decimal place.
    public var percentage: Double? { probability.map { ($0 * 1000).rounded() / 10 } }

    /// Whether the question has been decided.
    public var isSettled: Bool { result == "yes" || result == "no" }

    /// The answer's name — the Yes subtitle ("Hike 25bps") — else the title.
    /// On a single-market event the subtitle can be a bare word ("Mars"), so
    /// show the title there; the market cannot tell which kind it is in.
    public var label: String {
        if let yesSubtitle, !yesSubtitle.isEmpty { return yesSubtitle }
        return title
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        guard let ticker = Decode.string(c, "ticker") else {
            throw DecodingError.keyNotFound(AnyKey("ticker"), .init(codingPath: c.codingPath,
                                                                     debugDescription: "a market without a ticker"))
        }
        self.ticker = ticker
        self.eventTicker = Decode.string(c, "event_ticker", "eventTicker")
        self.title = Decode.string(c, "title") ?? ""
        self.yesSubtitle = Decode.string(c, "yes_sub_title", "yes_subtitle", "yesSubtitle")
        self.lastPrice = Decode.price(c, "last_price", camel: "lastPrice")
        self.yesBid = Decode.price(c, "yes_bid", camel: "yesBid")
        self.yesAsk = Decode.price(c, "yes_ask", camel: "yesAsk")
        self.volume = Decode.double(c, "volume_fp", "volume")
        self.volume24h = Decode.double(c, "volume_24h_fp", "volume_24h", "volume24h")
        self.openInterest = Decode.double(c, "open_interest_fp", "open_interest", "openInterest")
        self.closeTime = Decode.date(c, "close_time", "close_ts", "closeTime")
        self.status = Decode.string(c, "status")
        self.result = Decode.string(c, "result")
    }

    public init(ticker: String, title: String, eventTicker: String? = nil, yesSubtitle: String? = nil,
                lastPrice: Double? = nil, yesBid: Double? = nil, yesAsk: Double? = nil,
                volume: Double? = nil, volume24h: Double? = nil, openInterest: Double? = nil,
                closeTime: Date? = nil, status: String? = nil, result: String? = nil) {
        self.ticker = ticker
        self.eventTicker = eventTicker
        self.title = title
        self.yesSubtitle = yesSubtitle
        self.lastPrice = lastPrice
        self.yesBid = yesBid
        self.yesAsk = yesAsk
        self.volume = volume
        self.volume24h = volume24h
        self.openInterest = openInterest
        self.closeTime = closeTime
        self.status = status
        self.result = result
    }
}
