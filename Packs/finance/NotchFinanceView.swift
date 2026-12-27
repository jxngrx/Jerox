import Foundation
import SwiftUI

/// Watchlist from Yahoo Finance's public chart feed (no key). The pinned symbol comes first and largest.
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
    @State private var failed: Set<String> = []
    @State private var offline = false
    @State private var lastUpdated: Date?
    @AppStorage(pinKey) private var pinnedTicker = "AAPL"

    private var ordered: [String] {
        symbols.filter { $0 == pinnedTicker } + symbols.filter { $0 != pinnedTicker }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                TextField("Add a symbol, for example TSLA", text: $newSymbol)
                    .notchField()
                    .onTapGesture { onFocusTextField() }
                    .onSubmit { addSymbol() }

                Button("Add") { addSymbol() }
                    .buttonStyle(NotchPrimaryButtonStyle())
                    .disabled(newSymbol.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            if symbols.isEmpty {
                NotchMessage(symbol: "chart.line.uptrend.xyaxis", title: "No symbols yet", detail: "Add one above to follow its price.")
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(ordered, id: \.self) { card($0) }
                    }
                }
                .frame(maxHeight: .infinity)
            }

            HStack(spacing: 6) {
                Text(statusText)
                    .font(.system(size: NotchStyle.caption).monospacedDigit())
                    .foregroundStyle(offline || !failed.isEmpty ? Color.orange : NotchStyle.secondary)
                Spacer()
                Button { Task { await refreshAll() } } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: NotchStyle.caption, weight: .semibold))
                        .foregroundStyle(.white.opacity(loading ? 0.3 : 0.75))
                        .frame(width: 22, height: 16)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(loading)
                .help("Refresh prices")
                .accessibilityLabel("Refresh prices")
            }
        }
        .task { await refreshAll() }
    }

    /// The last successful time always stays, with any problem beside it.
    private var statusText: String {
        var parts: [String] = []
        if let lastUpdated {
            parts.append("Updated \(lastUpdated.formatted(date: .omitted, time: .shortened))")
        } else if loading {
            parts.append("Loading prices…")
        }
        if offline {
            parts.append("Could not reach the price feed")
        } else if !failed.isEmpty {
            parts.append(failed.count == 1 ? "\(failed.first!) unavailable" : "\(failed.count) symbols unavailable")
        }
        return parts.joined(separator: " · ")
    }

    private func card(_ symbol: String) -> some View {
        let pinned = pinnedTicker == symbol
        let quote = quotes[symbol]
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Text(symbol)
                    .font(.system(size: NotchStyle.body, weight: .semibold))
                    .foregroundStyle(NotchStyle.primary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                iconButton(pinned ? "pin.fill" : "pin", pinned ? "\(symbol) is pinned" : "Pin \(symbol)", pinned ? NotchStyle.accent : .white.opacity(0.5)) {
                    pinnedTicker = symbol
                    AppDelegate.shared?.host.haptic()
                }
                iconButton("xmark", "Remove \(symbol)", .white.opacity(0.5)) { removeSymbol(symbol) }
            }

            if let quote {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(quote.priceText)
                        .font(.system(size: pinned ? NotchStyle.figure : NotchStyle.title, weight: .semibold).monospacedDigit())
                        .foregroundStyle(NotchStyle.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if let change = quote.changePercent {
                        Text(String(format: "%+.2f%%", change))
                            .font(.system(size: NotchStyle.caption, weight: .semibold).monospacedDigit())
                            .foregroundStyle(change >= 0 ? Color.green : Color.red)
                    }
                }
                SparklineShape(values: quote.history)
                    .stroke((quote.changePercent ?? 0) >= 0 ? Color.green : Color.red, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                    .frame(maxHeight: 24)
                    .accessibilityHidden(true)
            } else {
                Text("—")
                    .font(.system(size: pinned ? NotchStyle.figure : NotchStyle.title, weight: .semibold))
                    .foregroundStyle(NotchStyle.secondary)
                Text(failed.contains(symbol) ? "No price available" : loading ? "Loading…" : "")
                    .font(.system(size: NotchStyle.caption))
                    .foregroundStyle(NotchStyle.secondary)
                Spacer(minLength: 0)
            }
        }
        .padding(9)
        .frame(width: pinned ? 190 : 142)
        .frame(maxHeight: 88, alignment: .topLeading)
        .notchCard(selected: pinned)
    }

    private func iconButton(_ symbol: String, _ label: String, _ color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: NotchStyle.caption))
                .foregroundStyle(color)
                .frame(width: 16, height: 16)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }

    private func addSymbol() {
        let sym = newSymbol.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        newSymbol = ""
        guard !sym.isEmpty, !symbols.contains(sym) else { return }
        symbols.append(sym)
        UserDefaults.standard.set(symbols, forKey: Self.storeKey)
        Task { await fetchQuote(sym) }
    }

    private func removeSymbol(_ sym: String) {
        symbols.removeAll { $0 == sym }
        quotes[sym] = nil
        failed.remove(sym)
        UserDefaults.standard.set(symbols, forKey: Self.storeKey)
    }

    private func refreshAll() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        offline = false
        for sym in symbols {
            await fetchQuote(sym)
            if Task.isCancelled { return }
        }
    }

    private func fetchQuote(_ sym: String) async {
        guard let encoded = sym.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let url = URL(string: "https://query1.finance.yahoo.com/v8/finance/chart/\(encoded)?range=1d&interval=15m") else {
            failed.insert(sym)
            return
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        req.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard symbols.contains(sym) else { return }   // removed meanwhile
            if (resp as? HTTPURLResponse)?.statusCode == 200, let quote = MarketQuote(chart: data) {
                quotes[sym] = quote
                failed.remove(sym)
                lastUpdated = Date()
            } else {
                failed.insert(sym)   // an earlier price stays on the card, and the status line names the symbol
            }
        } catch {
            if !Task.isCancelled { offline = true }
        }
    }
}

private struct SparklineShape: Shape {
    let values: [Double]

    func path(in rect: CGRect) -> Path {
        guard values.count >= 2, let minV = values.min(), let maxV = values.max() else { return Path() }
        let span = max(maxV - minV, 0.0001)
        return Path { path in
            path.addLines(values.enumerated().map { i, v in
                CGPoint(x: rect.width * CGFloat(i) / CGFloat(values.count - 1), y: rect.height * (1 - CGFloat((v - minV) / span)))
            })
        }
    }
}

struct PackRoot: View {
    @Bindable var state: PackState
    var body: some View { NotchFinanceView { state.host?.focusTextField() }.environment(\.colorScheme, .dark) }
}
