import Foundation

struct MarketQuote: Equatable {
    var price: Double
    var currency: String?
    /// nil when the feed gives no previous close to compare with.
    var changePercent: Double?
    var history: [Double]

    /// Reads one Yahoo Finance chart reply. Returns nil when it holds no price, so nothing is invented.
    init?(chart data: Data) {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let first = ((root["chart"] as? [String: Any])?["result"] as? [[String: Any]])?.first,
              let meta = first["meta"] as? [String: Any],
              let price = meta["regularMarketPrice"] as? Double, price > 0 else { return nil }
        self.price = price
        currency = (meta["currency"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        let previous = meta["chartPreviousClose"] as? Double ?? 0
        changePercent = previous > 0 ? (price - previous) / previous * 100 : nil
        let quote = ((first["indicators"] as? [String: Any])?["quote"] as? [[String: Any]])?.first
        history = (quote?["close"] as? [Any])?.compactMap { $0 as? Double } ?? []
    }

    var priceText: String {
        let digits = price >= 1000 ? 0 : price >= 1 ? 2 : 4
        let format = FloatingPointFormatStyle<Double>().precision(.fractionLength(digits)).locale(Locale(identifier: "en_US"))
        let number = price.formatted(format)
        switch currency {
        case nil: return number
        case "USD": return "$" + number
        case "INR": return "₹" + number
        case "EUR": return "€" + number
        case "GBP": return "£" + number
        case let code?: return "\(number) \(code)"
        }
    }

    #if JEROX_CHECK
    static func selfCheck() {
        func quote(_ meta: String) -> MarketQuote? {
            MarketQuote(chart: Data("{\"chart\":{\"result\":[{\"meta\":{\(meta)}}]}}".utf8))
        }
        req(quote("\"chartPreviousClose\":120.0,\"currency\":\"USD\"") == nil, "no price, no number")
        req(MarketQuote(chart: Data("<html>".utf8)) == nil, "not a quote")
        req(quote("\"regularMarketPrice\":150,\"chartPreviousClose\":100,\"currency\":\"INR\"")?.priceText == "₹150.00", "own currency")
        req(quote("\"regularMarketPrice\":0.5")?.priceText == "0.5000", "no currency, no sign")
        req(quote("\"regularMarketPrice\":150")?.changePercent == nil, "no previous close, no change")
        req(quote("\"regularMarketPrice\":150,\"chartPreviousClose\":100")?.changePercent == 50, "change")
    }
    #endif
}
