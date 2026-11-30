import XCTest
@testable import CapitalCore

/// Swift-ядро обязано давать те же результаты, что TypeScript-ядро веб-версии.
/// Фикстуры: scripts/generate-swift-fixtures.ts (TZ=UTC).
final class CrossPlatformTests: XCTestCase {
    struct SummaryJSON: Decodable {
        let cash, assets, liabilities, net, income, expense, flow: Int
        let savings: Double?
    }
    struct SummaryCase: Decodable { let space: String; let asOf: String; let from: String?; let result: SummaryJSON }
    struct LoanCase: Decodable { let id: String; let outstanding: Int; let outstandingBase: Int; let status: String }
    struct BookCase: Decodable {
        let book: Book
        let error: String?
        let balances: [String: Int]?
        let summaries: [SummaryCase]?
        let loans: [LoanCase]?
    }
    struct ParseCase: Decodable { let s: String; let d: Int; let v: Int?; let e: String? }
    struct Fixtures: Decodable {
        let now: String
        let books: [BookCase]
        let parse: [ParseCase]
        let rates: [[Int]]
        let demo: Book
    }

    static let utc = TimeZone(identifier: "UTC")!
    static let fixtures: Fixtures = {
        let url = Bundle.module.url(forResource: "ledger-fixtures", withExtension: "json", subdirectory: "Fixtures")!
        return try! JSONDecoder().decode(Fixtures.self, from: Data(contentsOf: url))
    }()
    var now: Date { ISODate.parse(Self.fixtures.now)! }

    func testValidationMatchesWeb() {
        var invalid = 0
        for (i, c) in Self.fixtures.books.enumerated() {
            do {
                try Ledger.validate(c.book, now: now, timeZone: Self.utc)
                XCTAssertNil(c.error, "книга #\(i): web отклонил («\(c.error ?? "")»), Swift принял")
            } catch let error as LedgerError {
                invalid += 1
                XCTAssertEqual(error.key, c.error, "книга #\(i)")
            } catch {
                XCTFail("книга #\(i): неожиданная ошибка \(error)")
            }
        }
        XCTAssertGreaterThan(invalid, 100)
    }

    func testCalculationsMatchWeb() {
        var checked = 0
        for (i, c) in Self.fixtures.books.enumerated() where c.error == nil {
            checked += 1
            XCTAssertEqual(Ledger.balances(c.book), c.balances, "остатки, книга #\(i)")
            for s in c.summaries ?? [] {
                let r = Ledger.summarize(c.book, space: s.space, asOf: s.asOf, from: s.from)
                let label = "книга #\(i) «\(s.space)» \(s.asOf) from=\(s.from ?? "месяц")"
                XCTAssertEqual(r.cash, s.result.cash, label)
                XCTAssertEqual(r.assets, s.result.assets, label)
                XCTAssertEqual(r.liabilities, s.result.liabilities, label)
                XCTAssertEqual(r.net, s.result.net, label)
                XCTAssertEqual(r.income, s.result.income, label)
                XCTAssertEqual(r.expense, s.result.expense, label)
                XCTAssertEqual(r.flow, s.result.flow, label)
                switch (r.savings, s.result.savings) {
                case (nil, nil): break
                case let (a?, b?): XCTAssertEqual(a, b, accuracy: 1e-9, label)
                default: XCTFail("норма накоплений: \(label)")
                }
            }
            for l in c.loans ?? [] {
                let loan = c.book.entry(l.id)!
                XCTAssertEqual(Ledger.outstanding(loan, in: c.book), l.outstanding)
                XCTAssertEqual(Ledger.outstandingBase(loan, in: c.book), l.outstandingBase)
                XCTAssertEqual(Ledger.debtStatus(loan, in: c.book, today: Money.localDate(now, timeZone: Self.utc)).rawValue, l.status)
            }
        }
        XCTAssertGreaterThan(checked, 100)
    }

    func testMoneyMatchesWeb() {
        for p in Self.fixtures.parse {
            do {
                let v = try Money.parseMinor(p.s, decimals: p.d)
                XCTAssertEqual(v, p.v, "«\(p.s)» d=\(p.d)")
            } catch let error as LedgerError {
                XCTAssertEqual(error.key, p.e, "«\(p.s)» d=\(p.d)")
            } catch { XCTFail("\(error)") }
        }
        for r in Self.fixtures.rates { XCTAssertEqual(Money.applyRate(r[0], r[1]), r[2], "\(r[0]) × \(r[1])") }
    }

    func testDemoBookMatchesWeb() throws {
        let demo = DemoBook.make(now: now, timeZone: Self.utc)
        XCTAssertEqual(demo, Self.fixtures.demo)
        try Ledger.validate(demo, now: now, timeZone: Self.utc)
    }

    func testJSONRoundTripKeepsWebFormat() throws {
        let book = Self.fixtures.demo
        let data = try JSONEncoder().encode(book)
        let back = try JSONDecoder().decode(Book.self, from: data)
        XCTAssertEqual(back, book)
        let text = String(decoding: data, as: UTF8.self)
        XCTAssertFalse(text.contains("null"), "необязательные поля не пишутся, как в веб-версии")
    }
}
