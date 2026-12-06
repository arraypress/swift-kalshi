//
//  KalshiError.swift
//  Kalshi
//
//  Created by David Sherlock on 2026.
//

import Foundation

/// What can go wrong reading Kalshi.
public enum KalshiError: Error, LocalizedError, Sendable, Equatable {
    /// Any status other than 200, 404 and 429.
    case http(Int)
    /// HTTP 429, with the server's `Retry-After` in seconds when it sent one.
    case rateLimited(retryAfter: Int?)
    /// The body was not the shape this library reads.
    case malformed(String)
    /// HTTP 404: no event or market with that ticker.
    case notFound(String)

    public var errorDescription: String? {
        switch self {
        case .http(let code): return "Kalshi answered HTTP \(code)"
        case .rateLimited(let after):
            return "Kalshi is rate-limiting" + (after.map { " (retry after \($0)s)" } ?? "")
        case .malformed(let what): return "unexpected response shape: \(what)"
        case .notFound(let what): return "no such \(what)"
        }
    }
}
