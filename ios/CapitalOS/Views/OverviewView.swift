import SwiftUI
import Charts
import CapitalCore

/// Обзор: общий баланс, доходы/расходы за период, динамика капитала, счета, ближайшие платежи.
struct OverviewView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(LedgerStore.self) private var store
    @Environment(AppState.self) private var state
    @State private var period = 2

    static let periods = ["Сегодня", "7 дней", "Этот месяц", "Этот год", "Всё время"]
    static let captions = ["За сегодня", "За последние 7 дней", "За текущий месяц", "За текущий год", "За всё время"]

    private var periodStart: String {
        let today = Money.localDate()
        let week = Money.localDate(Calendar.current.date(byAdding: .day, value: -6, to: Date()) ?? Date())
        return [today, week, String(today.prefix(7)) + "-01", String(today.prefix(4)) + "-01-01", ""][period]
    }

    var body: some View {
        let summary = Ledger.summarize(store.book, space: state.space, from: periodStart)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let error = store.loadError { LoadErrorBanner(message: error) }
                    balanceCard(summary).parallax(7, tilt: true)
                    periodPicker
                    GlassEffectContainer(spacing: 12) {
                        HStack(spacing: 12) {
                            KPITile(title: settings.tr("Доходы"), value: settings.money(summary.income, whole: true),
                                    symbol: "arrow.down.left", color: Palette.income, caption: settings.tr(Self.captions[period]))
                            KPITile(title: settings.tr("Расходы"), value: settings.money(summary.expense, whole: true),
                                    symbol: "arrow.up.right", color: Palette.expense, caption: settings.tr(Self.captions[period]))
                        }
                    }
                    .parallax(4)
                    NetWorthCard().parallax(3)
                    accountsCard.parallax(2)
                    upcomingCard.parallax(2)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .tabBarClearance()
            .background(AppBackground())
            .navigationTitle(settings.tr("Обзор финансов"))
            .toolbar { MainToolbar() }
        }
    }

    private func balanceCard(_ s: Summary) -> some View {
        GlassCard(padding: 22, radius: 30, tint: Palette.accent) {
            HStack(spacing: 10) {
                IconTile(symbol: "wallet.bifold", color: Palette.accent, size: 34)
                Text(settings.tr("Общий баланс")).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                Spacer()
                Menu {
                    Picker(settings.tr("Финансовое пространство"), selection: Binding(get: { state.space }, set: {
                        state.space = $0
                        state.accountFilter = ""
                    })) {
                        Text(settings.tr("Все пространства")).tag("")
                        ForEach(store.spaces, id: \.self) { Text($0).tag($0) }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(state.space.isEmpty ? settings.tr("Все пространства") : state.space)
                        Image(systemName: "chevron.up.chevron.down").imageScale(.small)
                    }
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .glassEffect(.regular.interactive(), in: .capsule)
                }
                .foregroundStyle(.secondary)
            }
            AmountText(text: settings.money(s.cash, whole: true), font: .system(size: 40, weight: .bold, design: .rounded))
            HStack(spacing: 14) {
                Label { AmountText(text: settings.money(s.net, whole: true), font: .subheadline.weight(.semibold)) } icon: {
                    Image(systemName: "chart.line.uptrend.xyaxis").foregroundStyle(Palette.teal)
                }
                Text(settings.tr("Чистый капитал")).font(.caption).foregroundStyle(.secondary)
            }
            if settings.baseCurrency.currency != .EUR {
                Text(settings.tr("Курс на") + " " + settings.date(settings.baseCurrency.quote.date)
                     + (settings.baseCurrency.quote.date < Money.localDate() ? " · " + settings.tr("Используется предыдущий курс") : ""))
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
    }

    /// Период — стеклянные «пилюли»; выбранная подсвечена акцентом.
    private var periodPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    ForEach(Self.periods.indices, id: \.self) { i in
                        Button {
                            withAnimation(.bouncy(duration: 0.3)) { period = i }
                        } label: {
                            Text(settings.tr(Self.periods[i]))
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .foregroundStyle(period == i ? Color.white : Color.primary)
                        }
                        .buttonStyle(.plain)
                        .glassEffect(period == i ? Glass.regular.tint(Palette.accent).interactive() : Glass.regular.interactive(), in: .capsule)
                        .accessibilityAddTraits(period == i ? .isSelected : [])
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .scrollClipDisabled()
        .accessibilityLabel(settings.tr("Период обзора"))
    }

    private var accountsCard: some View {
        let accounts = store.accounts(in: state.space)
        let balances = Ledger.balances(store.book)
        return GlassCard {
            HStack {
                SectionTitle(title: settings.tr("Мои счета"), trailing: "\(accounts.count)")
                Button { state.sheet = .newAccount } label: { Image(systemName: "plus") }
                    .buttonStyle(.glass)
                    .accessibilityLabel(settings.tr("Создать счёт"))
            }
            if accounts.isEmpty { EmptyHint(text: settings.tr("Добавьте первый счёт.")) }
            ForEach(Array(accounts.enumerated()), id: \.element.id) { i, account in
                Button { state.showAccount(account.id) } label: {
                    AccountRow(account: account, balance: balances[account.id] ?? 0, index: i)
                }
                .buttonStyle(.plain)
                if i < accounts.count - 1 { Divider().opacity(0.4) }
            }
        }
    }

    private var upcomingCard: some View {
        let loans = store.entries(in: state.space)
            .filter { $0.kind == .borrow && !$0.due.isEmpty && Ledger.outstanding($0, in: store.book) > 0 }
            .sorted { $0.due < $1.due }
            .prefix(3)
        return GlassCard {
            SectionTitle(title: settings.tr("Предстоящие платежи"))
            if loans.isEmpty { EmptyHint(text: settings.tr("Платежей со сроком пока нет.")) }
            ForEach(Array(loans)) { loan in
                Button { state.sheet = .detail(loan) } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(Ledger.title(loan)).font(.body.weight(.medium))
                            Text((loan.due < Money.localDate() ? settings.tr("Просрочен · ") : "") + settings.date(loan.due))
                                .font(.caption).foregroundStyle(loan.due < Money.localDate() ? Palette.danger : .secondary)
                        }
                        Spacer()
                        AmountText(text: settings.money(Ledger.outstanding(loan, in: store.book), Ledger.entryCurrency(loan, in: store.book)))
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct KPITile: View {
    let title: String
    let value: String
    let symbol: String
    let color: Color
    let caption: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                IconTile(symbol: symbol, color: color, size: 28)
                Text(title).font(.subheadline.weight(.medium))
            }
            AmountText(text: value, font: .title3.weight(.bold))
            Text(caption).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .lightSurface(radius: 22)
        .glassEffect(.regular, in: .rect(cornerRadius: 22))
    }
}

struct AccountRow: View {
    @Environment(AppSettings.self) private var settings
    let account: Account
    let balance: Int
    let index: Int
    static let symbols = ["creditcard", "building.columns", "briefcase", "wallet.bifold"]

    var body: some View {
        HStack(spacing: 12) {
            IconTile(symbol: Self.symbols[index % 4], color: Palette.chart[index % 4])
            VStack(alignment: .leading, spacing: 2) {
                Text(account.name).font(.body.weight(.medium)).lineLimit(1)
                Text("\(account.space) · \(account.currency.rawValue)").font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            AmountText(text: settings.money(balance, account.currency), color: balance < 0 ? Palette.danger : .primary)
        }
        .contentShape(.rect)
    }
}

struct LoadErrorBanner: View {
    @Environment(AppSettings.self) private var settings
    @Environment(AppState.self) private var state
    let message: String

    var body: some View {
        GlassCard(tint: Palette.danger) {
            Label(settings.tr(message), systemImage: "exclamationmark.triangle.fill").foregroundStyle(Palette.danger)
            Text(settings.tr("Данные можно сбросить в профиле.")).font(.caption).foregroundStyle(.secondary)
            Button(settings.tr("Открыть профиль")) { state.tab = .profile }.buttonStyle(.glass)
        }
    }
}

/// Верхняя панель разделов: меню слева (пространство, счета, сканер, тема, язык, настройки)
/// и кнопка скрытия сумм справа.
struct MainToolbar: ToolbarContent {
    @Environment(AppSettings.self) private var settings
    @Environment(LedgerStore.self) private var store
    @Environment(AppState.self) private var state

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Menu {
                Section(settings.tr("Финансовое пространство")) {
                    Picker(settings.tr("Финансовое пространство"), selection: Binding(get: { state.space }, set: {
                        state.space = $0
                        state.accountFilter = ""
                    })) {
                        Text(settings.tr("Все пространства")).tag("")
                        ForEach(store.spaces, id: \.self) { Text($0).tag($0) }
                    }
                }
                Section {
                    NavigationLink { AccountsView() } label: { Label(settings.tr("Счета и кошельки"), systemImage: "wallet.bifold") }
                    Button { state.sheet = .newAccount } label: { Label(settings.tr("Новый счёт"), systemImage: "plus.rectangle.on.rectangle") }
                    Button { state.sheet = .scanner } label: { Label(settings.tr("Сканер операций"), systemImage: "text.viewfinder") }
                }
                Section {
                    Button { settings.theme = settings.theme == .light ? .dark : .light } label: {
                        Label(settings.tr("Переключить тему"), systemImage: settings.theme == .light ? "moon" : "sun.max")
                    }
                    Button { settings.language = settings.isEnglish ? .ru : .en } label: {
                        Label(settings.isEnglish ? "Русский" : "English", systemImage: "globe")
                    }
                    Button { state.tab = .profile } label: { Label(settings.tr("Настройки профиля"), systemImage: "gearshape") }
                }
            } label: {
                Image(systemName: "line.3.horizontal")
            }
            .accessibilityLabel(settings.tr("Открыть меню"))
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                withAnimation(.smooth) { settings.maskAmounts.toggle() }
            } label: {
                Image(systemName: settings.maskAmounts ? "eye.slash" : "eye")
                    .contentTransition(.symbolEffect(.replace))
            }
            .accessibilityLabel(settings.tr("Скрыть или показать суммы"))
        }
    }
}
