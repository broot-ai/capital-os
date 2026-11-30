/// Перевод строк интерфейса (общий для приложения и виджетов). Ключ — русский текст, как в веб-версии.
enum L10n {
    static func tr(_ text: String, english: Bool) -> String {
        guard english else { return text }
        if let exact = ExtraStrings.en[text] ?? WebStrings.en[text] { return exact }
        // Как в веб-версии: ключ ищется без пробелов по краям, сами пробелы сохраняются.
        let key = text.trimmingCharacters(in: .whitespaces)
        guard let value = ExtraStrings.en[key] ?? WebStrings.en[key] else { return text }
        return text.replacingOccurrences(of: key, with: value)
    }
}
