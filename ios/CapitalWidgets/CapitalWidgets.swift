import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

@main
struct CapitalWidgetsBundle: WidgetBundle {
    var body: some Widget {
        BalanceWidget()
        NetWorthWidget()
        CashflowWidget()
        AccountsWidget()
        PaymentsWidget()
        DebtsWidget()
        QuickActionsWidget()
        AccountWidget()
        OverviewWidget()
        NextPaymentLockWidget()
        NetWorthLockWidget()
        AddEntryControl()
        ScanControl()
        DebtLiveActivityWidget()
    }
}

// MARK: Данные

struct SnapshotEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
    var accountID: String? = nil
}

/// Снимок пишет приложение после каждого изменения и само просит обновить виджеты.
/// Дополнительно — записи на каждую полночь недели, чтобы «через N дней» менялось без запуска приложения.
struct SnapshotProvider: TimelineProvider {
    func placeholder(in context: Context) -> SnapshotEntry { SnapshotEntry(date: Date(), snapshot: .placeholder) }

    func getSnapshot(in context: Context, completion: @escaping (SnapshotEntry) -> Void) {
        completion(SnapshotEntry(date: Date(), snapshot: context.isPreview ? .placeholder : Self.current()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapshotEntry>) -> Void) {
        let snapshot = Self.current()
        completion(Timeline(entries: Self.dailyDates().map { SnapshotEntry(date: $0, snapshot: snapshot) }, policy: .atEnd))
    }

    static func current() -> WidgetSnapshot {
        let s = SharedStorage.loadSnapshot() ?? .placeholder
        ThemeStore.current = ColorTheme(rawValue: s.themeID) ?? .amethyst
        return s
    }

    static func dailyDates() -> [Date] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        return [Date()] + (1...7).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
    }
}

struct AccountProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> SnapshotEntry { SnapshotEntry(date: Date(), snapshot: .placeholder) }

    func snapshot(for configuration: SelectAccountIntent, in context: Context) async -> SnapshotEntry {
        SnapshotEntry(date: Date(), snapshot: context.isPreview ? .placeholder : SnapshotProvider.current(), accountID: configuration.account?.id)
    }

    func timeline(for configuration: SelectAccountIntent, in context: Context) async -> Timeline<SnapshotEntry> {
        Timeline(entries: [SnapshotEntry(date: Date(), snapshot: SnapshotProvider.current(), accountID: configuration.account?.id)], policy: .never)
    }
}

/// Оболочка: фон темы + отступы.
struct WidgetShell<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content.containerBackground(for: .widget) { WidgetBackdrop() }
    }
}

// MARK: Домашний экран

struct BalanceWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "capital.balance", provider: SnapshotProvider()) { e in
            FamilyReader { family in WidgetShell { BalanceWidgetView(s: e.snapshot, family: family) } }
        }
        .configurationDisplayName("Баланс")
        .description("Общий баланс, капитал и изменение за 30 дней.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct NetWorthWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "capital.networth", provider: SnapshotProvider()) { e in
            FamilyReader { family in WidgetShell { NetWorthWidgetView(s: e.snapshot, family: family) } }
        }
        .configurationDisplayName("Капитал")
        .description("Динамика чистого капитала за 30 дней.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct CashflowWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "capital.cashflow", provider: SnapshotProvider()) { e in
            FamilyReader { family in WidgetShell { CashflowWidgetView(s: e.snapshot, family: family) } }
        }
        .configurationDisplayName("Доходы и расходы")
        .description("Доходы, расходы и норма накоплений за месяц.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct AccountsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "capital.accounts", provider: SnapshotProvider()) { e in
            FamilyReader { family in WidgetShell { AccountsWidgetView(s: e.snapshot, family: family) } }
        }
        .configurationDisplayName("Счета")
        .description("Остатки по счетам.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

struct PaymentsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "capital.payments", provider: SnapshotProvider()) { e in
            FamilyReader { family in WidgetShell { PaymentsWidgetView(s: e.snapshot, family: family) } }
        }
        .configurationDisplayName("Платежи")
        .description("Ближайшие сроки по долгам и займам.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

struct DebtsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "capital.debts", provider: SnapshotProvider()) { e in
            WidgetShell { DebtsWidgetView(s: e.snapshot) }
        }
        .configurationDisplayName("Долги")
        .description("Сколько должен я и сколько должны мне.")
        .supportedFamilies([.systemSmall])
    }
}

struct QuickActionsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "capital.actions", provider: SnapshotProvider()) { e in
            FamilyReader { family in WidgetShell { QuickActionsWidgetView(s: e.snapshot, family: family) } }
        }
        .configurationDisplayName("Быстрые действия")
        .description("Расход, доход, перевод и сканер в одно касание.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct AccountWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "capital.account", intent: SelectAccountIntent.self, provider: AccountProvider()) { e in
            WidgetShell { AccountWidgetView(s: e.snapshot, accountID: e.accountID) }
        }
        .configurationDisplayName("Счёт")
        .description("Остаток выбранного счёта.")
        .supportedFamilies([.systemSmall])
    }
}

struct OverviewWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "capital.overview", provider: SnapshotProvider()) { e in
            WidgetShell { OverviewWidgetView(s: e.snapshot) }
        }
        .configurationDisplayName("Обзор")
        .description("Баланс, доходы, расходы, капитал и ближайшие платежи.")
        .supportedFamilies([.systemLarge])
    }
}

/// Передаёт размер виджета во view (сами view общие с приложением и не читают окружение WidgetKit).
struct FamilyReader<Content: View>: View {
    @Environment(\.widgetFamily) private var family
    @ViewBuilder var content: (WidgetFamily) -> Content
    var body: some View { content(family) }
}

// MARK: Экран блокировки

struct NextPaymentLockWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "capital.lock.payment", provider: SnapshotProvider()) { e in
            LockFamilyView(entry: e)
        }
        .configurationDisplayName("Ближайший платёж")
        .description("Срок, сумма и отсчёт до ближайшего платежа по долгу.")
        .supportedFamilies([.accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}

struct LockFamilyView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SnapshotEntry
    var body: some View {
        Group {
            switch family {
            case .accessoryCircular: LockCircularView(s: entry.snapshot, now: entry.date)
            case .accessoryInline: LockInlineView(s: entry.snapshot, now: entry.date)
            default: LockRectangularView(s: entry.snapshot, now: entry.date)
            }
        }
        .containerBackground(for: .widget) { Color.clear }
    }
}

struct NetWorthLockWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "capital.lock.networth", provider: SnapshotProvider()) { e in
            VStack(alignment: .leading, spacing: 1) {
                Label(e.snapshot.tr("Капитал"), systemImage: "chart.line.uptrend.xyaxis").font(.caption.weight(.bold)).widgetAccentable()
                Text(e.snapshot.money(e.snapshot.net, whole: true)).font(.headline).monospacedDigit().privacySensitive()
                Text(e.snapshot.tr("Доходы") + " " + e.snapshot.money(e.snapshot.income, whole: true))
                    .font(.caption2).monospacedDigit().privacySensitive()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .containerBackground(for: .widget) { Color.clear }
            .widgetURL(DeepLink.tab("overview"))
        }
        .configurationDisplayName("Капитал")
        .description("Чистый капитал и доходы месяца.")
        .supportedFamilies([.accessoryRectangular])
    }
}

// MARK: Пункт управления

struct AddEntryControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "capital.control.add") {
            ControlWidgetButton(action: OpenAddEntryIntent()) {
                Label("Добавить операцию", systemImage: "plus.circle.fill")
            }
        }
        .displayName("Добавить операцию")
        .description("Открывает CAPITAL OS на форме новой операции.")
    }
}

struct ScanControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "capital.control.scan") {
            ControlWidgetButton(action: OpenScannerIntent()) {
                Label("Сканер операций", systemImage: "text.viewfinder")
            }
        }
        .displayName("Сканер операций")
        .description("Распознаёт операции с экрана или фото.")
    }
}

// MARK: Live Activity

struct DebtLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: DebtActivityAttributes.self) { context in
            let p = DebtActivityPresentation(attributes: context.attributes, state: context.state)
            DebtActivityLockView(p: p)
                .activityBackgroundTint(Palette.background.opacity(0.6))
                .widgetURL(DeepLink.loan(context.attributes.loanID))
        } dynamicIsland: { context in
            let p = DebtActivityPresentation(attributes: context.attributes, state: context.state)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label { Text(p.money(p.state.remaining)).monospacedDigit() } icon: { Image(systemName: p.symbol).foregroundStyle(p.tint) }
                        .font(.headline)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    DueCountdown(p: p).font(.headline).foregroundStyle(p.tint).multilineTextAlignment(.trailing)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.attributes.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 8) {
                        ProgressView(value: p.state.progress).tint(p.tint)
                        if !p.state.repaid {
                            Link(destination: DeepLink.repay(context.attributes.loanID)) {
                                Label(p.tr("Внести платёж"), systemImage: "plus.circle.fill")
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                                    .background(p.tint.opacity(0.25), in: .capsule)
                            }
                        }
                    }
                }
            } compactLeading: {
                Image(systemName: p.symbol).foregroundStyle(p.tint)
            } compactTrailing: {
                DueCountdown(p: p).monospacedDigit().foregroundStyle(p.tint).frame(maxWidth: 64)
            } minimal: {
                Image(systemName: p.symbol).foregroundStyle(p.tint)
            }
            .widgetURL(DeepLink.loan(context.attributes.loanID))
            .keylineTint(p.tint)
        }
    }
}
