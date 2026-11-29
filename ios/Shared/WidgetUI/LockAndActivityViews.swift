import ActivityKit
import SwiftUI
import WidgetKit

// MARK: Виджеты экрана блокировки — «неотложные»: ближайший срок по долгу с датой и отсчётом.

struct LockRectangularView: View {
    let s: WidgetSnapshot
    let now: Date
    var body: some View {
        if let p = s.nextPayment {
            let days = WidgetSnapshot.daysUntil(p.due, from: now) ?? 99
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Image(systemName: days < 0 ? "exclamationmark.triangle.fill" : days <= 3 ? "bell.badge.fill" : "calendar")
                    Text(s.dueText(p.due, now: now)).font(.caption.weight(.bold)).lineLimit(1)
                }
                .widgetAccentable()
                Text(p.title).font(.caption).lineLimit(1)
                Text(s.money(p.remaining, p.currency) + " · " + DayFormat.short(p.due, locale: s.locale))
                    .font(.caption2).monospacedDigit().lineLimit(1).privacySensitive()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .widgetURL(DeepLink.loan(p.id))
        } else {
            VStack(alignment: .leading, spacing: 1) {
                Label(s.tr("Платежей нет"), systemImage: "checkmark.seal").font(.caption.weight(.bold)).widgetAccentable()
                Text(s.tr("Капитал")).font(.caption2)
                Text(s.money(s.net, whole: true)).font(.caption).monospacedDigit().privacySensitive()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .widgetURL(DeepLink.tab("overview"))
        }
    }
}

struct LockCircularView: View {
    let s: WidgetSnapshot
    let now: Date
    var body: some View {
        if let p = s.nextPayment, let days = WidgetSnapshot.daysUntil(p.due, from: now) {
            Gauge(value: Double(max(0, min(30, 30 - days))), in: 0...30) {
                Image(systemName: "calendar")
            } currentValueLabel: {
                Text(days < 0 ? "!" : "\(days)").font(.title3.weight(.bold))
            }
            .gaugeStyle(.accessoryCircular)
            .widgetAccentable()
            .widgetURL(DeepLink.loan(p.id))
        } else {
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: "checkmark.seal.fill").font(.title2).widgetAccentable()
            }
        }
    }
}

struct LockInlineView: View {
    let s: WidgetSnapshot
    let now: Date
    var body: some View {
        if let p = s.nextPayment {
            Label(s.dueText(p.due, now: now) + " · " + s.money(p.remaining, p.currency), systemImage: "calendar")
        } else {
            Label(s.tr("Капитал") + " " + s.money(s.net, whole: true), systemImage: "chart.line.uptrend.xyaxis")
        }
    }
}

// MARK: Live Activity «срок по долгу»

struct DebtActivityPresentation {
    let attributes: DebtActivityAttributes
    let state: DebtActivityAttributes.ContentState

    func tr(_ s: String) -> String { L10n.tr(s, english: state.english) }
    var locale: Locale { Locale(identifier: state.english ? "en_GB" : "ru_RU") }
    func money(_ minor: Int) -> String { state.masked ? "••••" : MoneyFormat.string(minor, state.currency, locale: locale) }
    var tint: Color { state.repaid ? Palette.income : state.overdue ? Palette.danger : Palette.accent }
    var symbol: String { state.repaid ? "checkmark.seal.fill" : state.overdue ? "exclamationmark.triangle.fill" : "calendar.badge.clock" }
    var headline: String {
        if state.repaid { return tr("Погашено") }
        return tr(attributes.isBorrow ? "Я должен" : "Мне должны") + (attributes.counterparty.isEmpty ? "" : " · " + attributes.counterparty)
    }
}

/// Отсчёт до срока: таймер в последние сутки, иначе «через N дн.».
struct DueCountdown: View {
    let p: DebtActivityPresentation
    var body: some View {
        if p.state.repaid {
            Text(p.tr("Готово")).monospacedDigit()
        } else if p.state.overdue {
            Text(p.tr("Просрочен"))
        } else if p.state.due.timeIntervalSinceNow < 86_400 {
            Text(timerInterval: Date()...p.state.due, countsDown: true).monospacedDigit()
        } else {
            Text(p.state.due, style: .relative)
        }
    }
}

struct DebtActivityLockView: View {
    let p: DebtActivityPresentation
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: p.symbol).font(.title2).foregroundStyle(p.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.attributes.title).font(.headline).lineLimit(1)
                    Text(p.headline).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(p.money(p.state.remaining)).font(.headline).monospacedDigit()
                    DueCountdown(p: p).font(.caption.weight(.semibold)).foregroundStyle(p.tint).multilineTextAlignment(.trailing)
                }
            }
            ProgressView(value: p.state.progress).tint(p.tint)
            HStack {
                Text(p.tr("Погашено") + " " + (p.state.progress * 100).formatted(.number.precision(.fractionLength(0))) + "%")
                Spacer()
                Text(p.tr("Срок") + " " + p.state.due.formatted(.dateTime.day().month(.abbreviated).locale(p.locale)))
            }
            .font(.caption2).foregroundStyle(.secondary)
        }
        .padding(16)
    }
}
