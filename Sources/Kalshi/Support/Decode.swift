//
//  Decode.swift
//  Kalshi
//
//  Created by David Sherlock on 2026.
//
//  Kalshi speaks two dialects, and this library reads both.
//
//  The documented v2 API (`/trade-api/v2/events/{ticker}`) says
//  `yes_sub_title`, `close_time`, and quotes every number as a STRING:
//  `"last_price_dollars": "0.9600"`, `"volume_fp": "1096025.32"`. Its old
//  integer fields (`last_price` in cents, `volume`) are now null.
//
//  The website's search (`/v1/search/series`), the only way to search by
//  words, says `yes_subtitle`, `close_ts`, and sends cents AND dollars:
//  `"last_price": 96, "last_price_dollars": "0.9600"`, `"volume": 17314802`.
//
//  So every field is read by a list of names, a number may be a string, and a
//  price prefers the dollar string, falling back to cents / 100.
//
//  Verified live against api.elections.kalshi.com on 2026-12-06.
//

import Foundation

/// A coding key made from any string, for reading fields by several names.
struct AnyKey: CodingKey {
    let stringValue: String
    var intValue: Int? { nil }
    init(_ string: String) { self.stringValue = string }
    init?(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { nil }
}

enum Decode {

    typealias Container = KeyedDecodingContainer<AnyKey>

    /// The first of `names` present as a non-empty string.
    static func string(_ container: Container, _ names: String...) -> String? {
        for name in names {
            if let text = (try? container.decodeIfPresent(String.self, forKey: AnyKey(name))) ?? nil,
               !text.isEmpty {
                return text
            }
        }
        return nil
    }

    /// The first of `names` present as a number, or as a string holding one.
    static func double(_ container: Container, _ names: String...) -> Double? {
        double(container, names)
    }

    static func double(_ container: Container, _ names: [String]) -> Double? {
        for name in names {
            let key = AnyKey(name)
            if let number = (try? container.decodeIfPresent(Double.self, forKey: key)) ?? nil {
                return number
            }
            if let text = (try? container.decodeIfPresent(String.self, forKey: key)) ?? nil,
               let number = Double(text) {
                return number
            }
        }
        return nil
    }

    /// A price as a probability, 0…1: the `<name>_dollars` string when there
    /// is one, else the `<name>` integer in cents divided by 100. A camel-case
    /// `name` (this library's own encoding) is read as dollars already.
    static func price(_ container: Container, _ name: String, camel: String) -> Double? {
        if let dollars = double(container, [name + "_dollars", camel]) { return dollars }
        return double(container, [name]).map { $0 / 100 }
    }

    static func bool(_ container: Container, _ names: String...) -> Bool? {
        for name in names {
            if let value = (try? container.decodeIfPresent(Bool.self, forKey: AnyKey(name))) ?? nil {
                return value
            }
        }
        return nil
    }

    static func date(_ container: Container, _ names: String...) -> Date? {
        for name in names {
            if let text = (try? container.decodeIfPresent(String.self, forKey: AnyKey(name))) ?? nil,
               let date = Timestamps.parse(text) {
                return date
            }
            // Encoded by this library: JSONEncoder's default, seconds since 2001.
            if let date = (try? container.decodeIfPresent(Date.self, forKey: AnyKey(name))) ?? nil {
                return date
            }
        }
        return nil
    }
}

/// ISO 8601, with or without fractional seconds — Kalshi sends both.
enum Timestamps {
    private static let plain = Date.ISO8601FormatStyle(includingFractionalSeconds: false)
    private static let fractional = Date.ISO8601FormatStyle(includingFractionalSeconds: true)

    static func parse(_ text: String?) -> Date? {
        guard let text, !text.isEmpty else { return nil }
        return (try? plain.parse(text)) ?? (try? fractional.parse(text))
    }
}
