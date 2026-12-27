import Foundation
import SwiftUI

struct MarketQuote: Identifiable, Equatable {
    let symbol: String
    var price: Double
    var changePercent: Double
    var history: [Double]
    var id: String { symbol }
}

/// Notch+ style Finance / Live Markets tab using Yahoo Finance public chart JSON (no API key).
struct NotchFinanceView: View {
    var onFocusTextField: () -> Void

    private static let storeKey = "jeroxFinanceTickersV1"
    private static let pinKey = "jeroxPinnedTicker"

    @State private var symbols: [String] = {
        (UserDefaults.standard.array(forKey: storeKey) as? [String]) ?? ["AAPL", "NVDA", "BTC-USD", "ETH-USD"]
    }()
    @State private var quotes: [String: MarketQuote] = [:]
    @State private var newSymbol = ""
    @State private var loading = false
    @State private var errorNote = ""
    @State private var lastUpdated: Date?
    @AppStorage(pinKey) private var pinnedTicker = "AAPL"

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                TextField("Add symbol (e.g. TSLA, MSFT, SOL-USD)", text: $newSymbol)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .onTapGesture { onFocusTextField() }
                    .onSubmit { addSymbol() }

                Button("Add") { addSymbol() }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.cyan, in: Capsule())

                Button { Task { await refreshAll() } } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.75))
                        .frame(width: 26, height: 26)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(loading)

                if !errorNote.isEmpty {
                    Text(errorNote)
                        .font(.system(size: 9.5))
                        .foregroundStyle(.orange)
                        .lineLimit(1)
                } else if let lastUpdated {
                    Text("Updated \(lastUpdated, format: .dateTime.hour().minute())")
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.45))
                        .lineLimit(1)
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(symbols, id: \.self) { sym in
                        let q = quotes[sym]
                        let isUp = (q?.changePercent ?? 0) >= 0
                        let tint: Color = isUp ? .green : .red
                        let isPinned = pinnedTicker == sym

                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 4) {
                                Text(sym)
                                    .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                                    .foregroundStyle(.white)
                                Spacer(minLength: 4)
                                Button {
                                    pinnedTicker = sym
                                    NotchSharePicker.performHaptic()
                                } label: {
                                    Image(systemName: isPinned ? "pin.fill" : "pin")
                                        .font(.system(size: 9))
                                        .foregroundStyle(isPinned ? .cyan : .white.opacity(0.35))
                                }
                                .buttonStyle(.plain)
                                Button { removeSymbol(sym) } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 8.5))
                                        .foregroundStyle(.white.opacity(0.35))
                                }
                                .buttonStyle(.plain)
                            }

                            if let q {
                                Text(formatPrice(q.price))
                                    .font(.system(size: 16, weight: .bold, design: .rounded).monospacedDigit())
                                    .foregroundStyle(.white)
                                Text(String(format: "%@%.2f%%", isUp ? "+" : "", q.changePercent))
                                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(tint)
                                SparklineShape(values: q.history)
                                    .stroke(tint, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                                    .frame(height: 26)
                            } else {
                                Text(loading ? "Loading…" : "—")
                                    .font(.system(size: 12))
                                    .foregroundStyle(.white.opacity(0.45))
                                Spacer()
                            }
                        }
                        .padding(10)
                        .frame(width: 142, height: 112, alignment: .topLeading)
                        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(isPinned ? Color.cyan.opacity(0.5) : Color.white.opacity(0.08), lineWidth: 1)
                        )
                    }
                }
            }
        }
        .task { await refreshAll() }
    }

    private func addSymbol() {
        let sym = newSymbol.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !sym.isEmpty, !symbols.contains(sym) else { newSymbol = ""; return }
        symbols.append(sym)
        UserDefaults.standard.set(symbols, forKey: Self.storeKey)
        newSymbol = ""
        Task { await fetchQuote(sym) }
    }

    private func removeSymbol(_ sym: String) {
        symbols.removeAll { $0 == sym }
        quotes.removeValue(forKey: sym)
        UserDefaults.standard.set(symbols, forKey: Self.storeKey)
    }

    private func refreshAll() async {
        loading = true
        errorNote = ""
        for sym in symbols {
            await fetchQuote(sym)
        }
        loading = false
        if errorNote.isEmpty { lastUpdated = Date() }
    }

    private func fetchQuote(_ sym: String) async {
        guard let encoded = sym.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let url = URL(string: "https://query1.finance.yahoo.com/v8/finance/chart/\(encoded)?range=1d&interval=15m") else { return }
        do {
            var req = URLRequest(url: url)
            req.timeoutInterval = 8
            req.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard (resp as? HTTPURLResponse)?.statusCode == 200 else {
                errorNote = "Quote unavailable"
                return
            }
            guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let chart = root["chart"] as? [String: Any],
                  let results = chart["result"] as? [[String: Any]],
                  let first = results.first,
                  let meta = first["meta"] as? [String: Any] else { return }

            let price = (meta["regularMarketPrice"] as? Double) ?? 0
            let prev = (meta["chartPreviousClose"] as? Double) ?? price
            let pct = prev > 0 ? ((price - prev) / prev) * 100 : 0

            let indicators = first["indicators"] as? [String: Any]
            let quoteArr = indicators?["quote"] as? [[String: Any]]
            let closes = (quoteArr?.first?["close"] as? [Any])?.compactMap { $0 as? Double } ?? []
            quotes[sym] = MarketQuote(symbol: sym, price: price, changePercent: pct, history: closes.isEmpty ? [prev, price] : closes)
        } catch {
            errorNote = "Offline"
        }
    }

    private func formatPrice(_ p: Double) -> String {
        if p >= 1000 { return String(format: "$%.0f", p) }
        if p >= 1 { return String(format: "$%.2f", p) }
        return String(format: "$%.4f", p)
    }
}

private struct SparklineShape: Shape {
    let values: [Double]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard values.count >= 2, let minV = values.min(), let maxV = values.max() else { return path }
        let span = max(maxV - minV, 0.0001)
        for (i, v) in values.enumerated() {
            let x = rect.width * CGFloat(i) / CGFloat(values.count - 1)
            let y = rect.height * (1 - CGFloat((v - minV) / span))
            if i == 0 { path.move(to: CGPoint(x: x, y: y)) }
            else { path.addLine(to: CGPoint(x: x, y: y)) }
        }
        return path
    }
}
