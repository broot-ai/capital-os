import SwiftUI
import CapitalCore

@main
struct CapitalOSApp: App {
    @State private var settings = AppSettings()
    @State private var store = LedgerStore()
    @State private var state = AppState()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(settings)
                .environment(store)
                .environment(state)
                .environment(\.locale, settings.locale)
                .preferredColorScheme(settings.colorScheme)
                .tint(Palette.accent)
        }
    }
}

/// Корень: вкладки с Liquid Glass, плавающая кнопка «Добавить», блокировка и шторка конфиденциальности.
struct RootView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(LedgerStore.self) private var store
    @Environment(AppState.self) private var state
    @Environment(\.scenePhase) private var scenePhase
    @State private var locked = false
    @State private var backgroundedAt: Date?

    var body: some View {
        @Bindable var state = state
        ZStack {
            TabView(selection: $state.tab) {
                Tab(settings.tr("Обзор"), systemImage: "square.grid.2x2", value: AppTab.overview) { OverviewView() }
                Tab(settings.tr("Операции"), systemImage: "arrow.left.arrow.right", value: AppTab.transactions) { TransactionsView() }
                Tab(settings.tr("Аналитика"), systemImage: "chart.bar.xaxis", value: AppTab.analytics) { AnalyticsView() }
                Tab(settings.tr("Долги"), systemImage: "hand.raised.fingers.spread", value: AppTab.debts) { DebtsView() }
                Tab(settings.tr("Профиль"), systemImage: "person.crop.circle", value: AppTab.profile) { ProfileView() }
            }
            .tabBarMinimizeBehavior(.onScrollDown)
            .tabViewBottomAccessory {
                Button {
                    state.addEntry(hasAccounts: !store.book.accounts.isEmpty)
                } label: {
                    Label(settings.tr("Добавить операцию"), systemImage: "plus.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .tint(Palette.accent)
            }
            .sheet(item: $state.sheet) { sheet in
                SheetHost(sheet: sheet)
                    .environment(settings).environment(store).environment(state)
                    .environment(\.locale, settings.locale)
            }
            .sensoryFeedback(.success, trigger: store.version) { _, _ in settings.haptics }

            if scenePhase != .active && settings.privacyBlur && !locked {
                PrivacyShield().transition(.opacity)
            }
            if locked {
                LockView(unlock: unlock).transition(.opacity)
            }
        }
        .animation(.smooth(duration: 0.25), value: locked)
        .onAppear {
            if settings.biometricLock { locked = true }
            #if DEBUG
            // Для автоматических снимков экрана в CI: -uiTab profile (тема и язык — через -theme / -language).
            switch UserDefaults.standard.string(forKey: "uiTab") {
            case "transactions": state.tab = .transactions
            case "analytics": state.tab = .analytics
            case "debts": state.tab = .debts
            case "profile": state.tab = .profile
            case "newEntry": state.addEntry(hasAccounts: true)
            default: break
            }
            #endif
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background:
                backgroundedAt = Date()
            case .active:
                if settings.biometricLock, let since = backgroundedAt,
                   Date().timeIntervalSince(since) >= Double(settings.autoLock.rawValue) {
                    locked = true
                }
                backgroundedAt = nil
            default: break
            }
        }
        .task(id: store.version) { await DebtReminders.reschedule(book: store.book, settings: settings) }
    }

    private func unlock() {
        Task {
            if await Biometrics.authenticate(reason: settings.tr("Разблокируйте CAPITAL OS")) { locked = false }
        }
    }
}

struct SheetHost: View {
    let sheet: AppSheet
    var body: some View {
        switch sheet {
        case let .newEntry(kind, loan, obligation): EntryFormView(kind: kind, loan: loan, obligation: obligation)
        case let .editEntry(entry): EntryFormView(entry: entry)
        case let .detail(entry): EntryDetailView(entry: entry)
        case .newAccount: AccountFormView()
        }
    }
}

struct PrivacyShield: View {
    var body: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial).ignoresSafeArea()
            BrandMark().scaleEffect(1.4)
        }
    }
}

struct LockView: View {
    @Environment(AppSettings.self) private var settings
    let unlock: () -> Void

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 28) {
                BrandMark().scaleEffect(1.5)
                Text(settings.tr("Данные защищены")).font(.title3.weight(.semibold))
                Button(action: unlock) {
                    Label(settings.tr("Разблокировать"), systemImage: Biometrics.symbol)
                        .font(.headline)
                        .padding(.horizontal, 8)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
            }
        }
        .onAppear(perform: unlock)
    }
}
