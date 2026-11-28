/**
 * Эквивалентность нового ядра (src/core) оригинальному ядру 1.1 (tests/oracle/original-core.js)
 * на тысячах случайных книг, включая некорректные. Детерминированный генератор (seed).
 */
import { test } from "node:test";
import assert from "node:assert/strict";
import * as core from "../src/core/ledger";
import * as money from "../src/core/money";
import * as original from "./oracle/original-core.js";
import { CURRENCIES, RATE_ONE, type Account, type Book, type Entry, type EntryKind } from "../src/core/types";

function rng(seed: number) {
  return () => {
    seed = (seed * 1664525 + 1013904223) >>> 0;
    return seed / 2 ** 32;
  };
}

const DAY = 86_400_000;
const NOW = Date.now();

function randomBook(r: () => number): Book {
  const pick = <T>(xs: readonly T[]) => xs[Math.floor(r() * xs.length)];
  const int = (a: number, b: number) => a + Math.floor(r() * (b - a + 1));
  const accounts: Account[] = Array.from({ length: int(1, 5) }, (_, i) => {
    const currency = r() < 0.6 ? "EUR" : pick(CURRENCIES);
    return {
      id: "a" + i,
      name: "A" + i,
      space: pick(["Личные", "Бизнес", "Семья"]),
      type: "Банк",
      currency,
      opening: int(-50_000, 500_000),
      rate: currency === "EUR" ? RATE_ONE : int(10_000, 5_000_000),
      date: money.localDate(new Date(NOW - int(200, 400) * DAY)),
    };
  });
  const entries: Entry[] = [];
  const n = int(0, 40);
  for (let i = 0; i < n; i++) {
    const acc = pick(accounts);
    const when = new Date(NOW - int(0, 180) * DAY - int(0, 20) * 3_600_000);
    const loans = entries.filter((e) => e.kind === "lend" || e.kind === "borrow");
    let kind: EntryKind = pick(["income", "expense", "income", "expense", "transfer", "lend", "borrow", "repay"]);
    if (kind === "repay" && !loans.length) kind = "expense";
    if (kind === "transfer" && accounts.length < 2) kind = "income";
    const e: Entry = {
      id: "e" + i,
      kind,
      account: acc.id,
      amount: int(1, 200_000),
      title: r() < 0.8 ? "T" + i : "",
      category: pick(["", "Продукты", "Услуги"]),
      date: when.toISOString(),
      booked: money.localDate(when),
      target: "",
      received: 0,
      note: "",
      tags: "",
      loan: "",
      due: "",
    };
    if (kind === "transfer") {
      const t = pick(accounts.filter((a) => a.id !== acc.id));
      e.target = t.id;
      e.received = t.currency === acc.currency ? e.amount : int(1, 200_000);
    }
    if (kind === "lend" || kind === "borrow") {
      e.due = r() < 0.5 ? money.localDate(new Date(NOW + int(-30, 60) * DAY)) : "";
      if (r() < 0.25) Object.assign(e, { recognition: "obligation", counterparty: "X", priority: "medium", due: e.due || "2099-01-01" });
    }
    if (kind === "repay") {
      const loan = pick(loans);
      e.loan = loan.id;
      e.account = loan.account;
      e.amount = int(1, Math.max(1, Math.floor(loan.amount / 2)));
      e.date = new Date(Math.max(Date.parse(loan.date) + 1000, Date.parse(e.date))).toISOString();
      e.booked = money.localDate(new Date(e.date));
      if (e.date > new Date(NOW).toISOString()) continue;
    }
    if (r() < 0.15 && kind !== "transfer" && kind !== "repay") {
      const cur = pick(CURRENCIES.filter((c) => c !== acc.currency));
      const fx = int(10_000, 3_000_000);
      const original = int(1, 100_000);
      Object.assign(e, { original, currency: cur, fx, fxDate: e.booked, fxSource: "Manual", amount: money.applyRate(original, fx) });
      if (e.amount <= 0) continue;
    }
    // Иногда портим запись, чтобы проверить одинаковые ошибки валидации.
    if (r() < 0.05) Object.assign(e, pick([{ amount: 0 }, { account: "zz" }, { id: "a0" }, { loan: "e0" }, { title: "", category: "", kind: "transfer" }]));
    entries.push(e);
  }
  return { accounts, entries };
}

const result = (fn: () => unknown) => {
  try {
    return { ok: fn() };
  } catch (e) {
    return { error: (e as Error).message };
  }
};

test("validateBook: те же решения и те же тексты ошибок, что у оригинала (3000 книг)", () => {
  const r = rng(42);
  let invalid = 0;
  for (let i = 0; i < 3000; i++) {
    const b = randomBook(r);
    const mine = result(() => core.validateBook(b));
    const theirs = result(() => original.validateBook(b));
    assert.deepEqual(mine, theirs, "книга #" + i);
    if (theirs.error) invalid++;
  }
  assert.ok(invalid > 100, "генератор должен давать и некорректные книги: " + invalid);
});

test("summarize / accountBalances / outstanding / debtStatus совпадают с оригиналом (8000 книг)", () => {
  const r = rng(7);
  let checked = 0;
  for (let i = 0; i < 8000; i++) {
    const b = randomBook(r);
    if (result(() => original.validateBook(b)).error) continue;
    checked++;
    assert.deepEqual([...core.accountBalances(b)], [...original.accountBalances(b)]);
    const spaces = ["", ...new Set(b.accounts.map((a) => a.space))];
    for (const space of spaces)
      for (const [asOf, from] of [
        [money.localDate(), undefined],
        [money.localDate(), ""],
        [money.localDate(new Date(NOW - 40 * DAY)), undefined],
      ] as const)
        assert.deepEqual(core.summarize(b, space, asOf, from), original.summarize(b, space, asOf, from), `книга #${i} ${space} ${asOf}`);
    for (const e of b.entries.filter((x) => x.kind === "lend" || x.kind === "borrow")) {
      assert.equal(core.outstanding(b, e), original.outstanding(b, e));
      assert.equal(core.outstandingBase(b, e), original.outstandingBase(b, e));
      assert.equal(core.debtStatus(b, e), original.debtStatus(b, e));
    }
  }
  assert.ok(checked > 500, "корректных книг: " + checked);
});

test("parseMinor и applyRate совпадают с оригиналом", () => {
  const r = rng(99);
  const inputs = ["0", "1", "1,5", "12.34", "-7.01", "1.234567", "999999999.99", "abc", "1.", ".5", "1e3", "0,000001"];
  for (let i = 0; i < 2000; i++) inputs.push((r() * 1e6 - 5e5).toFixed(Math.floor(r() * 4)));
  for (const s of inputs)
    for (const d of [2, 6]) assert.deepEqual(result(() => money.parseMinor(s, d)), result(() => original.parseMinor(s, d)), s);
  for (let i = 0; i < 5000; i++) {
    const a = Math.floor((r() - 0.5) * 2e12);
    const k = Math.floor(r() * 1e8) + 1;
    assert.equal(money.applyRate(a, k), original.applyRate(a, k));
  }
});
