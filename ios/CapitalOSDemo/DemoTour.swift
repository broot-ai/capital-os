import XCTest

/// Демо-тур для промо-ролика: проходит приложение как пользователь — касания, ввод суммы,
/// прокрутка, шторки, смена темы. Запускается только в CI (ios-demo.yml) под запись экрана симулятора.
/// Каждое действие пишется в лог строкой `DEMO|время|действие|x|y|ширина|высота|заметка`
/// (координаты в точках экрана) — по ним в ролике рисуются касания.
final class DemoTour: XCTestCase {
    let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = true
    }

    // MARK: - Помощники

    private func log(_ kind: String, _ el: XCUIElement? = nil, _ note: String = "") {
        var f = CGRect.zero
        if let el, el.exists { f = el.frame }
        print(String(format: "DEMO|%.3f|%@|%.1f|%.1f|%.1f|%.1f|%@",
                     Date().timeIntervalSince1970, kind, f.midX, f.midY, f.width, f.height, note))
    }

    private func pause(_ s: Double) { Thread.sleep(forTimeInterval: s) }

    private func mark(_ note: String) { log("mark", nil, note) }

    @discardableResult
    private func tap(_ el: XCUIElement, _ note: String, after: Double = 1.3) -> Bool {
        guard el.waitForExistence(timeout: 6), el.isHittable else { log("miss", nil, note); return false }
        log("tap", el, note)
        el.tap()
        pause(after)
        return true
    }

    private func type(_ el: XCUIElement, _ text: String, _ note: String) {
        log("type", el, note)
        for ch in text {
            el.typeText(String(ch))
            pause(0.16)
        }
        pause(0.6)
    }

    private func swipe(_ up: Bool, _ note: String, slow: Bool = true, after: Double = 1.0) {
        let area = app.windows.firstMatch
        log(up ? "swipeUp" : "swipeDown", area, note)
        if up { area.swipeUp(velocity: slow ? .slow : .default) } else { area.swipeDown(velocity: slow ? .slow : .fast) }
        pause(after)
    }

    private func button(_ label: String) -> XCUIElement { app.buttons[label].firstMatch }

    private func button(containing text: String) -> XCUIElement {
        app.buttons.containing(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    // MARK: - Тур

    func testTour() {
        app.launchArguments = ["-theme", "dark", "-language", "ru", "-colorTheme", "purple"]
        app.launch()
        mark("launch")
        pause(3.5)

        // 1. Обзор: баланс, доходы/расходы, капитал
        mark("overview")
        tap(button("Этот год"), "Период: год", after: 1.6)
        tap(button("Этот месяц"), "Период: месяц", after: 1.2)
        swipe(true, "Листаем обзор", after: 1.4)
        swipe(true, "Листаем обзор", after: 1.4)
        swipe(false, "Наверх", slow: false, after: 0.4)
        swipe(false, "Наверх", slow: false, after: 1.0)

        // 2. Приватность: суммы скрываются одной кнопкой
        mark("privacy")
        tap(button("Скрыть или показать суммы"), "Скрыть суммы", after: 2.0)
        tap(button("Скрыть или показать суммы"), "Показать суммы", after: 1.4)

        // 3. Новая операция: сумма, описание, сохранить
        mark("add")
        tap(button("Операции"), "Вкладка «Операции»", after: 1.6)
        tap(button("Добавить операцию"), "Добавить операцию", after: 1.4)
        let amount = app.textFields["0,00"].firstMatch
        if tap(amount, "Поле суммы", after: 0.8) { type(amount, "12,50", "12,50") }
        let title = app.textFields["Описание (необязательно)"].firstMatch
        if tap(title, "Описание", after: 0.6) { type(title, "Starbucks", "Starbucks") }
        tap(button("Сохранить"), "Сохранить", after: 2.2)
        swipe(true, "Листаем операции", after: 1.2)
        swipe(false, "Наверх", slow: false, after: 1.0)

        // 4. Аналитика
        mark("analytics")
        tap(button("Аналитика"), "Вкладка «Аналитика»", after: 2.0)
        swipe(true, "Листаем аналитику", after: 1.6)
        swipe(false, "Наверх", slow: false, after: 1.0)

        // 5. Долги и ближайшие платежи
        mark("debts")
        tap(button("Долги"), "Вкладка «Долги»", after: 2.4)

        // 6. Темы в цветах iOS
        mark("themes")
        tap(button("Профиль"), "Вкладка «Профиль»", after: 1.4)
        tap(button(containing: "Цветовая тема"), "Цветовая тема", after: 1.4)
        for name in ["Синий", "Зелёный", "Оранжевый", "Розовый", "Фиолетовый"] {
            tap(button(name), "Тема: \(name)", after: 1.1)
        }
        pause(0.6)
        tap(app.navigationBars.buttons.firstMatch, "Назад", after: 1.2)

        // 6б. Галерея виджетов
        mark("widgets")
        swipe(true, "Листаем профиль", after: 1.2)
        if tap(button(containing: "Виджеты"), "Виджеты", after: 1.8) {
            swipe(true, "Листаем виджеты", after: 1.8)
            swipe(true, "Листаем виджеты", after: 1.8)
            swipe(false, "Наверх", slow: false, after: 0.6)
            tap(app.navigationBars.buttons.firstMatch, "Назад", after: 1.0)
        }

        // 7. Быстрые действия: долгое нажатие на вкладку
        mark("quick")
        tap(button("Обзор"), "Вкладка «Обзор»", after: 1.4)
        let ops = button("Операции")
        if ops.waitForExistence(timeout: 4) {
            log("press", ops, "Быстрые действия")
            ops.press(forDuration: 1.0)
            pause(2.4)
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).tap()
            pause(1.2)
        }
        mark("end")
        pause(1.0)
    }
}
