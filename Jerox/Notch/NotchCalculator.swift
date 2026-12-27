import Foundation

/// Evaluates + - * / and brackets. Returns nil while the text is unfinished or wrong.
/// (NSExpression raises an exception for text like "5+", which ends the app, and divides 10/4 to 2.)
func calculate(_ text: String) -> Double? {
    let chars = Array(text.filter { !$0.isWhitespace })
    var i = 0

    func number() -> Double? {
        let start = i
        while i < chars.count, chars[i].isASCII, chars[i].isNumber || chars[i] == "." { i += 1 }
        return Double(String(chars[start..<i]))
    }
    func factor(_ depth: Int) -> Double? {
        guard i < chars.count, depth < 100 else { return nil }
        switch chars[i] {
        case "-": i += 1; return factor(depth + 1).map { -$0 }
        case "+": i += 1; return factor(depth + 1)
        case "(":
            i += 1
            guard let v = sum(depth + 1), i < chars.count, chars[i] == ")" else { return nil }
            i += 1
            return v
        default: return number()
        }
    }
    func product(_ depth: Int) -> Double? {
        guard var v = factor(depth) else { return nil }
        while i < chars.count, chars[i] == "*" || chars[i] == "/" {
            let op = chars[i]; i += 1
            guard let r = factor(depth) else { return nil }
            v = op == "*" ? v * r : v / r
        }
        return v
    }
    func sum(_ depth: Int) -> Double? {
        guard var v = product(depth) else { return nil }
        while i < chars.count, chars[i] == "+" || chars[i] == "-" {
            let op = chars[i]; i += 1
            guard let r = product(depth) else { return nil }
            v = op == "+" ? v + r : v - r
        }
        return v
    }

    guard let v = sum(0), i == chars.count, v.isFinite else { return nil }
    return v
}

#if JEROX_CHECK
func calculatorSelfCheck() {
    req(calculate("(240 * 1.18) / 12").map { abs($0 - 23.6) < 1e-9 } == true, "brackets and decimals")
    req(calculate("2+3*4-1") == 13, "order of operations")
    req(calculate("10/4") == 2.5, "division keeps the fraction")
    req(calculate("-(2-5)*2") == 6, "signs")
    for bad in ["", "5+", "(2", "2)", "1..2", "/3", "1/0", "2 % 3", String(repeating: "(", count: 5000)] {
        req(calculate(bad) == nil, "unfinished or wrong: \(bad.prefix(8))")
    }
}
#endif
