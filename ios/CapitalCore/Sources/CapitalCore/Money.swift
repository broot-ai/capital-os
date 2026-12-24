import Foundation

/// Денежная арифметика без плавающей точки (порт src/core/money.ts).
public enum Money {
    /// 1.0 в формате курса (миллионные доли).
    public static let rateOne = 1_000_000
    /// Максимальная сумма записи: 1e12 минимальных единиц = 10 млрд.
    public static let maxAmount = 1_000_000_000_000

    /// Локальная дата YYYY-MM-DD в указанном часовом поясе.
    public static func localDate(_ date: Date = Date(), timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Разбор ввода в минимальные единицы: "12,5" → 1250 (decimals = 2), "1.085" → 1_085_000 (decimals = 6).
    public static func parseMinor(_ text: String, decimals: Int = 2) throws -> Int {
        var s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let comma = s.range(of: ",") { s.replaceSubrange(comma, with: ".") }
        let negative = s.hasPrefix("-")
        let body = negative ? String(s.dropFirst()) : s
        let parts = body.split(separator: ".", omittingEmptySubsequences: false)
        let isDigits: (Substring) -> Bool = { !$0.isEmpty && $0.unicodeScalars.allSatisfy { $0.value >= 48 && $0.value <= 57 } }
        guard parts.count == 1 || parts.count == 2, isDigits(parts[0]),
              parts.count == 1 || (isDigits(parts[1]) && parts[1].count <= decimals)
        else { throw LedgerError("Проверьте точность суммы или курса") }
        let fraction = parts.count == 2 ? String(parts[1]) : ""
        let digits = String(parts[0]) + fraction.padding(toLength: decimals, withPad: "0", startingAt: 0)
        guard let value = Int(digits), value <= maxAmount else { throw LedgerError("Значение слишком велико") }
        return negative ? -value : value
    }

    /// Пересчёт по курсу (миллионные доли), округление половины от нуля, 128-битное промежуточное произведение.
    public static func applyRate(_ amount: Int, _ rate: Int) -> Int {
        guard amount != 0, rate > 0 else { return 0 }
        let (high, low) = amount.magnitude.multipliedFullWidth(by: UInt(rate))
        let (low2, carry) = low.addingReportingOverflow(500_000)
        let high2 = high + (carry ? 1 : 0)
        guard high2 < 1_000_000 else { return amount > 0 ? Int.max : Int.min }
        let (quotient, _) = UInt(1_000_000).dividingFullWidth((high: high2, low: low2))
        let magnitude = Int(clamping: quotient)
        return amount < 0 ? -magnitude : magnitude
    }

    /// Строка суммы для поля ввода: 123456 → "1234.56".
    public static func editableString(_ minor: Int, decimals: Int = 2) -> String {
        let divisor = Int(pow(10.0, Double(decimals)))
        let sign = minor < 0 ? "-" : ""
        let whole = abs(minor) / divisor
        let fraction = abs(minor) % divisor
        if fraction == 0 { return sign + String(whole) }
        var frac = String(fraction)
        frac = String(repeating: "0", count: decimals - frac.count) + frac
        while frac.hasSuffix("0") { frac.removeLast() }
        return sign + String(whole) + "." + frac
    }
}

/// Разбор ISO 8601 (с миллисекундами и без), как Date.parse для строк toISOString().
public enum ISODate {
    nonisolated(unsafe) private static let withFraction: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    nonisolated(unsafe) private static let plain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()
    private static let lock = NSLock()

    public static func parse(_ s: String) -> Date? {
        lock.lock(); defer { lock.unlock() }
        return withFraction.date(from: s) ?? plain.date(from: s)
    }

    /// Как Date.prototype.toISOString(): "2025-03-10T12:00:00.000Z".
    public static func string(_ date: Date) -> String {
        lock.lock(); defer { lock.unlock() }
        return withFraction.string(from: date)
    }
}
