import AppIntents
import SwiftUI
import WidgetKit
import CapitalCore

/// Цветовые темы: круглые образцы системных цветов, как выбор цвета в настройках iPhone.
struct ThemePickerView: View {
    @Environment(AppSettings.self) private var settings

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 18) {
                    ForEach(ColorTheme.allCases) { theme in
                        let c = theme.colors.accent
                        let color = Color(light: c.0, dark: c.1)
                        let selected = settings.colorTheme == theme
                        Button {
                            withAnimation(.smooth) { settings.colorTheme = theme }
                        } label: {
                            VStack(spacing: 8) {
                                ZStack {
                                    Circle().fill(color.gradient).frame(width: 46, height: 46)
                                    if selected {
                                        Circle().strokeBorder(color, lineWidth: 2.5).frame(width: 58, height: 58)
                                        Image(systemName: "checkmark").font(.system(size: 17, weight: .bold)).foregroundStyle(.white)
                                    }
                                }
                                .frame(width: 60, height: 60)
                                Text(settings.tr(theme.title))
                                    .font(.caption.weight(selected ? .semibold : .regular))
                                    .foregroundStyle(selected ? .primary : .secondary)
                                    .lineLimit(1).minimumScaleFactor(0.8)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                .padding(.vertical, 20).padding(.horizontal, 12)
                .lightSurface(radius: 26)
                .glassEffect(.regular, in: .rect(cornerRadius: 26))
                Text(settings.tr("Цвета тем — системные цвета iOS. Светлый или тёмный вид выбирается в настройке «Тема»."))
                    .font(.footnote).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 6)
            }
            .padding(16)
        }
        .tabBarClearance()
        .background(AppBackground())
        .navigationTitle(settings.tr("Цветовая тема"))
    }
}

/// Нижнее меню: какие разделы показывать и в каком порядке (2–5, «Профиль» обязателен).
struct TabBarSettingsView: View {
    @Environment(AppSettings.self) private var settings

    var body: some View {
        List {
            Section {
                ForEach(settings.tabs) { tab in
                    HStack {
                        SettingRow(symbol: tab.symbol, color: Palette.accent, title: settings.tr(tab.title))
                        Spacer()
                        if tab == .profile {
                            Image(systemName: "lock.fill").foregroundStyle(.secondary)
                        } else {
                            Button { remove(tab) } label: { Image(systemName: "minus.circle.fill").foregroundStyle(Palette.danger) }
                                .buttonStyle(.plain)
                                .disabled(settings.tabs.count <= 2)
                                .accessibilityLabel(settings.tr("Убрать"))
                        }
                    }
                }
                .onMove { from, to in
                    var tabs = settings.tabs
                    tabs.move(fromOffsets: from, toOffset: to)
                    settings.tabs = AppTab.normalized(tabs)
                }
            } header: { Text(settings.tr("В меню")) } footer: {
                Text(settings.tr("Перетащите, чтобы поменять порядок. Удерживайте кнопку в нижнем меню, чтобы открыть быстрые действия раздела."))
            }
            let hidden = AppTab.allCases.filter { !settings.tabs.contains($0) }
            if !hidden.isEmpty {
                Section {
                    ForEach(hidden) { tab in
                        Button { add(tab) } label: {
                            HStack {
                                SettingRow(symbol: tab.symbol, color: .gray, title: settings.tr(tab.title))
                                Spacer()
                                Image(systemName: "plus.circle.fill").foregroundStyle(Palette.income)
                            }
                        }
                        .tint(.primary)
                        .disabled(settings.tabs.count >= AppTab.maxTabs)
                    }
                } header: { Text(settings.tr("Можно добавить")) } footer: {
                    if settings.tabs.count >= AppTab.maxTabs { Text(settings.tr("В меню помещается не больше 5 кнопок.")) }
                }
            }
            Section {
                Button(settings.tr("Вернуть по умолчанию")) { settings.tabs = AppTab.defaultTabs }
            }
        }
        .tabBarClearance()
        .environment(\.editMode, .constant(.active))
        .scrollContentBackground(.hidden)
        .background(AppBackground())
        .navigationTitle(settings.tr("Нижнее меню"))
    }

    private func remove(_ tab: AppTab) {
        guard settings.tabs.count > 2 else { return }
        settings.tabs = AppTab.normalized(settings.tabs.filter { $0 != tab })
    }

    private func add(_ tab: AppTab) {
        var tabs = settings.tabs
        tabs.insert(tab, at: max(0, tabs.count - 1))
        settings.tabs = AppTab.normalized(tabs)
    }
}

/// Все виджеты с живыми данными + как их добавить.
struct WidgetGalleryView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(LedgerStore.self) private var store

    var body: some View {
        let s = WidgetSync.makeSnapshot(book: store.book, settings: settings)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                GlassCard {
                    Text(settings.tr("Как добавить")).font(.headline)
                    Text(settings.tr("Домашний экран: удерживайте пустое место → «Изменить» → «Добавить виджет» → CAPITAL OS. Экран блокировки: удерживайте экран блокировки → «Настроить». Пункт управления: смахните вниз от правого угла → «+» → CAPITAL OS."))
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                group(settings.tr("Домашний экран")) {
                    HStack(spacing: 14) {
                        tile(.systemSmall) { BalanceWidgetView(s: s, family: .systemSmall) }
                        tile(.systemSmall) { DebtsWidgetView(s: s) }
                    }
                    HStack(spacing: 14) {
                        tile(.systemSmall) { NetWorthWidgetView(s: s, family: .systemSmall) }
                        tile(.systemSmall) { QuickActionsWidgetView(s: s, family: .systemSmall) }
                    }
                    tile(.systemMedium) { BalanceWidgetView(s: s, family: .systemMedium) }
                    tile(.systemMedium) { CashflowWidgetView(s: s, family: .systemMedium) }
                    tile(.systemMedium) { PaymentsWidgetView(s: s, family: .systemMedium) }
                    tile(.systemMedium) { AccountsWidgetView(s: s, family: .systemMedium) }
                    tile(.systemMedium) { QuickActionsWidgetView(s: s, family: .systemMedium) }
                    tile(.systemLarge) { OverviewWidgetView(s: s) }
                    tile(.systemLarge) { NetWorthWidgetView(s: s, family: .systemLarge) }
                }
                group(settings.tr("Экран блокировки")) {
                    HStack(spacing: 12) {
                        lock(width: 170, height: 72) { LockRectangularView(s: s, now: Date()) }
                        lock(width: 72, height: 72) { LockCircularView(s: s, now: Date()) }
                    }
                    lock(width: 300, height: 26) { LockInlineView(s: s, now: Date()) }
                }
                if let p = s.nextPayment {
                    group("Live Activity") {
                        let state = DebtActivityAttributes.ContentState(
                            remaining: p.remaining, total: p.total, currency: p.currency,
                            due: DayFormat.parse(p.due).flatMap { Calendar.current.date(bySettingHour: 23, minute: 59, second: 0, of: $0) } ?? Date(),
                            repaid: false, masked: settings.maskAmounts, english: settings.isEnglish, themeID: settings.colorTheme.rawValue)
                        DebtActivityLockView(p: DebtActivityPresentation(
                            attributes: DebtActivityAttributes(loanID: p.id, title: p.title, counterparty: p.counterparty, isBorrow: p.isBorrow),
                            state: state))
                        .background(.black.opacity(0.75), in: .rect(cornerRadius: 24))
                        .environment(\.colorScheme, .dark)
                    }
                }
            }
            .padding(16)
        }
        .tabBarClearance()
        .background(AppBackground())
        .navigationTitle(settings.tr("Виджеты"))
    }

    private func group<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.title3.weight(.semibold))
            content()
        }
    }

    /// Плитка виджета в натуральную величину (размеры iPhone 6,1").
    private func tile<C: View>(_ family: WidgetFamily, @ViewBuilder _ content: () -> C) -> some View {
        let size: CGSize = switch family {
        case .systemSmall: CGSize(width: 170, height: 170)
        case .systemMedium: CGSize(width: 364, height: 170)
        default: CGSize(width: 364, height: 382)
        }
        return content()
            .padding(16)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .background(WidgetBackdrop())
            .clipShape(.rect(cornerRadius: 24))
            .shadow(color: .black.opacity(0.15), radius: 10, y: 4)
    }

    private func lock<C: View>(width: CGFloat, height: CGFloat, @ViewBuilder _ content: () -> C) -> some View {
        content()
            .padding(8)
            .frame(width: width, height: height)
            .foregroundStyle(.white)
            .background(.black.opacity(0.55), in: .rect(cornerRadius: 16))
            .environment(\.colorScheme, .dark)
    }
}

/// Siri и «Команды»: что можно сказать и как связать с другими приложениями.
struct SiriSettingsView: View {
    @Environment(AppSettings.self) private var settings

    static let phrases: [(String, String)] = [
        ("Добавь расход в CAPITAL OS", "Сумма, счёт, категория, валюта, дата"),
        ("Запиши доход в CAPITAL OS", "Доход на выбранный счёт"),
        ("Сколько у меня денег в CAPITAL OS", "Баланс, капитал, доходы, расходы, долги"),
        ("Какие платежи в CAPITAL OS", "Ближайшие сроки по долгам"),
        ("Внеси платёж по долгу в CAPITAL OS", "Частичное или полное погашение"),
        ("Добавь долг в CAPITAL OS", "Я должен / мне должны, срок"),
        ("Распознай операции в CAPITAL OS", "Текст SMS, уведомления банка, буфер обмена"),
        ("Сканируй операции в CAPITAL OS", "Камера или фото"),
        ("Экспортируй данные CAPITAL OS", "Файл JSON для других приложений"),
        ("Скрой суммы в CAPITAL OS", "Режим «••••»"),
    ]

    var body: some View {
        List {
            Section {
                ShortcutsLink()
                    .shortcutsLinkStyle(.automaticOutline)
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
            }
            Section {
                ForEach(Self.phrases, id: \.0) { phrase, detail in
                    VStack(alignment: .leading, spacing: 2) {
                        Text("«\(phrase)»").font(.body.weight(.medium))
                        Text(settings.tr(detail)).font(.caption).foregroundStyle(.secondary)
                    }
                }
            } header: { Text(settings.tr("Скажите Siri")) } footer: {
                Text(settings.tr("Фразы Siri пока работают на русском языке."))
            }
            Section {
                Text(settings.tr("В приложении «Команды» действия CAPITAL OS можно связывать с другими приложениями: например, автоматизация «Сообщение от банка» → «Распознать операции из текста» добавит покупку сама, а «Экспорт данных» отдаст файл в Файлы, Почту или Telegram."))
                    .font(.subheadline)
            } header: { Text(settings.tr("Связки с другими приложениями")) }
        }
        .tabBarClearance()
        .scrollContentBackground(.hidden)
        .background(AppBackground())
        .navigationTitle(settings.tr("Siri и Команды"))
    }
}
