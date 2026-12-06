# swift-kalshi

Kalshi, the US-regulated prediction market, as probabilities. No key.

```swift
import Kalshi

let events = try await Kalshi().search("fed", limit: 5)
events[0].title                       // "Fed decision in December?"
events[0].favourite?.label            // "Hike 25bps"
events[0].favourite?.percentage       // 96.0
```

A Kalshi contract pays $1 if its question resolves Yes, so **the price is the probability**:
Yes at $0.62 means 62%. Sister library to
[swift-polymarket](https://github.com/arraypress/swift-polymarket).

## Use

```swift
let kalshi = Kalshi()

try await kalshi.search("bitcoin")                    // best match first, open questions
try await kalshi.events(limit: 10)                    // what Kalshi ranks first right now
try await kalshi.event(ticker: "KXFEDDECISION-26DEC") // every answer, priced
try await kalshi.market(ticker: "KXFEDDECISION-26DEC-H25")
```

An **event** holds one **market** per answer — "Fed decision in December?" has Hike 25bps, Hold,
Cut 25bps… Each market is a Yes/No, so `event.favourite` is the market with the highest Yes.
`market.probability` is the last trade, or the middle of the spread when nothing has traded.
Tickers are case-insensitive: kalshi.com's URLs write them in lower case.

## Two APIs, two dialects

- **Lookup by ticker** uses Kalshi's documented v2 API. It has no search and lists 4,000+ open
  events in no useful order.
- **Search** uses `/v1/search/series`, the endpoint kalshi.com's own search box calls —
  undocumented, keyless. It honours `query` and `page_size`; add `status` or `order_by` and it
  silently ignores the query, so this library never sends them. Search returns open questions.

The two disagree on shape: v2 quotes every number as a string (`"last_price_dollars": "0.9600"`,
`"volume_fp": "1096025.32"`) and nulls its old integer fields; v1 sends cents and dollars side by
side under other names (`yes_subtitle` for `yes_sub_title`, `close_ts` for `close_time`). Both
decode into the same models. Verified live 2026-12-06.

**Volume** is in contracts. Kalshi's site shows it as dollars, because each contract pays $1.

## No trading

Reading is anonymous. Trading needs an API key and RSA request signing; this library reads.

## Tested

12 tests. Nine offline on trimmed real bodies — both dialects, cents vs dollars, a null cents
field not shadowing its dollar string, an unreadable event skipped rather than failing the page,
status codes. Three live: search, the same event by ticker, a missing ticker. Passed 2026-12-06.

```console
$ KALSHI_LIVE=1 swift test --filter LiveTests
```

## Installation

```swift
.package(url: "https://github.com/arraypress/swift-kalshi.git", from: "0.1.0")
```

## Licence

MIT
