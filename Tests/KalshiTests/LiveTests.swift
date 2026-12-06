//
//  LiveTests.swift
//  KalshiTests
//
//  Created by David Sherlock on 2026.
//
//      KALSHI_LIVE=1 swift test --filter LiveTests
//

import Foundation
import XCTest
@testable import Kalshi

final class LiveTests: XCTestCase {

    private var isEnabled: Bool { ProcessInfo.processInfo.environment["KALSHI_LIVE"] == "1" }

    func testSearchFindsPricedEventsAndTheTickerLooksThemUp() async throws {
        try XCTSkipUnless(isEnabled, "set KALSHI_LIVE=1 to run")
        let kalshi = Kalshi()

        let events = try await kalshi.search("fed", limit: 5)
        XCTAssertFalse(events.isEmpty)
        XCTAssertLessThanOrEqual(events.count, 5)
        let found = try XCTUnwrap(events.first { !$0.markets.isEmpty })
        for market in found.markets {
            let chance = try XCTUnwrap(market.probability, market.ticker)
            XCTAssertTrue((0...1).contains(chance), "\(market.ticker) priced \(chance)")
        }

        // The same event through the documented API, by ticker.
        let event = try await kalshi.event(ticker: found.ticker.lowercased())
        XCTAssertEqual(event.ticker, found.ticker)
        XCTAssertFalse(event.markets.isEmpty)
        XCTAssertNotNil(event.volume)

        let market = try await kalshi.market(ticker: try XCTUnwrap(event.markets.first).ticker)
        XCTAssertNotNil(market.probability)
    }

    func testTopEventsComeBackWithAnEmptyQuery() async throws {
        try XCTSkipUnless(isEnabled, "set KALSHI_LIVE=1 to run")
        let events = try await Kalshi().events(limit: 10)
        XCTAssertEqual(events.count, 10)
        XCTAssertTrue(events.allSatisfy { !$0.title.isEmpty })
    }

    func testAMissingTickerIsNotFound() async throws {
        try XCTSkipUnless(isEnabled, "set KALSHI_LIVE=1 to run")
        do {
            _ = try await Kalshi().event(ticker: "NOPE-NOT-A-TICKER-123")
            XCTFail("expected notFound")
        } catch KalshiError.notFound { }
    }
}
