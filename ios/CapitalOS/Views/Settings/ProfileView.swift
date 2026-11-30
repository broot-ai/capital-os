import SwiftUI
import UniformTypeIdentifiers
import CapitalCore

/// Профиль и полные настройки.
struct ProfileView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(LedgerStore.self) private var store
    @Environment(AppState.self) private var state
    @State private var path: [String] = []

    var body: some View {
        @Bindable var settings = settings
        NavigationStack(path: $path) {
            List {
                Section { ProfileHeader() }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())

                Section(settings.tr("Финансы")) {
                    NavigationLink { BaseCurrencyView() } label: {
                        SettingRow(symbol: "dollarsign.arrow.circlepath", color: Palette.teal, title: settings.tr("Основная валюта"),
                                   value: settings.baseCurrency.currency.rawValue)
                    }
                    NavigationLink { AccountsView() } label: {
                        SettingRow(symbol: "wallet.bifold", color: Palette.accent, title: settings.tr("Счета и кошельки"),
                                   value: "\(store.book.accounts.count)")
                    }
                }

                Section(settings.tr("Внешний вид")) {
                    Picker(selection: $settings.theme) {
                        Text(settings.tr("Как в системе")).tag(AppSettings.Theme.system)
                        Text(settings.tr("Светлая")).tag(AppSettings.Theme.light)
                        Text(settings.tr("Тёмная")).tag(AppSettings.Theme.dark)
                    } label: { SettingRow(symbol: "circle.lefthalf.filled", color: Palette.blue, title: settings.tr("Тема")) }
                    NavigationLink(value: "themes") {
                        SettingRow(symbol: "paintpalette", color: Palette.accent, title: settings.tr("Цветовая тема"),
                                   value: settings.tr(settings.colorTheme.title))
                    }
                    NavigationLink(value: "tabs") {
                        SettingRow(symbol: "dock.rectangle", color: Palette.teal, title: settings.tr("Нижнее меню"),
                                   value: "\(settings.tabs.count)")
                    }
                    Toggle(isOn: $settings.parallax) {
                        SettingRow(symbol: "move.3d", color: Palette.blue, title: settings.tr("Эффект параллакса"))
                    }
                    Picker(selection: $settings.language) {
                        Text(settings.tr("Как в системе")).tag(AppSettings.Language.system)
                        Text("Русский").tag(AppSettings.Language.ru)
                        Text("English").tag(AppSettings.Language.en)
                    } label: { SettingRow(symbol: "globe", color: Palette.gold, title: settings.tr("Язык")) }
                    Toggle(isOn: $settings.haptics) {
                        SettingRow(symbol: "hand.tap", color: Palette.expense, title: settings.tr("Тактильный отклик"))
                    }
                }

                Section {
                    Toggle(isOn: $settings.maskAmounts) {
                        SettingRow(symbol: "eye.slash", color: Palette.accent, title: settings.tr("Скрыть суммы"))
                    }
                    Toggle(isOn: $settings.flipToHide) {
                        SettingRow(symbol: "iphone.gen3.radiowaves.left.and.right", color: Palette.expense,
                                   title: settings.tr("Скрывать суммы переворотом экрана вниз"))
                    }
                    Toggle(isOn: Binding(get: { settings.biometricLock }, set: { enable in toggleLock(enable) })) {
                        SettingRow(symbol: Biometrics.symbol, color: Palette.teal, title: settings.tr(lockTitle))
                    }
                    .disabled(Biometrics.kind == .none)
                    if settings.biometricLock {
                        Picker(selection: $settings.autoLock) {
                            ForEach(AppSettings.AutoLock.allCases) { Text(settings.tr($0.label)).tag($0) }
                        } label: { SettingRow(symbol: "timer", color: Palette.blue, title: settings.tr("Автоблокировка")) }
                    }
                    Toggle(isOn: $settings.privacyBlur) {
                        SettingRow(symbol: "rectangle.on.rectangle.slash", color: Palette.gold, title: settings.tr("Скрывать в переключателе приложений"))
                    }
                } header: { Text(settings.tr("Конфиденциальность")) } footer: {
                    Text(settings.tr("Данные хранятся только на этом устройстве в зашифрованном хранилище iOS."))
                }

                Section {
                    Toggle(isOn: Binding(get: { settings.debtReminders }, set: { enable in toggleReminders(enable) })) {
                        SettingRow(symbol: "bell.badge", color: Palette.danger, title: settings.tr("Напоминания о сроках долгов"))
                    }
                    if settings.debtReminders {
                        Stepper(value: $settings.reminderDaysBefore, in: 0...14) {
                            SettingRow(symbol: "calendar", color: Palette.blue, title: settings.tr("Напомнить заранее"),
                                       value: daysLabel(settings.reminderDaysBefore))
                        }
                        Picker(selection: $settings.reminderHour) {
                            ForEach(6..<23) { Text(String(format: "%02d:00", $0)).tag($0) }
                        } label: { SettingRow(symbol: "clock", color: Palette.gold, title: settings.tr("Время напоминания")) }
                    }
                    Toggle(isOn: $settings.liveActivities) {
                        SettingRow(symbol: "livephoto", color: Palette.accent, title: settings.tr("Live Activity для сроков"))
                    }
                } header: { Text(settings.tr("Уведомления")) } footer: {
                    Text(settings.tr("Live Activity появляется на экране блокировки и в Dynamic Island за 3 дня до срока долга и показывает остаток и отсчёт времени."))
                }

                Section(settings.tr("Виджеты, Siri и сканер")) {
                    NavigationLink(value: "widgets") {
                        SettingRow(symbol: "square.grid.3x3.square", color: Palette.teal, title: settings.tr("Виджеты"))
                    }
                    NavigationLink(value: "siri") {
                        SettingRow(symbol: "waveform", color: Palette.accent, title: settings.tr("Siri и Команды"))
                    }
                    Button { state.sheet = .scanner } label: {
                        SettingRow(symbol: "text.viewfinder", color: Palette.blue, title: settings.tr("Сканер операций"))
                    }
                    .tint(.primary)
                }
                .onChange(of: settings.reminderDaysBefore) { reschedule() }
                .onChange(of: settings.reminderHour) { reschedule() }

                DataSection()

                Section {
                    SettingRow(symbol: "icloud.slash", color: .gray, title: settings.tr("Облачная синхронизация"), value: settings.tr("Не подключена"))
                } footer: {
                    Text(settings.tr("Синхронизация через Supabase появится после подключения облачного проекта. Сейчас перенести данные между устройствами и веб-версией можно через экспорт и импорт."))
                }

                Section(settings.tr("О приложении")) {
                    LabeledContent(settings.tr("Версия"), value: "CAPITAL OS \(Bundle.main.shortVersion) (\(Bundle.main.buildNumber))")
                    LabeledContent(settings.tr("Финансовое ядро"), value: settings.tr("Совместимо с веб-версией"))
                    Link(destination: URL(string: "https://github.com/broot-ai/capital-os")!) {
                        Label(settings.tr("Исходный код"), systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                }
            }
            .tabBarClearance()
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .navigationTitle(settings.tr("Профиль"))
            .navigationDestination(for: String.self) { screen in
                switch screen {
                case "themes": ThemePickerView()
                case "tabs": TabBarSettingsView()
                case "widgets": WidgetGalleryView()
                default: SiriSettingsView()
                }
            }
            .onAppear {
                if let screen = state.debugScreen { path = [screen]; state.debugScreen = nil }
            }
        }
    }

    private var lockTitle: String {
        switch Biometrics.kind {
        case .faceID: "Блокировка Face ID"
        case .touchID: "Блокировка Touch ID"
        case .opticID: "Блокировка Optic ID"
        default: "Блокировка кодом-паролем"
        }
    }

    private func daysLabel(_ n: Int) -> String {
        n == 0 ? settings.tr("В день срока") : "\(n) " + settings.tr(n == 1 ? "день" : (2...4).contains(n) ? "дня" : "дней")
    }

    private func toggleLock(_ enable: Bool) {
        Task {
            // Включение и выключение подтверждаются биометрией — чтобы защиту не снял посторонний.
            if await Biometrics.authenticate(reason: settings.tr("Подтвердите изменение блокировки")) { settings.biometricLock = enable }
        }
    }

    private func toggleReminders(_ enable: Bool) {
        Task {
            if enable { settings.debtReminders = await DebtReminders.requestPermission() } else { settings.debtReminders = false }
            reschedule()
        }
    }

    private func reschedule() {
        Task { await DebtReminders.reschedule(book: store.book, settings: settings) }
    }
}

struct ProfileHeader: View {
    @Environment(AppSettings.self) private var settings
    @Environment(LedgerStore.self) private var store

    var body: some View {
        let s = Ledger.summarize(store.book)
        VStack(spacing: 14) {
            HStack(spacing: 14) {
                Image(systemName: "person.crop.circle.fill")
                    .font(.system(size: 46))
                    .foregroundStyle(Palette.accent)
                    .frame(width: 64, height: 64)
                    .glassEffect(.regular.interactive(), in: .circle)
                VStack(alignment: .leading, spacing: 3) {
                    Text(settings.tr("Локальный профиль")).font(.title3.weight(.semibold))
                    Text(settings.tr("Данные на этом iPhone")).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
            }
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    stat(settings.tr("Счета"), "\(store.book.accounts.count)")
                    stat(settings.tr("Операции"), "\(store.book.entries.count)")
                    stat(settings.tr("Капитал"), settings.money(s.net, whole: true))
                }
            }
        }
        .padding(18)
        .lightSurface(radius: 28)
        .glassEffect(.regular.tint(Palette.accent.opacity(0.12)), in: .rect(cornerRadius: 28))
        .padding(.vertical, 6)
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(spacing: 4) {
            AmountText(text: value, font: .headline)
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .lightSurface(radius: 16)
        .glassEffect(.regular, in: .rect(cornerRadius: 16))
    }
}

struct SettingRow: View {
    let symbol: String
    let color: Color
    let title: String
    var value: String? = nil

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(color.gradient, in: .rect(cornerRadius: 7))
            Text(title)
            if let value {
                Spacer()
                Text(value).foregroundStyle(.secondary).monospacedDigit()
            }
        }
    }
}

/// Данные: экспорт, импорт (в том числе из веб-версии), демо-данные, сброс.
struct DataSection: View {
    @Environment(AppSettings.self) private var settings
    @Environment(LedgerStore.self) private var store
    @State private var importing = false
    @State private var pendingImport: Data?
    @State private var confirmReset = false
    @State private var confirmDemo = false
    @State private var message: String?

    var body: some View {
        Section {
            ShareLink(item: ExportFile(book: store.book, version: store.version, base: settings.baseCurrency),
                      preview: SharePreview("CAPITAL OS · JSON", image: Image(systemName: "doc.text"))) {
                SettingRow(symbol: "square.and.arrow.up", color: Palette.teal, title: settings.tr("Экспорт данных (JSON)"))
            }
            Button { importing = true } label: {
                SettingRow(symbol: "square.and.arrow.down", color: Palette.blue, title: settings.tr("Импорт из файла"))
            }
            Button { confirmDemo = true } label: {
                SettingRow(symbol: "sparkles", color: Palette.gold, title: settings.tr("Загрузить демо-данные"))
            }
            Button(role: .destructive) { confirmReset = true } label: {
                SettingRow(symbol: "trash", color: Palette.danger, title: settings.tr("Сбросить финансовые данные"))
            }
        } header: { Text(settings.tr("Данные")) } footer: {
            Text(settings.tr("Импорт принимает файл экспорта CAPITAL OS из приложения или веб-версии и заменяет текущие данные."))
        }
        .tint(.primary)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            guard case let .success(url) = result else { return }
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            pendingImport = try? Data(contentsOf: url)
            if pendingImport == nil { message = "Файл не распознан" }
        }
        .confirmationDialog(settings.tr("Заменить данные из файла?"), isPresented: Binding(get: { pendingImport != nil }, set: { if !$0 { pendingImport = nil } }), titleVisibility: .visible) {
            Button(settings.tr("Заменить"), role: .destructive) {
                guard let data = pendingImport else { return }
                do {
                    let file = try store.importExport(data)
                    settings.baseCurrency = file.baseCurrency
                    message = "Данные импортированы"
                } catch { message = (error as? LedgerError)?.key ?? "Файл не распознан" }
                pendingImport = nil
            }
        } message: { Text(settings.tr("Текущие счета и операции будут заменены данными из файла.")) }
        .confirmationDialog(settings.tr("Загрузить демо-данные?"), isPresented: $confirmDemo, titleVisibility: .visible) {
            Button(settings.tr("Заменить"), role: .destructive) { run { try store.loadDemo() } }
        } message: { Text(settings.tr("Текущие счета и операции будут заменены демонстрационными.")) }
        .confirmationDialog(settings.tr("Сбросить финансовые данные?"), isPresented: $confirmReset, titleVisibility: .visible) {
            Button(settings.tr("Удалить все финансовые данные"), role: .destructive) { run { try store.reset() } }
        } message: { Text(settings.tr("Отменить сброс невозможно. Язык, тема и основная валюта сохранятся.")) }
        .alert(settings.tr(message ?? ""), isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK") { message = nil }
        }
    }

    private func run(_ action: () throws -> Void) {
        do { try action() } catch { message = (error as? LedgerError)?.key ?? error.localizedDescription }
    }
}

/// Файл экспорта для системного меню «Поделиться». JSON формируется только при отправке.
struct ExportFile: Transferable {
    let book: Book
    let version: Int
    let base: BaseCurrencySetting

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { file in
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            return try encoder.encode(CapitalExport(book: file.book, bookVersion: file.version, baseCurrency: file.base))
        }
        .suggestedFileName("capital-os-\(Money.localDate()).json")
    }
}

/// Основная валюта отображения и курс EUR → валюта.
struct BaseCurrencyView: View {
    @Environment(AppSettings.self) private var settings
    @State private var currency: Currency = .EUR
    @State private var rate = RateInput()
    @State private var error: String?
    @State private var saved = false

    var body: some View {
        Form {
            Section {
                Picker(settings.tr("Основная валюта"), selection: $currency) {
                    ForEach(Currency.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.navigationLink)
            } footer: {
                Text(settings.tr("Учёт ведётся в EUR. Основная валюта — только для отображения сумм."))
            }
            if currency != .EUR {
                RateSection(from: .EUR, to: currency, asOf: Money.localDate(), input: $rate).id(currency)
            }
            Section {
                Button(settings.tr("Сохранить")) { save() }.buttonStyle(.glassProminent).frame(maxWidth: .infinity)
            }
            .listRowBackground(Color.clear)
        }
        .tabBarClearance()
        .navigationTitle(settings.tr("Основная валюта"))
        .onAppear {
            currency = settings.baseCurrency.currency
            if currency != .EUR {
                let q = settings.baseCurrency.quote
                rate = RateInput(rate: Money.editableString(q.rate, decimals: 6), date: AppSettings.dayParser.date(from: q.date) ?? Date(), source: q.source)
            }
        }
        .alert(settings.tr(error ?? ""), isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("OK") { error = nil } }
        .sensoryFeedback(.success, trigger: saved)
    }

    private func save() {
        do {
            let quote = currency == .EUR
                ? RateQuote(rate: Money.rateOne, date: Money.localDate(), source: "1:1")
                : try rate.quote(asOf: Money.localDate())
            settings.baseCurrency = BaseCurrencySetting(currency: currency, quote: quote)
            saved.toggle()
        } catch {
            self.error = (error as? LedgerError)?.key ?? error.localizedDescription
        }
    }
}

extension Bundle {
    var shortVersion: String { infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0" }
    var buildNumber: String { infoDictionary?["CFBundleVersion"] as? String ?? "1" }
}
