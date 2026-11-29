import SwiftUI
import CapitalCore

/// Нижнее меню на Liquid Glass. Касание — переход в раздел, удержание — быстрые действия раздела.
/// Набор и порядок кнопок настраивается в Профиле → «Нижнее меню».
struct GlassTabBar: View {
    @Environment(AppSettings.self) private var settings
    @Environment(AppState.self) private var state
    @Namespace private var selection

    var body: some View {
        GlassEffectContainer(spacing: 6) {
            HStack(spacing: 2) {
                ForEach(settings.tabs) { tab in
                    let selected = state.tab == tab
                    Button {
                        withAnimation(.bouncy(duration: 0.35)) { state.tab = tab }
                    } label: {
                        VStack(spacing: 3) {
                            Image(systemName: tab.symbol)
                                .font(.system(size: 19, weight: .semibold))
                                .symbolVariant(selected ? .fill : .none)
                            Text(settings.tr(tab.title))
                                .font(.system(size: 10, weight: .semibold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        .foregroundStyle(selected ? Palette.accent : Color.primary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background {
                            if selected {
                                Capsule().fill(Palette.accent.opacity(0.16))
                                    .matchedGeometryEffect(id: "selected", in: selection)
                            }
                        }
                        .contentShape(.capsule)
                    }
                    .buttonStyle(.plain)
                    .contextMenu { QuickActions(tab: tab) }
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityHint(settings.tr("Удерживайте для быстрых действий"))
                }
            }
            .padding(5)
            .glassEffect(.regular.interactive(), in: .capsule)
        }
        .sensoryFeedback(.selection, trigger: state.tab) { _, _ in settings.haptics }
    }
}

/// Быстрые действия раздела (меню по удержанию кнопки нижнего меню).
struct QuickActions: View {
    @Environment(AppSettings.self) private var settings
    @Environment(LedgerStore.self) private var store
    @Environment(AppState.self) private var state
    let tab: AppTab

    var body: some View {
        let has = !store.book.accounts.isEmpty
        switch tab {
        case .overview:
            Button { settings.maskAmounts.toggle() } label: {
                Label(settings.tr(settings.maskAmounts ? "Показать суммы" : "Скрыть суммы"), systemImage: settings.maskAmounts ? "eye" : "eye.slash")
            }
            spaceMenu
            Button { state.sheet = .newAccount } label: { Label(settings.tr("Новый счёт"), systemImage: "plus.rectangle.on.rectangle") }
            Button { state.sheet = .scanner } label: { Label(settings.tr("Сканер операций"), systemImage: "text.viewfinder") }
        case .transactions:
            Button { go(.expense, has) } label: { Label(settings.tr("Расход"), systemImage: "minus.circle") }
            Button { go(.income, has) } label: { Label(settings.tr("Доход"), systemImage: "plus.circle") }
            Button { go(.transfer, has) } label: { Label(settings.tr("Перевод"), systemImage: "arrow.left.arrow.right") }
            Button { state.sheet = .scanner } label: { Label(settings.tr("Сканер операций"), systemImage: "text.viewfinder") }
            if !state.accountFilter.isEmpty {
                Button { state.accountFilter = "" } label: { Label(settings.tr("Все счета"), systemImage: "line.3.horizontal.decrease.circle") }
            }
        case .accounts:
            Button { state.sheet = .newAccount } label: { Label(settings.tr("Новый счёт"), systemImage: "plus") }
            Menu {
                ForEach(store.book.accounts) { a in
                    Button(a.name) { state.showAccount(a.id) }
                }
            } label: { Label(settings.tr("Операции по счёту"), systemImage: "list.bullet") }
            spaceMenu
        case .analytics:
            spaceMenu
            Button { state.tab = .analytics } label: { Label(settings.tr("Финансовая аналитика"), systemImage: "chart.bar.xaxis") }
            Button { settings.maskAmounts.toggle() } label: {
                Label(settings.tr(settings.maskAmounts ? "Показать суммы" : "Скрыть суммы"), systemImage: settings.maskAmounts ? "eye" : "eye.slash")
            }
        case .debts:
            Button { state.addEntry(.borrow, obligation: true, hasAccounts: has) } label: { Label(settings.tr("Я должен"), systemImage: "arrow.up.right.circle") }
            Button { state.addEntry(.lend, obligation: true, hasAccounts: has) } label: { Label(settings.tr("Мне должны"), systemImage: "arrow.down.left.circle") }
            let open = store.book.entries.filter { $0.kind.isLoan && Ledger.outstanding($0, in: store.book) > 0 }
            if !open.isEmpty {
                Menu {
                    ForEach(open) { loan in
                        Button(Ledger.title(loan)) { state.addEntry(.repay, loan: loan, hasAccounts: has) }
                    }
                } label: { Label(settings.tr("Внести платёж"), systemImage: "plus.circle") }
            }
        case .profile:
            Picker(selection: Binding(get: { settings.colorTheme }, set: { settings.colorTheme = $0 })) {
                ForEach(ColorTheme.allCases) { Text(settings.tr($0.title)).tag($0) }
            } label: { Label(settings.tr("Цветовая тема"), systemImage: "paintpalette") }
            .pickerStyle(.menu)
            Button { settings.theme = settings.theme == .light ? .dark : .light } label: {
                Label(settings.tr("Переключить тему"), systemImage: settings.theme == .light ? "moon" : "sun.max")
            }
            Button { settings.language = settings.isEnglish ? .ru : .en } label: {
                Label(settings.isEnglish ? "Русский" : "English", systemImage: "globe")
            }
            Button { settings.maskAmounts.toggle() } label: {
                Label(settings.tr(settings.maskAmounts ? "Показать суммы" : "Скрыть суммы"), systemImage: settings.maskAmounts ? "eye" : "eye.slash")
            }
        }
    }

    private var spaceMenu: some View {
        Picker(selection: Binding(get: { state.space }, set: { state.space = $0; state.accountFilter = "" })) {
            Text(settings.tr("Все пространства")).tag("")
            ForEach(store.spaces, id: \.self) { Text($0).tag($0) }
        } label: { Label(settings.tr("Финансовое пространство"), systemImage: "square.stack.3d.up") }
        .pickerStyle(.menu)
    }

    private func go(_ kind: EntryKind, _ has: Bool) { state.addEntry(kind, hasAccounts: has) }
}
