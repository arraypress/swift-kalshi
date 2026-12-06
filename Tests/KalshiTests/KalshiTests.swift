//
//  KalshiTests.swift
//  KalshiTests
//
//  Created by David Sherlock on 2026.
//
//  Offline, on bodies trimmed from api.elections.kalshi.com on 2026-12-06.
//  The two dialects are the thing worth pinning: v2 quotes every number as a
//  string and nulls its old integer fields; the website's search sends cents
//  and dollars side by side under different names.
//

import Foundation
import XCTest
@testable import Kalshi

final class KalshiTests: XCTestCase {

    private final class Recorder: @unchecked Sendable {
        var requests: [URLRequest] = []
        let body: String
        let status: Int
        init(_ body: String, status: Int = 200) { self.body = body; self.status = status }
        var transport: Kalshi.Transport {
            { [self] request in
                requests.append(request)
                let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil,
                                               headerFields: status == 429 ? ["Retry-After": "7"] : [:])!
                return (Data(body.utf8), response)
            }
        }
    }

    /// `/v1/search/series?query=fed` — cents AND dollars, `yes_subtitle`,
    /// `close_ts`, an integer `volume`, the event's `total_volume`.
    private let searchBody = """
    { "total_results_count": 194, "next_cursor": "CAM",
      "current_page": [
        { "type": "contract", "series_ticker": "KXFEDDECISION", "series_title": "Fed meeting",
          "event_ticker": "KXFEDDECISION-26DEC", "event_subtitle": "On Dec 9, 2026",
          "event_title": "Fed decision in December?", "category": "Economics",
          "total_volume": 46388115, "total_market_count": 5,
          "markets": [
            { "ticker": "KXFEDDECISION-26DEC-H25", "yes_subtitle": "Hike 25bps",
              "yes_bid": 96, "yes_ask": 97, "last_price": 96,
              "yes_bid_dollars": "0.9600", "yes_ask_dollars": "0.9700", "last_price_dollars": "0.9600",
              "close_ts": "2026-12-09T18:59:00Z", "result": "", "volume": 17314802,
              "title": "Will the Federal Reserve Hike rates by 25bps at their December 2026 meeting?" },
            { "ticker": "KXFEDDECISION-26DEC-H0", "yes_subtitle": "Hold",
              "yes_bid": 3, "yes_ask": 4, "last_price": 3,
              "close_ts": "2026-12-09T18:59:00Z", "result": "", "volume": 9000000,
              "title": "Will the Federal Reserve hold rates at their December 2026 meeting?" }
          ] },
        { "type": "contract", "event_ticker": "BROKEN" , "event_title": "A market with no ticker",
          "markets": [ { "title": "no ticker here" } ] }
      ] }
    """

    /// `/trade-api/v2/events/KXELONMARS-99?with_nested_markets=true` — every
    /// number a string, `yes_sub_title`, `close_time`, no event volume.
    private let eventBody = """
    { "event": {
        "event_ticker": "KXELONMARS-99", "series_ticker": "KXELONMARS",
        "title": "Will Elon Musk visit Mars in his lifetime?", "sub_title": "Before 2099",
        "category": "Science and Technology", "mutually_exclusive": false,
        "markets": [
          { "ticker": "KXELONMARS-99", "event_ticker": "KXELONMARS-99",
            "title": "Will Elon Musk visit Mars before Aug 1, 2099?",
            "yes_sub_title": "Mars", "no_sub_title": "Mars",
            "yes_bid": null, "last_price": null, "volume": null,
            "yes_bid_dollars": "0.1000", "yes_ask_dollars": "0.1200", "last_price_dollars": "0.1200",
            "volume_fp": "128487.74", "volume_24h_fp": "310.00", "open_interest_fp": "90211.00",
            "close_time": "2099-08-01T04:59:00Z", "status": "active", "result": "" } ] } }
    """

    // MARK: Search (the website's dialect)

    func testSearchReadsCentsAndDollarsAndSkipsAnEventItCannotRead() async throws {
        let recorder = Recorder(searchBody)
        let events = try await Kalshi(transport: recorder.transport).search("fed", limit: 5)

        XCTAssertEqual(events.count, 2, "the market without a ticker is dropped, not the page")
        let fed = events[0]
        XCTAssertEqual(fed.ticker, "KXFEDDECISION-26DEC")
        XCTAssertEqual(fed.title, "Fed decision in December?")
        XCTAssertEqual(fed.subtitle, "On Dec 9, 2026")
        XCTAssertEqual(fed.volume, 46_388_115, "the event's own total, not a sum")
        XCTAssertEqual(fed.markets.count, 2)

        let hike = fed.markets[0]
        XCTAssertEqual(hike.lastPrice, 0.96, "dollars preferred")
        XCTAssertEqual(hike.yesAsk, 0.97)
        XCTAssertEqual(hike.volume, 17_314_802)
        XCTAssertEqual(hike.label, "Hike 25bps")
        XCTAssertEqual(hike.closeTime, ISO8601DateFormatter().date(from: "2026-12-09T18:59:00Z"))
        XCTAssertFalse(hike.isSettled, "an empty result is open")

        XCTAssertEqual(fed.markets[1].lastPrice, 0.03, "cents / 100 when there is no dollar string")
        XCTAssertEqual(fed.favourite?.label, "Hike 25bps")
        XCTAssertTrue(events[1].markets.isEmpty)
    }

    func testSearchSendsOnlyTheQueryAndPageSize() async throws {
        let recorder = Recorder(searchBody)
        _ = try await Kalshi(transport: recorder.transport).search("interest rate", limit: 500)
        let url = try XCTUnwrap(recorder.requests.first?.url)
        XCTAssertEqual(url.host, "api.elections.kalshi.com")
        XCTAssertEqual(url.path, "/v1/search/series")
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        XCTAssertEqual(items, [URLQueryItem(name: "page_size", value: "100"),
                               URLQueryItem(name: "query", value: "interest rate")],
                       "limit clamps to 100; status/order_by would make it ignore the query")
        XCTAssertEqual(recorder.requests.first?.value(forHTTPHeaderField: "User-Agent"), Kalshi.defaultUserAgent)
    }

    func testTopEventsAreAnEmptyQuery() async throws {
        let recorder = Recorder(searchBody)
        _ = try await Kalshi(transport: recorder.transport).events(limit: 1)
        let items = URLComponents(url: recorder.requests[0].url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
        XCTAssertTrue(items.contains(URLQueryItem(name: "query", value: "")), "sent, empty")
    }

    func testSearchHonoursTheLimitEvenIfTheServerSendsMore() async throws {
        let events = try await Kalshi(transport: Recorder(searchBody).transport).search("fed", limit: 1)
        XCTAssertEqual(events.count, 1)
    }

    // MARK: Event (the v2 dialect)

    func testEventReadsStringNumbersAndSumsVolume() async throws {
        let recorder = Recorder(eventBody)
        let event = try await Kalshi(transport: recorder.transport).event(ticker: "kxelonmars-99")

        XCTAssertEqual(recorder.requests.first?.url?.path, "/trade-api/v2/events/KXELONMARS-99",
                       "upper-cased: kalshi.com URLs write tickers in lower case")
        XCTAssertEqual(event.title, "Will Elon Musk visit Mars in his lifetime?")
        XCTAssertEqual(event.subtitle, "Before 2099")
        XCTAssertEqual(event.mutuallyExclusive, false)
        XCTAssertEqual(event.volume, 128_487.74, "no event total in v2: the markets summed")

        let market = try XCTUnwrap(event.markets.first)
        XCTAssertEqual(market.lastPrice, 0.12, "the null cents field must not shadow the dollar string")
        XCTAssertEqual(market.yesBid, 0.10)
        XCTAssertEqual(market.volume24h, 310)
        XCTAssertEqual(market.openInterest, 90_211)
        XCTAssertEqual(market.status, "active")
        XCTAssertEqual(market.label, "Mars", "the subtitle, even when bare: the caller knows the context")
        XCTAssertEqual(KalshiMarket(ticker: "A", title: "Will it rain?").label, "Will it rain?")
    }

    // MARK: Odds

    func testProbabilityFallsBackToTheMiddleOfTheSpread() {
        XCTAssertEqual(KalshiMarket(ticker: "A", title: "", lastPrice: 0.4, yesBid: 0.1, yesAsk: 0.2).probability, 0.4)
        XCTAssertEqual(KalshiMarket(ticker: "A", title: "", lastPrice: 0, yesBid: 0.1, yesAsk: 0.2).probability!, 0.15, accuracy: 1e-9,
                       "0 with an offer above it means no trade yet")
        XCTAssertEqual(KalshiMarket(ticker: "A", title: "", lastPrice: 0, yesBid: 0, yesAsk: 0).probability, 0)
        XCTAssertNil(KalshiMarket(ticker: "A", title: "").probability)
        XCTAssertEqual(KalshiMarket(ticker: "A", title: "", lastPrice: 0.1425).percentage, 14.3)
    }

    func testSettled() {
        let yes = KalshiMarket(ticker: "A", title: "", result: "yes")
        let open = KalshiMarket(ticker: "B", title: "", result: nil)
        XCTAssertTrue(yes.isSettled)
        XCTAssertFalse(open.isSettled)
        XCTAssertTrue(KalshiEvent(ticker: "E", title: "", markets: [yes]).isSettled)
        XCTAssertFalse(KalshiEvent(ticker: "E", title: "", markets: [yes, open]).isSettled)
        XCTAssertFalse(KalshiEvent(ticker: "E", title: "", markets: []).isSettled)
    }

    // MARK: Errors

    func testStatusesMapToErrors() async {
        await assertThrows(Recorder("{\"error\":{\"code\":\"not_found\"}}", status: 404),
                           .notFound("event 'NOPE-1'")) { try await $0.event(ticker: "nope-1") }
        await assertThrows(Recorder("", status: 429), .rateLimited(retryAfter: 7)) { try await $0.search("x") }
        await assertThrows(Recorder("", status: 503), .http(503)) { try await $0.search("x") }
        await assertThrows(Recorder("", status: 404), .http(404),
                           "a 404 from search is the endpoint gone, not 'no results'") { try await $0.search("x") }
        await assertThrows(Recorder("<html>"), .malformed("")) { try await $0.event(ticker: "A") }
    }

    private func assertThrows<T>(_ recorder: Recorder, _ expected: KalshiError, _ message: String = "",
                                 _ body: (Kalshi) async throws -> T,
                                 line: UInt = #line) async {
        do {
            _ = try await body(Kalshi(transport: recorder.transport))
            XCTFail("expected \(expected)", line: line)
        } catch let error as KalshiError {
            if case .malformed = expected, case .malformed = error { return }
            XCTAssertEqual(error, expected, message, line: line)
        } catch {
            XCTFail("unexpected \(error)", line: line)
        }
    }

    // MARK: Encoding

    func testEncodesAndDecodesItsOwnOutput() throws {
        let event = try JSONDecoder().decode([String: KalshiEvent].self, from: Data(eventBody.utf8))["event"]!
        let again = try JSONDecoder().decode(KalshiEvent.self, from: JSONEncoder().encode(event))
        XCTAssertEqual(again, event)
    }
}
