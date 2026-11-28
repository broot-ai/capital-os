/**
 * Сценарные тесты финансового ядра CAPITAL OS.
 * Суммы — в центах (минимальных единицах), курсы — в миллионных долях.
 */
import { test, describe } from "node:test";
import assert from "node:assert/strict";
import {
  accountBalances,
  applyChange,
  debtStatus,
  outstanding,
  outstandingBase,
  summarize,
  validateBook,
} from "../src/core/ledger";
import { applyRate, localDate, parseMinor } from "../src/core/money";
import { createDemoBook } from "../src/core/demo";
import * as original from "./oracle/original-core.js";
import { account, book, entry, OPEN } from "./helpers";

const TODAY = localDate();
const ALL = ""; // «за всё время»

describe("доходы и расходы", () => {
  test("остаток = начальный + доходы − расходы", () => {
    const b = book(
      [account("main", { opening: 100_000 })],
      [entry({ kind: "income", amount: 50_000 }), entry({ kind: "expense", amount: 20_050 })],
    );
    validateBook(b);
    assert.equal(accountBalances(b).get("main"), 129_950);
    const s = summarize(b, "", TODAY, ALL);
    assert.equal(s.income, 50_000);
    assert.equal(s.expense, 20_050);
    assert.equal(s.cash, 129_950);
    assert.equal(s.flow, 29_950);
  });

  test("норма накоплений = (доходы − расходы) / доходы × 100", () => {
    const b = book([account("main")], [entry({ kind: "income", amount: 1_000 }), entry({ kind: "expense", amount: 250 })]);
    assert.equal(summarize(b, "", TODAY, ALL).savings, 75);
    assert.equal(summarize(book([account("main")]), "", TODAY, ALL).savings, null);
  });

  test("период: операции до начала периода не входят в доходы", () => {
    const b = book(
      [account("main")],
      [
        entry({ kind: "income", amount: 1_000, date: "2025-02-01T10:00:00.000Z" }),
        entry({ kind: "income", amount: 2_000, date: "2025-03-05T10:00:00.000Z" }),
      ],
    );
    assert.equal(summarize(b, "", "2025-03-31").income, 2_000); // по умолчанию — с начала месяца
    assert.equal(summarize(b, "", "2025-03-31", ALL).income, 3_000);
  });
});

describe("переводы между счетами", () => {
  test("перевод в одной валюте сохраняет общий баланс и не является потоком", () => {
    const b = book(
      [account("main", { opening: 10_000 }), account("save")],
      [entry({ kind: "transfer", amount: 4_000, target: "save", received: 4_000 })],
    );
    validateBook(b);
    const bal = accountBalances(b);
    assert.equal(bal.get("main"), 6_000);
    assert.equal(bal.get("save"), 4_000);
    const s = summarize(b, "", TODAY, ALL);
    assert.equal(s.cash, 10_000);
    assert.equal(s.flow, 0);
  });

  test("перевод между пространствами — это поток для каждого пространства", () => {
    const b = book(
      [account("main", { opening: 10_000 }), account("biz", { space: "Бизнес" })],
      [entry({ kind: "transfer", amount: 3_000, target: "biz", received: 3_000 })],
    );
    assert.equal(summarize(b, "Личные", TODAY, ALL).flow, -3_000);
    assert.equal(summarize(b, "Бизнес", TODAY, ALL).flow, 3_000);
    assert.equal(summarize(b, "", TODAY, ALL).flow, 0);
  });

  test("мультивалютный перевод: зачисление задаётся отдельно", () => {
    const b = book(
      [account("main", { opening: 100_000 }), account("usd", { currency: "USD", rate: 920_000 })],
      [entry({ kind: "transfer", amount: 9_200, target: "usd", received: 10_000 })],
    );
    validateBook(b);
    assert.equal(accountBalances(b).get("usd"), 10_000);
    assert.equal(summarize(b, "", TODAY, ALL).cash, 100_000); // 908,00 € + 100 $ × 0,92
  });

  test("в одной валюте суммы списания и зачисления должны совпадать", () => {
    const b = book(
      [account("main", { opening: 10_000 }), account("save")],
      [entry({ kind: "transfer", amount: 4_000, target: "save", received: 3_999 })],
    );
    assert.throws(() => validateBook(b), /Проверьте счёт зачисления/);
  });

  test("перевод на тот же счёт запрещён", () => {
    const b = book([account("main")], [entry({ kind: "transfer", amount: 1, target: "main", received: 1 })]);
    assert.throws(() => validateBook(b), /Проверьте счёт зачисления/);
  });
});

describe("чистый капитал", () => {
  test("отрицательный остаток (кредитка) — обязательство", () => {
    const b = book(
      [account("main", { opening: 50_000 }), account("card", { type: "Кредитная карта" })],
      [entry({ kind: "expense", amount: 12_000, account: "card" })],
    );
    const s = summarize(b, "", TODAY, ALL);
    assert.equal(s.assets, 50_000);
    assert.equal(s.liabilities, 12_000);
    assert.equal(s.net, 38_000);
    assert.equal(s.cash, 38_000);
  });

  test("полученный заём не меняет чистый капитал", () => {
    const b = book([account("main", { opening: 10_000 })], [entry({ kind: "borrow", amount: 5_000 })]);
    const s = summarize(b, "", TODAY, ALL);
    assert.equal(s.cash, 15_000);
    assert.equal(s.liabilities, 5_000);
    assert.equal(s.net, 10_000);
  });

  test("выданный заём — актив, чистый капитал не меняется", () => {
    const b = book([account("main", { opening: 10_000 })], [entry({ kind: "lend", amount: 4_000 })]);
    const s = summarize(b, "", TODAY, ALL);
    assert.equal(s.cash, 6_000);
    assert.equal(s.assets, 10_000);
    assert.equal(s.net, 10_000);
  });

  test("капитал на прошлую дату не учитывает будущие операции", () => {
    const b = book(
      [account("main", { opening: 10_000 })],
      [entry({ kind: "income", amount: 5_000, date: "2025-06-01T10:00:00.000Z" })],
    );
    assert.equal(summarize(b, "", "2025-05-31").net, 10_000);
    assert.equal(summarize(b, "", "2025-06-01").net, 15_000);
  });
});

describe("задолженности и частичные погашения", () => {
  const loan = entry({ id: "loan", kind: "borrow", amount: 100_000, title: "Заём", due: "2099-01-01" });
  const base = book([account("main", { opening: 0 })], [loan]);

  test("частичное погашение уменьшает остаток долга", () => {
    const b = applyChange(base, "entries", entry({ kind: "repay", amount: 30_000, loan: "loan" }));
    assert.equal(outstanding(b, loan), 70_000);
    assert.equal(debtStatus(b, loan), "Частично погашенная");
    assert.equal(summarize(b, "", TODAY, ALL).liabilities, 70_000);
    assert.equal(accountBalances(b).get("main"), 70_000);
  });

  test("полное погашение → «Погашенная»", () => {
    let b = applyChange(base, "entries", entry({ kind: "repay", amount: 30_000, loan: "loan" }));
    b = applyChange(b, "entries", entry({ kind: "repay", amount: 70_000, loan: "loan" }));
    assert.equal(outstanding(b, loan), 0);
    assert.equal(debtStatus(b, loan), "Погашенная");
  });

  test("переплата запрещена", () => {
    assert.throws(
      () => applyChange(base, "entries", entry({ kind: "repay", amount: 100_001, loan: "loan" })),
      /Сумма платежей превышает долг/,
    );
  });

  test("нельзя удалить заём, пока есть платежи", () => {
    const b = applyChange(base, "entries", entry({ kind: "repay", amount: 1, loan: "loan" }));
    assert.throws(() => applyChange(b, "entries", loan, true), /Сначала удалите связанные платежи/);
  });

  test("погашение выданного займа — приход денег", () => {
    const lent = entry({ id: "lent", kind: "lend", amount: 5_000, title: "Другу" });
    const b = applyChange(book([account("main", { opening: 10_000 })], [lent]), "entries", entry({ kind: "repay", amount: 2_000, loan: "lent" }));
    assert.equal(accountBalances(b).get("main"), 7_000);
    assert.equal(summarize(b, "", TODAY, ALL).assets, 10_000);
  });

  test("просроченный долг", () => {
    const old = entry({ id: "old", kind: "borrow", amount: 1_000, due: "2025-03-20" });
    assert.equal(debtStatus(book([account("main")], [old]), old, "2025-04-01"), "Просроченная");
  });

  test("обязательство: долг без движения денег", () => {
    const debt = entry({
      kind: "borrow",
      amount: 50_000,
      recognition: "obligation",
      counterparty: "Банк",
      priority: "high",
      due: "2099-01-01",
    });
    const b = book([account("main", { opening: 10_000 })], [debt]);
    validateBook(b);
    const s = summarize(b, "", TODAY, ALL);
    assert.equal(s.cash, 10_000);
    assert.equal(s.liabilities, 50_000);
    assert.equal(s.net, -40_000);
  });

  test("обязательство без контрагента отклоняется", () => {
    const debt = entry({ kind: "borrow", amount: 1, recognition: "obligation", priority: "low", due: "2099-01-01" });
    assert.throws(() => validateBook(book([account("main")], [debt])), /Проверьте параметры долга/);
  });
});

describe("мультивалютность", () => {
  test("остаток счёта в USD пересчитывается в EUR по учётному курсу", () => {
    const b = book([account("usd", { currency: "USD", rate: 920_000, opening: 10_000 })]);
    assert.equal(summarize(b, "", TODAY, ALL).cash, 9_200);
  });

  test("операция в чужой валюте: сумма по счёту = оригинал × курс", () => {
    const ok = entry({
      kind: "expense",
      amount: 9_200,
      original: 10_000,
      currency: "USD",
      fx: 920_000,
      fxDate: "2025-03-10",
      fxSource: "Frankfurter",
    });
    validateBook(book([account("main", { opening: 100_000 })], [ok]));
    assert.throws(
      () => validateBook(book([account("main")], [{ ...ok, amount: 9_201 }])),
      /Проверьте курс и дату курса/,
    );
  });

  test("дата курса не может быть позже даты операции", () => {
    const bad = entry({
      kind: "expense",
      amount: 9_200,
      original: 10_000,
      currency: "USD",
      fx: 920_000,
      fxDate: "2025-03-11",
      fxSource: "Manual",
    });
    assert.throws(() => validateBook(book([account("main")], [bad])), /Проверьте курс/);
  });

  test("остаток займа в валюте займа переводится в EUR", () => {
    const loan = entry({
      id: "l",
      kind: "borrow",
      amount: 9_200,
      original: 10_000,
      currency: "USD",
      fx: 920_000,
      fxDate: "2025-03-10",
      fxSource: "Manual",
    });
    assert.equal(outstandingBase(book([account("main")], [loan]), loan), 9_200);
  });

  test("у EUR-счёта учётный курс строго 1", () => {
    assert.throws(() => validateBook(book([account("main", { rate: 999_999 })])), /Проверьте параметры счёта/);
  });
});

describe("точность денежной арифметики", () => {
  test("разбор ввода без плавающей точки", () => {
    assert.equal(parseMinor("12,5"), 1_250);
    assert.equal(parseMinor(" 0.1 "), 10);
    assert.equal(parseMinor("-3.10"), -310);
    assert.equal(parseMinor("1.085", 6), 1_085_000);
    assert.equal(parseMinor("0.1") + parseMinor("0.2"), parseMinor("0.3"));
  });

  test("недопустимый ввод отклоняется", () => {
    for (const bad of ["", "abc", "1e5", "0.001", "1,2,3", "1 000"])
      assert.throws(() => parseMinor(bad), /Проверьте точность/, bad);
    assert.throws(() => parseMinor("10000000000.01"), /Значение слишком велико/);
  });

  test("округление курса — половина вверх по модулю, симметрично для знака", () => {
    assert.equal(applyRate(1, 500_000), 1);
    assert.equal(applyRate(-1, 500_000), -1);
    assert.equal(applyRate(1, 499_999), 0);
    assert.equal(applyRate(3, 333_333), 1);
    assert.equal(applyRate(1e12, 1e8), 1e14); // без потери точности
  });
});

describe("проверка целостности", () => {
  test("операция в будущем", () => {
    const future = new Date(Date.now() + 3_600_000).toISOString();
    assert.throws(
      () => validateBook(book([account("main")], [entry({ kind: "income", amount: 1, date: future })])),
      /в будущем/,
    );
  });

  test("операция раньше открытия счёта", () => {
    const early = entry({ kind: "income", amount: 1, date: "2024-12-31T10:00:00.000Z" });
    assert.throws(() => validateBook(book([account("main")], [early])), /раньше открытия счёта/);
  });

  test("повторный идентификатор (защита от дублей)", () => {
    const e = entry({ kind: "income", amount: 1 });
    assert.throws(() => validateBook(book([account("main")], [e, { ...e }])), /Идентификатор уже используется/);
    // Повторное сохранение той же операции — замена, а не дубль:
    const b = applyChange(book([account("main")], [e]), "entries", { ...e, amount: 2 });
    assert.equal(b.entries.length, 1);
    assert.equal(b.entries[0].amount, 2);
  });

  test("несуществующий счёт", () => {
    assert.throws(
      () => validateBook(book([account("main")], [entry({ kind: "income", amount: 1, account: "nope" })])),
      /Выберите существующий счёт/,
    );
  });

  test("нулевая и отрицательная сумма", () => {
    for (const amount of [0, -5, 1.5])
      assert.throws(() => validateBook(book([account("main")], [entry({ kind: "income", amount })])), /положительную сумму/);
  });

  test("applyChange не меняет исходную книгу", () => {
    const b = book([account("main")]);
    const snapshot = JSON.stringify(b);
    applyChange(b, "entries", entry({ kind: "income", amount: 1 }));
    assert.equal(JSON.stringify(b), snapshot);
  });

  test("FIX: счёт с датой «завтра» (смена часового пояса) не блокирует книгу", () => {
    const tomorrow = localDate(new Date(Date.now() + 10 * 3_600_000));
    const b = book([account("main", { date: tomorrow })]);
    validateBook(b); // новая версия — допуск 14 ч
    if (tomorrow > localDate()) assert.throws(() => original.validateBook(b)); // оригинал блокировал
  });
});

describe("демо-данные", () => {
  test("демо-книга корректна и совпадает с оригиналом по итогам", () => {
    const b = createDemoBook();
    validateBook(b);
    assert.equal(b.accounts.length, 4);
    assert.ok(b.entries.length > 50);
    const s = summarize(b);
    assert.deepEqual(s, original.summarize(b));
    assert.equal(s.cash, accountBalancesSum(b));
  });
});

function accountBalancesSum(b: ReturnType<typeof createDemoBook>) {
  return [...accountBalances(b).values()].reduce((a, v) => a + v, 0);
}

test("открытие счёта в прошлом и OPEN-константа согласованы", () => {
  assert.ok(OPEN < TODAY);
});
