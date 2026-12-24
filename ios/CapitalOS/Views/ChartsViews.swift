import SwiftUI
import Charts
import CapitalCore

/// Динамика чистого капитала (как «Динамика капитала» в веб-версии): до 64 точек на выбранный период.
struct NetWorthCard: View {
    @Environment(AppSettings.self) private var settings
    @Environment(LedgerStore.self) private var store
    @Environment(AppState.self) private var state
    @State private var range = 90
    @State private var selected: Date?

    static let ranges: [(Int, String)] = [(7, "1Н"), (30, "1М"), (90, "3М"), (365, "1Г"), (0, "Все")]
    struct Point: Identifiable { let date: Date; let day: String; let net: Int; var id: String { day } }

    private func series() -> [Point] {
        let first = store.book.accounts.map(\.date).min() ?? Money.localDate()
        let firstDate = AppSettings.dayParser.date(from: first) ?? Date()
        let days = range > 0 ? range : max(1, Int(ceil(Date().timeIntervalSince(firstDate) / 86_400)))
        let count = min(days, 64)
        return (0...count).map { i in
            let offset = Int((Double(days) * (1 - Double(i) / Double(count))).rounded())
            let date = Calendar.current.date(byAdding: .day, value: -offset, to: Date()) ?? Date()
            let day = Money.localDate(date)
            return Point(date: date, day: day, net: Ledger.summarize(store.book, space: state.space, asOf: day).net)
        }
    }

    var body: some View {
        let points = series()
        let current = points.last?.net ?? 0
        let start = points.first?.net ?? 0
        let change = current - start
        let shown = selected.flatMap { s in points.min { abs($0.date.timeIntervalSince(s)) < abs($1.date.timeIntervalSince(s)) } }

        GlassCard {
            HStack {
                SectionTitle(title: settings.tr("Динамика капитала"))
                Label(settings.tr("Чистый капитал"), systemImage: "circle.fill")
                    .labelStyle(.titleAndIcon).font(.caption).foregroundStyle(.secondary)
                    .symbolRenderingMode(.palette).imageScale(.small)
            }
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                AmountText(text: settings.money(shown?.net ?? current, whole: true), font: .title.weight(.bold))
                if let shown {
                    Text(settings.date(shown.day)).font(.caption).foregroundStyle(.secondary)
                } else {
                    Label(settings.maskAmounts ? "•••" : percent(change, of: start),
                          systemImage: change >= 0 ? "arrow.up.right" : "arrow.down.left")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .foregroundStyle(change >= 0 ? Palette.income : Palette.danger)
                        .background((change >= 0 ? Palette.income : Palette.danger).opacity(0.14), in: .capsule)
                }
            }
            Chart(points) { p in
                AreaMark(x: .value("Дата", p.date), y: .value("Капитал", Double(p.net) / 100))
                    .foregroundStyle(LinearGradient(colors: [Palette.teal.opacity(0.35), Palette.teal.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("Дата", p.date), y: .value("Капитал", Double(p.net) / 100))
                    .foregroundStyle(Palette.teal)
                    .lineStyle(StrokeStyle(lineWidth: 2.6, lineCap: .round))
                if let shown, shown.id == p.id {
                    RuleMark(x: .value("Дата", p.date)).foregroundStyle(.secondary.opacity(0.4))
                    PointMark(x: .value("Дата", p.date), y: .value("Капитал", Double(p.net) / 100)).foregroundStyle(Palette.teal)
                }
            }
            .chartYScale(domain: .automatic(includesZero: false))
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3, 5]))
                    AxisValueLabel { if let v = value.as(Double.self) { Text(settings.compact(Int(v * 100))) } }
                }
            }
            .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) { _ in AxisValueLabel(format: .dateTime.day().month(.abbreviated)) } }
            .chartXSelection(value: $selected)
            .frame(height: 190)
            Picker(settings.tr("Период"), selection: $range) {
                ForEach(Self.ranges, id: \.0) { Text(settings.tr($0.1)).tag($0.0) }
            }
            .pickerStyle(.segmented)
        }
    }

    private func percent(_ change: Int, of start: Int) -> String {
        guard start != 0 else { return settings.money(abs(change), whole: true) }
        let p = abs(Double(change) / Double(start)) * 100
        return p.formatted(.number.precision(.fractionLength(0...1)).locale(settings.locale)) + "%"
    }
}

/// Доходы и расходы по месяцам (6 месяцев) — как в разделе «Аналитика» веб-версии.
struct IncomeExpenseCard: View {
    @Environment(AppSettings.self) private var settings
    @Environment(LedgerStore.self) private var store
    @Environment(AppState.self) private var state

    struct Bar: Identifiable { let month: String; let kind: String; let value: Double; var id: String { month + kind } }

    var body: some View {
        let calendar = Calendar.current
        let bars: [Bar] = (0..<6).flatMap { i -> [Bar] in
            let start = calendar.date(from: calendar.dateComponents([.year, .month], from: Date())) ?? Date()
            let monthStart = calendar.date(byAdding: .month, value: i - 5, to: start) ?? start
            let monthEnd = calendar.date(byAdding: DateComponents(month: 1, day: -1), to: monthStart) ?? monthStart
            let s = Ledger.summarize(store.book, space: state.space, asOf: Money.localDate(monthEnd))
            let label = monthStart.formatted(.dateTime.month(.abbreviated).locale(settings.locale))
            return [Bar(month: label, kind: settings.tr("Доходы"), value: Double(s.income) / 100),
                    Bar(month: label, kind: settings.tr("Расходы"), value: Double(s.expense) / 100)]
        }
        GlassCard {
            SectionTitle(title: settings.tr("Доходы и расходы"))
            Chart(bars) { b in
                BarMark(x: .value("Месяц", b.month), y: .value("Сумма", b.value))
                    .position(by: .value("Тип", b.kind))
                    .foregroundStyle(by: .value("Тип", b.kind))
                    .clipShape(.rect(cornerRadius: 4))
            }
            .chartForegroundStyleScale([settings.tr("Доходы"): Palette.income, settings.tr("Расходы"): Palette.expense])
            .chartYAxis(.hidden)
            .chartLegend(position: .top, alignment: .leading)
            .frame(height: 200)
        }
    }
}
