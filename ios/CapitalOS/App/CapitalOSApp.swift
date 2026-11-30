import SwiftUI
import CapitalCore

@main
struct CapitalOSApp: App {
    @State private var settings = AppSettings.shared
    @State private var store = LedgerStore.shared
    @State private var state = AppState.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(settings)
                .environment(store)
                .environment(state)
                .environment(\.locale, settings.locale)
                .preferredColorScheme(settings.colorScheme)
                .tint(Palette.accent)
                .id(settings.colorTheme)
        }
    }
}

/// Корень: разделы, свой стеклянный таб-бар с быстрыми действиями, блокировка, шторка конфиденциальности,
/// переворот экрана вниз (скрыть суммы), синхронизация виджетов и Live Activity, ссылки capitalos://.
struct RootView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(LedgerStore.self) private var store
    @Environment(AppState.self) private var state
    @Environment(\.scenePhase) private var scenePhase
    @State private var locked = false
    @State private var backgroundedAt: Date?
    @State private var visited: Set<AppTab> = [.overview]
    @State private var flipCount = 0
    @State private var barHeight: CGFloat = 96

    var body: some View {
        @Bindable var state = state
        ZStack {
            ZStack {
                ForEach(settings.tabs) { tab in
                    if visited.contains(tab) || state.tab == tab {
                        page(tab)
                            .opacity(state.tab == tab ? 1 : 0)
                            .allowsHitTesting(state.tab == tab)
                            .accessibilityHidden(state.tab != tab)
                    }
                }
            }
            // FIX(iOS-нижнее меню): меню лежит поверх контента, а прокрутка получает явный отступ
            // снизу на его измеренную высоту — иначе последняя карточка уходила под меню на iPhone.
            .environment(\.tabBarClearance, barHeight + 16)
            .overlay(alignment: .bottom) {
                VStack(spacing: 10) {
                    if state.tab == .transactions { AddEntryButton() }
                    GlassTabBar()
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 4)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { barHeight = $0 }
                .animation(.smooth(duration: 0.25), value: state.tab)
            }
            .sheet(item: $state.sheet) { sheet in
                SheetHost(sheet: sheet)
                    .environment(settings).environment(store).environment(state)
                    .environment(\.locale, settings.locale)
            }
            .sensoryFeedback(.success, trigger: store.version) { _, _ in settings.haptics }
            .sensoryFeedback(.impact(weight: .medium), trigger: flipCount) { _, _ in settings.haptics }

            if scenePhase != .active && settings.privacyBlur && !locked {
                PrivacyShield().transition(.opacity)
            }
            if locked {
                LockView(unlock: unlock).transition(.opacity)
            }
        }
        .animation(.smooth(duration: 0.25), value: locked)
        .onChange(of: state.tab) { _, tab in visited.insert(tab) }
        .onChange(of: settings.tabs) { _, tabs in if !tabs.contains(state.tab) { state.tab = tabs.first ?? .profile } }
        .onAppear {
            if settings.biometricLock { locked = true }
            if !settings.tabs.contains(state.tab) { state.tab = settings.tabs.first ?? .profile }
            UIDevice.current.beginGeneratingDeviceOrientationNotifications()
            #if DEBUG
            // Для автоматических снимков экрана в CI: -uiTab profile (тема и язык — через -theme / -language).
            if let tab = UserDefaults.standard.string(forKey: "uiTab") {
                switch tab {
                case "newEntry": state.addEntry(hasAccounts: true)
                case "widgets": state.tab = .profile; state.debugScreen = "widgets"
                case "tabs": state.tab = .profile; state.debugScreen = "tabs"
                case "themes": state.tab = .profile; state.debugScreen = "themes"
                case "scan": state.sheet = .scanner
                default: if let t = AppTab(rawValue: tab) { visited.insert(t); state.tab = t }
                }
            }
            #endif
        }
        .onOpenURL { url in state.open(url, store: store) }
        .onReceive(NotificationCenter.default.publisher(for: PendingAction.notification)) { _ in consumePending() }
        .onReceive(NotificationCenter.default.publisher(for: UIDevice.orientationDidChangeNotification)) { _ in
            // Перевернули экраном вниз — скрыть/показать суммы.
            guard settings.flipToHide, scenePhase == .active, UIDevice.current.orientation == .faceDown else { return }
            settings.maskAmounts.toggle()
            flipCount += 1
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background:
                backgroundedAt = Date()
                MotionManager.shared.stop()
            case .active:
                if settings.biometricLock, let since = backgroundedAt,
                   Date().timeIntervalSince(since) >= Double(settings.autoLock.rawValue) {
                    locked = true
                }
                backgroundedAt = nil
                if settings.parallax { MotionManager.shared.start() }
                consumePending()
                syncSystem()
            default: break
            }
        }
        .onChange(of: settings.parallax) { _, on in if on { MotionManager.shared.start() } else { MotionManager.shared.stop() } }
        .onChange(of: settings.maskAmounts) { syncSystem() }
        .onChange(of: settings.baseCurrency) { syncSystem() }
        .onChange(of: settings.language) { syncSystem() }
        .onChange(of: settings.liveActivities) { syncSystem() }
        .task(id: store.version) {
            syncSystem()
            await DebtReminders.reschedule(book: store.book, settings: settings)
        }
    }

    @ViewBuilder private func page(_ tab: AppTab) -> some View {
        switch tab {
        case .overview: OverviewView()
        case .transactions: TransactionsView()
        case .accounts: NavigationStack { AccountsView() }
        case .analytics: AnalyticsView()
        case .debts: DebtsView()
        case .profile: ProfileView()
        }
    }

    private func consumePending() {
        if let url = PendingAction.take() { state.open(url, store: store) }
    }

    /// Виджеты и Live Activity получают свежие данные после любого изменения.
    private func syncSystem() {
        WidgetSync.update(book: store.book, settings: settings)
        Task { await LiveActivityManager.sync(book: store.book, settings: settings) }
    }

    private func unlock() {
        Task {
            if await Biometrics.authenticate(reason: settings.tr("Разблокируйте CAPITAL OS")) { locked = false }
        }
    }
}

/// Плавающая кнопка «Добавить операцию» над нижним меню — только в разделе «Операции».
struct AddEntryButton: View {
    @Environment(AppSettings.self) private var settings
    @Environment(LedgerStore.self) private var store
    @Environment(AppState.self) private var state

    var body: some View {
        Button {
            state.addEntry(hasAccounts: !store.book.accounts.isEmpty)
        } label: {
            Label(settings.tr("Добавить операцию"), systemImage: "plus.circle.fill")
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
        }
        .buttonStyle(.plain)
        .foregroundStyle(Palette.accent)
        .glassEffect(.regular.interactive(), in: .capsule)
        .contextMenu { QuickActions(tab: .transactions) }
        .transition(.move(edge: .bottom).combined(with: .opacity))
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
        case .scanner: ScannerView()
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
