/**
 * Локальное хранилище (деморежим): создание демо-книги, сохранение, конфликт версий,
 * полный сброс, восстановление после повреждения, экспорт.
 */
import { test, beforeEach } from "node:test";
import assert from "node:assert/strict";

class MemoryStorage {
  private data = new Map<string, string>();
  getItem(k: string) {
    return this.data.has(k) ? this.data.get(k)! : null;
  }
  setItem(k: string, v: string) {
    this.data.set(k, String(v));
  }
  removeItem(k: string) {
    this.data.delete(k);
  }
  clear() {
    this.data.clear();
  }
}
(globalThis as unknown as { localStorage: MemoryStorage }).localStorage = new MemoryStorage();

const { readDemo, writeDemo, DEMO_KEY } = await import("../src/data/demoStore");
const { applyChange, emptyBook } = await import("../src/core/ledger");
const { buildExport } = await import("../src/data/exportData");
const { loadBaseCurrency, saveBaseCurrency } = await import("../src/data/rates");

beforeEach(() => localStorage.clear());

test("первый запуск создаёт демо-книгу версии 0", () => {
  const v = readDemo();
  assert.equal(v.version, 0);
  assert.equal(v.book.accounts.length, 4);
  assert.ok(localStorage.getItem(DEMO_KEY));
});

test("сохранение увеличивает версию и переживает перезагрузку", async () => {
  const v = readDemo();
  const next = applyChange(v.book, "accounts", { ...v.book.accounts[0], id: "new", name: "Новый" });
  await writeDemo(next, v.version);
  const again = readDemo();
  assert.equal(again.version, 1);
  assert.ok(again.book.accounts.some((a) => a.id === "new"));
});

test("конфликт версий (другая вкладка уже сохранила)", async () => {
  const v = readDemo();
  await writeDemo(v.book, v.version);
  await assert.rejects(writeDemo(v.book, v.version), /Данные обновились/);
});

test("полный сброс оставляет пустую книгу", async () => {
  const v = readDemo();
  await writeDemo(emptyBook(), v.version);
  const after = readDemo();
  assert.deepEqual(after.book, emptyBook());
  assert.equal(after.version, 1);
});

test("FIX: повреждённые данные — загрузка сообщает об ошибке, но сброс работает", async () => {
  localStorage.setItem(DEMO_KEY, "{not json");
  assert.throws(() => readDemo());
  await assert.rejects(writeDemo(emptyBook(), 0)); // обычная запись не затирает данные молча
  await writeDemo(emptyBook(), 0, true); // сброс
  assert.deepEqual(readDemo().book, emptyBook());
});

test("FIX: книга, не прошедшая проверку, тоже сбрасывается", async () => {
  localStorage.setItem(DEMO_KEY, JSON.stringify({ version: 3, book: { accounts: [{ id: "x" }], entries: [] } }));
  assert.throws(() => readDemo());
  await writeDemo(emptyBook(), 0, true);
  assert.equal(readDemo().version, 1);
});

test("основная валюта: битые настройки → EUR, корректные сохраняются", () => {
  localStorage.setItem("capital.base.v11", "{broken");
  assert.equal(loadBaseCurrency().currency, "EUR");
  saveBaseCurrency({ currency: "USD", quote: { rate: 1_096_900, date: "2026-11-27", source: "Frankfurter" } });
  assert.equal(loadBaseCurrency().currency, "USD");
  assert.equal(loadBaseCurrency().quote.rate, 1_096_900);
});

test("экспорт содержит всю книгу и метаданные формата", () => {
  const v = readDemo();
  const exp = buildExport(v.book, v.version, loadBaseCurrency());
  assert.equal(exp.format, "capital-os.export");
  assert.equal(exp.formatVersion, 1);
  assert.deepEqual(JSON.parse(JSON.stringify(exp)).book, v.book);
});
