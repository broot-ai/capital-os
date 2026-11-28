/**
 * Локализация: каждая строка интерфейса, переданная в tr()/message(), имеет английский перевод.
 * Статический анализ исходников — ловит забытые переводы при добавлении новых экранов.
 */
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync, readdirSync } from "node:fs";
import { join } from "node:path";
import { EN } from "../src/i18n/en";
import { KIND_LABELS, DEBT_STATUSES } from "../src/core/ledger";

const files = (dir: string): string[] =>
  readdirSync(dir, { withFileTypes: true }).flatMap((d) =>
    d.isDirectory() ? files(join(dir, d.name)) : /\.tsx?$/.test(d.name) ? [join(dir, d.name)] : [],
  );

test("все литералы tr(\"…\") переведены", () => {
  const missing: string[] = [];
  for (const f of files("src")) {
    const src = readFileSync(f, "utf8");
    for (const m of src.matchAll(/\btr\(\s*"([^"]+)"\s*\)/g)) if (!Object.hasOwn(EN, m[1].trim())) missing.push(`${f}: ${m[1]}`);
  }
  assert.deepEqual(missing, []);
});

test("названия разделов, типов операций, статусов долга переведены", () => {
  const keys = [
    ...Object.values(KIND_LABELS),
    ...DEBT_STATUSES,
    "Обзор",
    "Операции",
    "Счета",
    "Аналитика",
    "Долги",
    "Профиль",
    "Добавить",
    "Обзор финансов",
    "Все операции",
    "Счета и кошельки",
    "Финансовая аналитика",
    "Долги и займы",
    "Сегодня",
    "7 дней",
    "Этот месяц",
    "Этот год",
    "Всё время",
  ];
  assert.deepEqual(keys.filter((k) => !Object.hasOwn(EN, k)), []);
});

test("все тексты ошибок ядра переведены", () => {
  const src = readFileSync("src/core/ledger.ts", "utf8") + readFileSync("src/core/money.ts", "utf8");
  const errors = [...src.matchAll(/Error\("([^"]+)"\)/g)].map((m) => m[1]);
  assert.ok(errors.length > 15);
  assert.deepEqual(errors.filter((e) => !Object.hasOwn(EN, e)), []);
});

test("переводы непустые", () => {
  assert.deepEqual(Object.entries(EN).filter(([, v]) => !v.trim()), []);
});
