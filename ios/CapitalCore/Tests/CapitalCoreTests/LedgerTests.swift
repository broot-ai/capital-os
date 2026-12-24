import XCTest
@testable import CapitalCore

/// Сценарные тесты ядра (те же сценарии, что tests/ledger.test.ts).
final class LedgerTests: XCTestCase {
    let open = "2025-01-01"
    func account(_ id: String, currency: Currency = .EUR, opening: Int = 0, rate: Int = Money.rateOne, space: String = "Личные") -> Account {
        Account(id: id, name: "Счёт \(id)", space: space, type: "Банк", currency: currency, opening: opening, rate: rate, date: open)
    }
    func entry(_ kind: EntryKind, _ amount: Int, id: String = UUID().uuidString, account: String = "main",
               date: String = "2025-03-10T12:00:00.000Z", target: String = "", received: Int = 0, loan: String = "", due: String = "") -> Entry {
        Entry(id: id, kind: kind, account: account, amount: amount, title: "Тест", date: date, booked: String(date.prefix(10)),
              target: target, received: received, loan: loan, due: due)
    }
    let today = Money.localDate()

    func testIncomeExpenseBalance() throws {
        let book = Book(accounts: [account("main", opening: 100_000)], entries: [entry(.income, 50_000), entry(.expense, 20_050)])
        try Ledger.validate(book)
        XCTAssertEqual(Ledger.balances(book)["main"], 129_950)
        let s = Ledger.summarize(book, asOf: today, from: "")
        XCTAssertEqual(s.income, 50_000)
        XCTAssertEqual(s.expense, 20_050)
        XCTAssertEqual(s.cash, 129_950)
    }

    func testTransferKeepsTotal() throws {
        let book = Book(accounts: [account("main", opening: 10_000), account("save")],
                        entries: [entry(.transfer, 4_000, target: "save", received: 4_000)])
        try Ledger.validate(book)
        XCTAssertEqual(Ledger.balances(book)["save"], 4_000)
        XCTAssertEqual(Ledger.summarize(book, asOf: today, from: "").cash, 10_000)
        XCTAssertEqual(Ledger.summarize(book, asOf: today, from: "").flow, 0)
    }

    func testPartialRepaymentAndOverpay() throws {
        let loan = entry(.borrow, 100_000, id: "loan", due: "2099-01-01")
        var book = Book(accounts: [account("main")], entries: [loan])
        book = try Ledger.upserting(entry(.repay, 30_000, loan: "loan"), in: book)
        XCTAssertEqual(Ledger.outstanding(loan, in: book), 70_000)
        XCTAssertEqual(Ledger.debtStatus(loan, in: book), .partial)
        XCTAssertThrowsError(try Ledger.upserting(entry(.repay, 70_001, loan: "loan"), in: book)) {
            XCTAssertEqual(($0 as? LedgerError)?.key, "Сумма платежей превышает долг")
        }
        XCTAssertThrowsError(try Ledger.removingEntry("loan", from: book)) {
            XCTAssertEqual(($0 as? LedgerError)?.key, "Сначала удалите связанные платежи")
        }
    }

    func testNetWorthWithCreditCardAndLoan() {
        let book = Book(accounts: [account("main", opening: 50_000), account("card")],
                        entries: [entry(.expense, 12_000, account: "card"), entry(.borrow, 5_000)])
        let s = Ledger.summarize(book, asOf: today, from: "")
        XCTAssertEqual(s.liabilities, 12_000 + 5_000)
        XCTAssertEqual(s.net, 50_000 + 5_000 - 17_000)
    }

    func testMultiCurrency() throws {
        let book = Book(accounts: [account("usd", currency: .USD, opening: 10_000, rate: 920_000)])
        XCTAssertEqual(Ledger.summarize(book, asOf: today, from: "").cash, 9_200)
        var e = entry(.expense, 9_201, account: "usd")
        e.original = 10_000; e.currency = .EUR; e.fx = 920_000; e.fxDate = "2025-03-10"; e.fxSource = "Manual"
        XCTAssertThrowsError(try Ledger.validate(Book(accounts: book.accounts, entries: [e])))
    }

    func testPrecision() throws {
        XCTAssertEqual(try Money.parseMinor("12,5"), 1_250)
        XCTAssertEqual(try Money.parseMinor("0.1") + Money.parseMinor("0.2"), try Money.parseMinor("0.3"))
        XCTAssertThrowsError(try Money.parseMinor("0.001"))
        XCTAssertEqual(Money.applyRate(1, 500_000), 1)
        XCTAssertEqual(Money.applyRate(-1, 500_000), -1)
        XCTAssertEqual(Money.applyRate(1_000_000_000_000, 100_000_000), 100_000_000_000_000)
        XCTAssertEqual(Money.editableString(123_450), "1234.5")
        XCTAssertEqual(Money.editableString(-5), "-0.05")
    }

    func testFutureEntryRejected() {
        let future = ISODate.string(Date().addingTimeInterval(3600))
        XCTAssertThrowsError(try Ledger.validate(Book(accounts: [account("main")], entries: [entry(.income, 1, date: future)]))) {
            XCTAssertEqual(($0 as? LedgerError)?.key, "Дата операции находится в будущем")
        }
    }

    func testExportRoundTrip() throws {
        let book = DemoBook.make()
        let setting = BaseCurrencySetting(currency: .USD, quote: RateQuote(rate: 1_096_900, date: "2026-11-27", source: "Frankfurter"))
        let data = try JSONEncoder().encode(CapitalExport(book: book, bookVersion: 3, baseCurrency: setting))
        let back = try CapitalExport.decode(data)
        XCTAssertEqual(back.book, book)
        XCTAssertEqual(back.baseCurrency, setting)
        XCTAssertThrowsError(try CapitalExport.decode(Data("{}".utf8)))
    }
}
