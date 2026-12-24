import PhotosUI
import SwiftUI
import Vision
import VisionKit
import CapitalCore

/// ИИ-сканер операций: камера (живое распознавание текста с другого экрана, чека, выписки),
/// скриншот/фото или текст из буфера обмена → Apple Intelligence на устройстве → проверка → добавление.
struct ScannerView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(LedgerStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    enum Phase: Equatable { case capture, analyzing, review }
    @State private var phase: Phase = .capture
    @State private var liveText: [String] = []
    @State private var photo: PhotosPickerItem?
    @State private var drafts: [Row] = []
    @State private var accountID = ""
    @State private var message: String?
    @State private var saving = false

    struct Row: Identifiable, Equatable {
        var draft: QuickEntryService.Draft
        var include: Bool
        var duplicate: Bool
        var amountText: String
        var id: UUID { draft.id }
    }

    private var cameraAvailable: Bool { DataScannerViewController.isSupported && DataScannerViewController.isAvailable }
    private var account: Account? { store.book.account(accountID) ?? store.book.accounts.first }

    var body: some View {
        NavigationStack {
            Group {
                switch phase {
                case .capture: capture
                case .analyzing: analyzing
                case .review: review
                }
            }
            .navigationTitle(settings.tr("Сканер операций"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(settings.tr("Закрыть"), role: .cancel) { dismiss() } }
                if phase == .review {
                    ToolbarItem(placement: .primaryAction) {
                        Button(settings.tr("Заново")) { withAnimation { phase = .capture; drafts = [] } }
                    }
                }
            }
            .alert(settings.tr(message ?? ""), isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK") { message = nil }
            }
        }
        .presentationDetents([.large])
        .onChange(of: photo) { _, item in
            guard let item else { return }
            Task { await analyzePhoto(item) }
        }
    }

    // MARK: Съёмка

    private var capture: some View {
        ZStack(alignment: .bottom) {
            if cameraAvailable {
                LiveTextScanner(lines: $liveText).ignoresSafeArea()
            } else {
                AppBackground()
                VStack(spacing: 12) {
                    Image(systemName: "text.viewfinder").font(.system(size: 54)).foregroundStyle(Palette.accent)
                    Text(settings.tr("Камера недоступна. Выберите скриншот или вставьте текст.")).multilineTextAlignment(.center)
                        .foregroundStyle(.secondary).padding(.horizontal, 32)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.bottom, 160)
            }
            VStack(spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: TransactionExtractor.engine == .appleIntelligence ? "apple.intelligence" : "text.magnifyingglass")
                    Text(settings.tr(TransactionExtractor.engine == .appleIntelligence ? "Apple Intelligence на устройстве" : "Распознавание по шаблонам"))
                    Spacer()
                    if cameraAvailable { Text(settings.tr("Строк") + ": \(liveText.count)").monospacedDigit() }
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                if cameraAvailable {
                    Button {
                        Task { await analyze(liveText.joined(separator: "\n")) }
                    } label: {
                        Label(settings.tr("Распознать операции"), systemImage: "sparkles")
                            .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                    }
                    .buttonStyle(.glassProminent)
                    .disabled(liveText.isEmpty)
                }
                HStack(spacing: 10) {
                    PhotosPicker(selection: $photo, matching: .images) {
                        Label(settings.tr("Скриншот или фото"), systemImage: "photo").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glass)
                    PasteButton(payloadType: String.self) { strings in
                        Task { await analyze(strings.joined(separator: "\n")) }
                    }
                    .buttonBorderShape(.capsule)
                }
            }
            .padding(16)
            .glassEffect(.regular, in: .rect(cornerRadius: 28))
            .padding(12)
        }
    }

    private var analyzing: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 16) {
                ProgressView().controlSize(.large)
                Text(settings.tr("Ищу операции…")).font(.headline)
            }
        }
    }

    // MARK: Проверка перед добавлением

    private var review: some View {
        List {
            Section {
                Picker(settings.tr("Счёт"), selection: Binding(get: { account?.id ?? "" }, set: { accountID = $0; markDuplicates() })) {
                    ForEach(store.book.accounts) { Text("\($0.name) · \($0.currency.rawValue)").tag($0.id) }
                }
            } footer: {
                Text(settings.tr("Повторы уже существующих операций отмечены и по умолчанию не добавляются."))
            }
            if drafts.isEmpty {
                ContentUnavailableView(settings.tr("Операции не найдены"), systemImage: "doc.text.magnifyingglass",
                                       description: Text(settings.tr("Наведите камеру на суммы или выберите более чёткий скриншот.")))
            }
            ForEach($drafts) { $row in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Toggle(isOn: $row.include) { EmptyView() }.labelsHidden()
                        TextField(settings.tr("Описание"), text: $row.draft.title).font(.body.weight(.medium))
                    }
                    HStack(spacing: 10) {
                        Picker("", selection: $row.draft.kind) {
                            Text(settings.tr("Расход")).tag(EntryKind.expense)
                            Text(settings.tr("Доход")).tag(EntryKind.income)
                        }
                        .pickerStyle(.segmented)
                        .frame(maxWidth: 170)
                        TextField("0,00", text: $row.amountText).keyboardType(.decimalPad).multilineTextAlignment(.trailing).monospacedDigit()
                        Text(row.draft.currency?.rawValue ?? "").foregroundStyle(.secondary)
                    }
                    HStack {
                        Text(row.draft.date.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted).locale(settings.locale)))
                        if !row.draft.category.isEmpty { Text("· " + row.draft.category) }
                        if row.duplicate {
                            Spacer()
                            Label(settings.tr("Уже есть"), systemImage: "exclamationmark.circle").foregroundStyle(Palette.gold)
                        }
                    }
                    .font(.caption).foregroundStyle(.secondary)
                }
                .opacity(row.include ? 1 : 0.55)
            }
        }
        .safeAreaInset(edge: .bottom) {
            let count = drafts.filter(\.include).count
            Button {
                Task { await save() }
            } label: {
                Label(settings.tr("Добавить") + " \(count)", systemImage: "checkmark.circle.fill")
                    .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
            }
            .buttonStyle(.glassProminent)
            .disabled(count == 0 || saving || account == nil)
            .padding(16)
        }
    }

    // MARK: Логика

    private func analyze(_ text: String) async {
        withAnimation { phase = .analyzing }
        let currency = account?.currency ?? .EUR
        let found = await TransactionExtractor.extract(from: text, defaultCurrency: currency)
        drafts = found.map { Row(draft: $0, include: true, duplicate: false, amountText: Money.editableString($0.amount)) }
        markDuplicates()
        withAnimation { phase = .review }
    }

    private func analyzePhoto(_ item: PhotosPickerItem) async {
        withAnimation { phase = .analyzing }
        guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data)?.cgImage else {
            message = "Файл не распознан"
            phase = .capture
            return
        }
        let text = await Self.recognizeText(in: image)
        photo = nil
        await analyze(text)
    }

    private func markDuplicates() {
        guard let account else { return }
        for i in drafts.indices {
            let dup = QuickEntryService.isDuplicate(drafts[i].draft, account: account, in: store.book)
            drafts[i].duplicate = dup
            if dup { drafts[i].include = false }
        }
    }

    private func save() async {
        guard let account else { return }
        saving = true
        defer { saving = false }
        var added = 0
        var failed = 0
        for row in drafts where row.include {
            var draft = row.draft
            guard let amount = try? Money.parseMinor(row.amountText), amount > 0 else { failed += 1; continue }
            draft.amount = amount
            do {
                try await QuickEntryService.add(draft, account: account, store: store, settings: settings)
                added += 1
            } catch { failed += 1 }
        }
        message = settings.tr("Добавлено операций") + ": \(added)" + (failed > 0 ? " · " + settings.tr("Не удалось") + ": \(failed)" : "")
        if failed == 0 { dismiss() }
    }

    /// Распознавание текста на изображении (Vision, на устройстве).
    static func recognizeText(in image: CGImage) async -> String {
        await withCheckedContinuation { continuation in
            let request = VNRecognizeTextRequest { request, _ in
                let lines = (request.results as? [VNRecognizedTextObservation] ?? []).compactMap { $0.topCandidates(1).first?.string }
                continuation.resume(returning: lines.joined(separator: "\n"))
            }
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["ru-RU", "en-US"]
            request.usesLanguageCorrection = true
            do { try VNImageRequestHandler(cgImage: image).perform([request]) } catch { continuation.resume(returning: "") }
        }
    }
}

/// Живое распознавание текста камерой (VisionKit) с подсветкой найденных строк.
struct LiveTextScanner: UIViewControllerRepresentable {
    @Binding var lines: [String]

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(recognizedDataTypes: [.text()], qualityLevel: .accurate,
                                                recognizesMultipleItems: true, isHighFrameRateTrackingEnabled: false,
                                                isHighlightingEnabled: true)
        scanner.delegate = context.coordinator
        try? scanner.startScanning()
        return scanner
    }

    func updateUIViewController(_ controller: DataScannerViewController, context: Context) {}

    static func dismantleUIViewController(_ controller: DataScannerViewController, coordinator: Coordinator) {
        controller.stopScanning()
    }

    func makeCoordinator() -> Coordinator { Coordinator(lines: $lines) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var lines: Binding<[String]>
        init(lines: Binding<[String]>) { self.lines = lines }

        private func update(_ items: [RecognizedItem]) {
            lines.wrappedValue = items.compactMap { item -> String? in
                if case let .text(text) = item { return text.transcript }
                return nil
            }
        }
        func dataScanner(_ scanner: DataScannerViewController, didAdd added: [RecognizedItem], allItems: [RecognizedItem]) { update(allItems) }
        func dataScanner(_ scanner: DataScannerViewController, didUpdate updated: [RecognizedItem], allItems: [RecognizedItem]) { update(allItems) }
        func dataScanner(_ scanner: DataScannerViewController, didRemove removed: [RecognizedItem], allItems: [RecognizedItem]) { update(allItems) }
    }
}
