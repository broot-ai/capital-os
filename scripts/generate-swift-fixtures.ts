/**
 * Общие фикстуры для Swift-ядра (ios/CapitalCore). Эталон — TypeScript-ядро src/core.
 * Запуск: TZ=UTC npx tsx scripts/generate-swift-fixtures.ts
 * Swift-тест CrossPlatformTests обязан получить те же результаты.
 */
import fs from "node:fs";
import * as core from "../src/core/ledger";
import * as money from "../src/core/money";
import { createDemoBook } from "../src/core/demo";
import { CURRENCIES, RATE_ONE, type Account, type Book, type Entry, type EntryKind } from "../src/core/types";

if (new Date().getTimezoneOffset() !== 0) throw Error("Запускайте с TZ=UTC");
const NOW = Date.parse("2026-11-28T12:00:00.000Z");
const DAY = 86_400_000;
let seed = 20261128;
const r = () => ((seed = (seed * 1664525 + 1013904223) >>> 0) / 2 ** 32);
const pick = <T,>(xs: readonly T[]) => xs[Math.floor(r() * xs.length)];
const int = (a: number, b: number) => a + Math.floor(r() * (b - a + 1));
const day = (ms: number) => money.localDate(new Date(ms));

function randomBook(): Book {
  const accounts: Account[] = Array.from({ length: int(1, 4) }, (_, i) => {
    const currency = r() < 0.6 ? "EUR" : pick(CURRENCIES);
    return { id: "a" + i, name: "A" + i, space: pick(["Личные", "Бизнес", "Семья"]), type: "Банк", currency,
      opening: int(-50_000, 500_000), rate: currency === "EUR" ? RATE_ONE : int(10_000, 5_000_000), date: day(NOW - int(200, 400) * DAY) };
  });
  const entries: Entry[] = [];
  for (let i = 0, n = int(0, 30); i < n; i++) {
    const acc = pick(accounts);
    const when = new Date(NOW - int(0, 180) * DAY - int(0, 20) * 3_600_000);
    const loans = entries.filter((e) => e.kind === "lend" || e.kind === "borrow");
    let kind: EntryKind = pick(["income", "expense", "income", "expense", "transfer", "lend", "borrow", "repay"]);
    if (kind === "repay" && !loans.length) kind = "expense";
    if (kind === "transfer" && accounts.length < 2) kind = "income";
    const e: Entry = { id: "e" + i, kind, account: acc.id, amount: int(1, 200_000), title: r() < 0.8 ? "T" + i : "",
      category: pick(["", "Продукты", "Услуги"]), date: when.toISOString(), booked: day(when.getTime()),
      target: "", received: 0, note: "", tags: "", loan: "", due: "" };
    if (kind === "transfer") {
      const t = pick(accounts.filter((a) => a.id !== acc.id));
      e.target = t.id;
      e.received = t.currency === acc.currency ? e.amount : int(1, 200_000);
    }
    if (kind === "lend" || kind === "borrow") {
      e.due = r() < 0.5 ? day(NOW + int(-30, 60) * DAY) : "";
      if (r() < 0.25) Object.assign(e, { recognition: "obligation", counterparty: "X", priority: "medium", due: e.due || "2099-01-01" });
    }
    if (kind === "repay") {
      const loan = pick(loans);
      e.loan = loan.id;
      e.account = loan.account;
      e.amount = int(1, Math.max(1, Math.floor(loan.amount / 2)));
      e.date = new Date(Math.max(Date.parse(loan.date) + 1000, Date.parse(e.date))).toISOString();
      e.booked = day(Date.parse(e.date));
      if (Date.parse(e.date) > NOW) continue;
    }
    if (r() < 0.15 && kind !== "transfer" && kind !== "repay") {
      const fx = int(10_000, 3_000_000), original = int(1, 100_000);
      Object.assign(e, { original, currency: pick(CURRENCIES.filter((c) => c !== acc.currency)), fx, fxDate: e.booked, fxSource: "Manual", amount: money.applyRate(original, fx) });
      if (e.amount <= 0) continue;
    }
    if (r() < 0.06) Object.assign(e, pick([{ amount: 0 }, { account: "zz" }, { id: "a0" }, { loan: "e0" }, { due: "2000-01-01" }, { received: 3 }, { date: new Date(NOW + 2 * DAY).toISOString() }]));
    entries.push(e);
  }
  return { accounts, entries };
}

const KNOWN = new Set<string>();
const books: unknown[] = [];
let valid = 0;
let invalid = 0;
while (valid < 160 || invalid < 160) {
  const book = randomBook();
  let error: string | null = null;
  try { core.validateBook(book, NOW); } catch (e) { error = (e as Error).message; }
  if (error && !/[А-я]/.test(error)) continue; // TypeError из-за битой книги — не про бизнес-логику
  if (error) {
    if (invalid >= 160) continue;
    invalid++;
    KNOWN.add(error);
  } else if (valid >= 160) continue;
  const today = day(NOW), earlier = day(NOW - 40 * DAY);
  const item: Record<string, unknown> = { book, error };
  if (!error) {
    valid++;
    item.balances = Object.fromEntries(core.accountBalances(book));
    const spaces = ["", ...new Set(book.accounts.map((a) => a.space))];
    item.summaries = spaces.flatMap((space) =>
      ([[today, null], [today, ""], [earlier, null]] as const).map(([asOf, from]) => ({
        space, asOf, from, result: core.summarize(book, space, asOf, from ?? undefined) })));
    item.loans = book.entries.filter(core.isLoan).map((l) => ({
      id: l.id, outstanding: core.outstanding(book, l), outstandingBase: core.outstandingBase(book, l), status: core.debtStatus(book, l, today) }));
  }
  books.push(item);
}

const parse: unknown[] = [];
for (const s of ["0", "1", "1,5", "12.34", "-7.01", "1.234567", "999999999.99", "10000000000.01", "abc", "1.", ".5", "1e3", " 3,10 ", "0,000001", "--1", "1 000", "99999999999999999999"])
  for (const d of [2, 6]) { try { parse.push({ s, d, v: money.parseMinor(s, d) }); } catch (e) { parse.push({ s, d, e: (e as Error).message }); } }
const rates: unknown[] = [];
for (let i = 0; i < 400; i++) { const a = Math.floor((r() - 0.5) * 2e12), k = int(1, 1e8); rates.push([a, k, money.applyRate(a, k)]); }

const out = { now: new Date(NOW).toISOString(), timeZone: "UTC", books, parse, rates, demo: createDemoBook(new Date(NOW)) };
fs.writeFileSync("ios/CapitalCore/Tests/CapitalCoreTests/Fixtures/ledger-fixtures.json", JSON.stringify(out));
console.log(`books ${books.length} (valid ${valid}), errors: ${[...KNOWN].join(" | ")}`);
