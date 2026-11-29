import Charts
import SwiftUI
import WidgetKit

// Внешний вид виджетов домашнего экрана. Общий код: используется расширением CapitalWidgets
// и экраном предпросмотра виджетов в приложении (для проверки в CI).

/// Фон виджета: мягкий градиент цветов темы (в режимах «тонировка»/«прозрачно» система заменит его сама).
struct WidgetBackdrop: View {
    var body: some View {
        ZStack {
            Palette.background
            LinearGradient(colors: [Palette.accent.opacity(0.30), Palette.teal.opacity(0.10), .clear],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}

struct WidgetHeader: View {
    let title: String
    let symbol: String
    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: symbol).font(.caption.weight(.bold)).foregroundStyle(Palette.accent).widgetAccentable()
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary).lineLimit(1)
        }
    }
}

struct WidgetAmount: View {
    let text: String
    var font: Font = .title2.weight(.bold)
    var color: Color = .primary
    var body: some View {
        Text(text).font(font).monospacedDigit().foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.5)
            .privacySensitive()
    }
}

/// Мини-график капитала.
struct SparkChart: View {
    let values: [Int]
    var body: some View {
        Chart(Array(values.enumerated()), id: \.offset) { i, v in
            AreaMark(x: .value("i", i), y: .value("v", Double(v) / 100))
                .foregroundStyle(LinearGradient(colors: [Palette.teal.opacity(0.35), Palette.teal.opacity(0.02)], startPoint: .top, endPoint: .bottom))
            LineMark(x: .value("i", i), y: .value("v", Double(v) / 100))
                .foregroundStyle(Palette.teal)
                .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartYScale(domain: .automatic(includesZero: false))
        .widgetAccentable()
    }
}

struct ChangeBadge: View {
    let s: WidgetSnapshot
    var body: some View {
        let up = s.netChange >= 0
        Label(s.money(abs(s.netChange), whole: true), systemImage: up ? "arrow.up.right" : "arrow.down.right")
            .font(.caption2.weight(.semibold)).lineLimit(1)
            .foregroundStyle(up ? Palette.income : Palette.danger)
    }
}

// MARK: 1. Баланс

struct BalanceWidgetView: View {
    let s: WidgetSnapshot
    let family: WidgetFamily
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            WidgetHeader(title: s.tr("Общий баланс"), symbol: "wallet.bifold")
            Spacer(minLength: 0)
            WidgetAmount(text: s.money(s.balance, whole: true), font: family == .systemSmall ? .title2.weight(.bold) : .largeTitle.weight(.bold))
            HStack(spacing: 6) {
                Text(s.tr("Капитал")).font(.caption2).foregroundStyle(.secondary)
                Text(s.money(s.net, whole: true)).font(.caption2.weight(.semibold)).monospacedDigit().privacySensitive()
            }
            if family != .systemSmall {
                HStack {
                    ChangeBadge(s: s)
                    Text(s.tr("за 30 дней")).font(.caption2).foregroundStyle(.secondary)
                    Spacer()
                    if let p = s.nextPayment {
                        Label(s.dueText(p.due), systemImage: "calendar").font(.caption2).foregroundStyle(.secondary)
                    }
                }
            } else {
                ChangeBadge(s: s)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .widgetURL(DeepLink.tab("overview"))
    }
}

// MARK: 2. Капитал (график)

struct NetWorthWidgetView: View {
    let s: WidgetSnapshot
    let family: WidgetFamily
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                WidgetHeader(title: s.tr("Чистый капитал"), symbol: "chart.line.uptrend.xyaxis")
                Spacer()
                if family != .systemSmall { ChangeBadge(s: s) }
            }
            WidgetAmount(text: s.money(s.net, whole: true), font: family == .systemLarge ? .largeTitle.weight(.bold) : .title2.weight(.bold))
            if family == .systemSmall { ChangeBadge(s: s) }
            SparkChart(values: s.series)
            if family == .systemLarge {
                Divider().opacity(0.4)
                HStack {
                    statBlock(s.tr("Активы"), s.money(s.balance + s.owedToMe, whole: true))
                    statBlock(s.tr("Я должен"), s.money(s.iOwe, whole: true))
                    statBlock(s.tr("Мне должны"), s.money(s.owedToMe, whole: true))
                }
            }
        }
        .widgetURL(DeepLink.tab("analytics"))
    }

    private func statBlock(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            Text(value).font(.subheadline.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6).privacySensitive()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: 3. Доходы и расходы месяца

struct CashflowWidgetView: View {
    let s: WidgetSnapshot
    let family: WidgetFamily
    var body: some View {
        let maxValue = max(s.income, s.expense, 1)
        VStack(alignment: .leading, spacing: 8) {
            WidgetHeader(title: s.tr("За текущий месяц"), symbol: "chart.bar.fill")
            Spacer(minLength: 0)
            bar(s.tr("Доходы"), s.income, maxValue, Palette.income)
            bar(s.tr("Расходы"), s.expense, maxValue, Palette.expense)
            if family != .systemSmall {
                HStack {
                    Text(s.tr("Норма накоплений")).font(.caption2).foregroundStyle(.secondary)
                    Spacer()
                    Text(s.masked ? "•••" : s.savings.map { $0.formatted(.number.precision(.fractionLength(0...1)).locale(s.locale)) + "%" } ?? "—")
                        .font(.caption.weight(.bold)).foregroundStyle(Palette.teal)
                }
            }
        }
        .widgetURL(DeepLink.tab("analytics"))
    }

    private func bar(_ title: String, _ value: Int, _ maxValue: Int, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(title).font(.caption2).foregroundStyle(.secondary)
                Spacer()
                Text(s.money(value, whole: true)).font(.caption.weight(.semibold)).monospacedDigit().lineLimit(1).privacySensitive()
            }
            GeometryReader { geo in
                Capsule().fill(color.opacity(0.18))
                    .overlay(alignment: .leading) {
                        Capsule().fill(color).frame(width: max(4, geo.size.width * CGFloat(value) / CGFloat(maxValue))).widgetAccentable()
                    }
            }
            .frame(height: 6)
        }
    }
}

// MARK: 4. Счета

struct AccountsWidgetView: View {
    let s: WidgetSnapshot
    let family: WidgetFamily
    var body: some View {
        let limit = family == .systemLarge ? 7 : 3
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                WidgetHeader(title: s.tr("Мои счета"), symbol: "wallet.bifold")
                Spacer()
                Text(s.money(s.balance, whole: true)).font(.caption.weight(.bold)).monospacedDigit().privacySensitive()
            }
            if s.accounts.isEmpty { Text(s.tr("Добавьте первый счёт.")).font(.caption).foregroundStyle(.secondary) }
            ForEach(Array(s.accounts.prefix(limit).enumerated()), id: \.element.id) { i, a in
                Link(destination: DeepLink.account(a.id)) {
                    HStack(spacing: 8) {
                        RoundedRectangle(cornerRadius: 3).fill(Palette.chart[i % 4]).frame(width: 4, height: 22).widgetAccentable()
                        VStack(alignment: .leading, spacing: 0) {
                            Text(a.name).font(.caption.weight(.semibold)).lineLimit(1)
                            Text("\(a.space) · \(a.currency)").font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        Text(s.money(a.balance, a.currency)).font(.caption.weight(.semibold)).monospacedDigit().lineLimit(1)
                            .minimumScaleFactor(0.7).privacySensitive()
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }
}

// MARK: 5. Ближайшие платежи

struct PaymentsWidgetView: View {
    let s: WidgetSnapshot
    let family: WidgetFamily
    var body: some View {
        let limit = family == .systemLarge ? 6 : 2
        VStack(alignment: .leading, spacing: 8) {
            WidgetHeader(title: s.tr("Предстоящие платежи"), symbol: "calendar.badge.exclamationmark")
            if s.payments.isEmpty {
                Spacer()
                Label(s.tr("Платежей со сроком пока нет."), systemImage: "checkmark.seal").font(.caption).foregroundStyle(.secondary)
                Spacer()
            }
            ForEach(s.payments.prefix(limit)) { p in
                Link(destination: DeepLink.loan(p.id)) { PaymentLine(s: s, p: p) }
            }
            Spacer(minLength: 0)
        }
    }
}

struct PaymentLine: View {
    let s: WidgetSnapshot
    let p: WidgetSnapshot.PaymentItem
    var body: some View {
        let days = WidgetSnapshot.daysUntil(p.due) ?? 99
        let urgent = days <= 3
        HStack(spacing: 8) {
            Image(systemName: days < 0 ? "exclamationmark.triangle.fill" : p.isBorrow ? "arrow.up.right.circle.fill" : "arrow.down.left.circle.fill")
                .foregroundStyle(days < 0 ? Palette.danger : urgent ? Palette.gold : Palette.accent).widgetAccentable()
            VStack(alignment: .leading, spacing: 1) {
                Text(p.title).font(.caption.weight(.semibold)).lineLimit(1)
                Text(s.dueText(p.due) + " · " + DayFormat.short(p.due, locale: s.locale) + (p.counterparty.isEmpty ? "" : " · " + p.counterparty))
                    .font(.caption2).foregroundStyle(days < 0 ? Palette.danger : .secondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            Text(s.money(p.remaining, p.currency)).font(.caption.weight(.semibold)).monospacedDigit().lineLimit(1).privacySensitive()
        }
    }
}

// MARK: 6. Долги

struct DebtsWidgetView: View {
    let s: WidgetSnapshot
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            WidgetHeader(title: s.tr("Долги"), symbol: "hand.raised.fingers.spread")
            Spacer(minLength: 0)
            row(s.tr("Я должен"), s.iOwe, Palette.danger)
            row(s.tr("Мне должны"), s.owedToMe, Palette.income)
            Divider().opacity(0.4)
            row(s.tr("Итого"), s.owedToMe - s.iOwe, .primary)
        }
        .widgetURL(DeepLink.tab("debts"))
    }

    private func row(_ title: String, _ value: Int, _ color: Color) -> some View {
        HStack {
            Text(title).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            Spacer(minLength: 2)
            Text(s.money(value, whole: true)).font(.caption.weight(.bold)).monospacedDigit().foregroundStyle(color).lineLimit(1)
                .minimumScaleFactor(0.6).privacySensitive()
        }
    }
}

// MARK: 7. Быстрые действия

struct QuickActionsWidgetView: View {
    let s: WidgetSnapshot
    let family: WidgetFamily
    var body: some View {
        let actions: [(String, String, URL, Color)] = [
            (s.tr("Расход"), "minus.circle.fill", DeepLink.add("expense"), Palette.expense),
            (s.tr("Доход"), "plus.circle.fill", DeepLink.add("income"), Palette.income),
            (s.tr("Перевод"), "arrow.left.arrow.right.circle.fill", DeepLink.add("transfer"), Palette.accent),
            (s.tr("Сканер"), "text.viewfinder", DeepLink.scan, Palette.blue),
        ]
        let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: family == .systemSmall ? 2 : 4)
        VStack(alignment: .leading, spacing: 8) {
            if family != .systemSmall { WidgetHeader(title: "CAPITAL OS", symbol: "bolt.fill") }
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(actions, id: \.0) { a in
                    Link(destination: a.2) {
                        VStack(spacing: 4) {
                            Image(systemName: a.1).font(.title2).foregroundStyle(a.3).widgetAccentable()
                            Text(a.0).font(.caption2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity, minHeight: family == .systemSmall ? 52 : 62)
                        .background(a.3.opacity(0.14), in: .rect(cornerRadius: 14))
                    }
                }
            }
        }
    }
}

// MARK: 8. Один счёт (настраиваемый)

struct AccountWidgetView: View {
    let s: WidgetSnapshot
    let accountID: String?
    var body: some View {
        let account = s.accounts.first { $0.id == accountID } ?? s.accounts.first
        VStack(alignment: .leading, spacing: 6) {
            WidgetHeader(title: account?.space ?? s.tr("Счёт"), symbol: "creditcard")
            Spacer(minLength: 0)
            Text(account?.name ?? s.tr("Выберите счёт")).font(.subheadline.weight(.semibold)).lineLimit(2)
            if let account {
                WidgetAmount(text: s.money(account.balance, account.currency), font: .title3.weight(.bold),
                             color: account.balance < 0 ? Palette.danger : .primary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .widgetURL(account.map { DeepLink.account($0.id) })
    }
}

// MARK: 9. Обзор (большой)

struct OverviewWidgetView: View {
    let s: WidgetSnapshot
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                WidgetHeader(title: s.tr("Обзор финансов"), symbol: "square.grid.2x2.fill")
                Spacer()
                Link(destination: DeepLink.add()) {
                    Image(systemName: "plus.circle.fill").font(.title3).foregroundStyle(Palette.accent).widgetAccentable()
                }
            }
            WidgetAmount(text: s.money(s.balance, whole: true), font: .largeTitle.weight(.bold))
            HStack(spacing: 12) {
                mini(s.tr("Доходы"), s.income, Palette.income)
                mini(s.tr("Расходы"), s.expense, Palette.expense)
                mini(s.tr("Капитал"), s.net, Palette.teal)
            }
            SparkChart(values: s.series).frame(height: 70)
            Divider().opacity(0.4)
            if s.payments.isEmpty {
                Label(s.tr("Платежей со сроком пока нет."), systemImage: "checkmark.seal").font(.caption).foregroundStyle(.secondary)
            }
            ForEach(s.payments.prefix(2)) { p in Link(destination: DeepLink.loan(p.id)) { PaymentLine(s: s, p: p) } }
            ForEach(s.recent.prefix(s.payments.isEmpty ? 3 : 1)) { r in
                HStack {
                    Text(r.title).font(.caption).lineLimit(1)
                    Spacer()
                    Text((r.kind == "income" ? "+" : "−") + s.money(r.amount, r.currency)).font(.caption.weight(.semibold)).monospacedDigit()
                        .foregroundStyle(r.kind == "income" ? Palette.income : .primary).privacySensitive()
                }
            }
            Spacer(minLength: 0)
        }
    }

    private func mini(_ title: String, _ value: Int, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            Text(s.money(value, whole: true)).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(color)
                .lineLimit(1).minimumScaleFactor(0.6).privacySensitive()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
