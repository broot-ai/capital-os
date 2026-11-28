/**
 * Сквозной UI-тест CAPITAL OS в настоящем браузере (Playwright + Chromium).
 * Использование: node scripts/ui-smoke.mjs <baseUrl> [--expect-original]
 * Требует установленный playwright (npm i -D playwright && npx playwright install chromium)
 * или переменную PLAYWRIGHT_MODULE с путём к модулю.
 * Сеть к API курсов блокируется: проверяется ручной ввод курса (как при недоступном API).
 */
const pwPath = process.env.PLAYWRIGHT_MODULE || "playwright";
const { chromium } = await import(pwPath);
const [base, flag] = process.argv.slice(2);
const isOriginal = flag === "--expect-original";

const results = [];
async function step(name, fn) {
  try {
    await fn();
    results.push(["ok", name]);
  } catch (e) {
    results.push(["FAIL", name, String(e.message).split("\n")[0]]);
  }
}
const expect = (cond, msg) => {
  if (!cond) throw new Error(msg);
};

const browser = await chromium.launch();
const ctx = await browser.newContext({ viewport: { width: 1440, height: 1000 }, locale: "ru-RU", timezoneId: "Europe/Berlin", serviceWorkers: "block" });
await ctx.route(/frankfurter/, (r) => r.abort());
const page = await ctx.newPage();
page.setDefaultTimeout(5000);
const pageErrors = [];
page.on("pageerror", (e) => pageErrors.push(e.message));
await page.goto(base);
await page.evaluate(() => localStorage.clear());
await page.reload({ waitUntil: "networkidle" });

const nav = (name) => page.locator(`aside nav button:has-text("${name}"), aside .profile`).filter({ hasText: name }).first().click();
/** Текст без различий между обычными и неразрывными пробелами (Intl использует U+00A0/U+202F). */
const norm = (s) => s.replace(/[\s\u00a0\u202f]+/g, " ").trim();
const text = async (locator) => norm(await locator.innerText({ timeout: 5000 }));
const accountRow = (name) => text(page.locator(".panel.accounts .acct", { hasText: name }).locator("b"));
const dialog = () => page.locator("dialog[open]");
async function newEntry(kind, fill) {
  await page.locator(".intro .primary").click();
  await dialog().locator('label:has-text("Тип операции") select').selectOption(kind);
  await fill(dialog());
  await dialog().locator("button.submit").click();
  await dialog().waitFor({ state: "detached" });
}

await step("демо-данные загружены", async () => {
  expect((await accountRow("Основной счёт")) === "17 605,10 €", await accountRow("Основной счёт"));
});

await step("доход увеличивает остаток счёта", async () => {
  await newEntry("income", async (d) => {
    await d.locator('input[name="amount"]').fill("100,50");
    await d.locator('input[name="title"]').fill("Тест доход");
  });
  expect((await accountRow("Основной счёт")) === "17 705,60 €", await accountRow("Основной счёт"));
});

await step("расход уменьшает остаток счёта", async () => {
  await newEntry("expense", async (d) => {
    await d.locator('input[name="amount"]').fill("0,60");
  });
  expect((await accountRow("Основной счёт")) === "17 705,00 €", await accountRow("Основной счёт"));
});

await step("перевод между счетами", async () => {
  await newEntry("transfer", async (d) => {
    await d.locator('label:has-text("Куда перевести") select').selectOption("reserve");
    await d.locator('input[name="amount"]').fill("5");
    await d.locator('input[name="title"]').fill("Тест перевод");
  });
  expect((await accountRow("Основной счёт")) === "17 700,00 €", "main " + (await accountRow("Основной счёт")));
  expect((await accountRow("Резерв")) === "36 655,00 €", "reserve " + (await accountRow("Резерв")));
});

await step("слишком точная сумма отклоняется с сообщением", async () => {
  await page.locator(".intro .primary").click();
  await dialog().locator('input[name="amount"]').fill("1,001");
  await dialog().locator("button.submit").click();
  await dialog().locator('[role="alert"]').waitFor();
  expect((await dialog().locator('[role="alert"]').innerText()).includes("Проверьте точность"), "нет сообщения");
  await dialog().locator("header button").click();
});

await step("долг и частичное погашение", async () => {
  await nav("Долги");
  await page.locator('button:has-text("Новый долг")').click();
  const d = dialog();
  await d.locator('input[name="amount"]').fill("300");
  await d.locator('input[name="title"]').fill("Тест долг");
  await d.locator('input[name="counterparty"]').fill("Иван");
  await d.locator('input[name="due"]').fill("2099-01-01");
  await d.locator("button.submit").click();
  await d.waitFor({ state: "detached" });
  const line = page.locator(".debt-line", { hasText: "Тест долг" });
  expect((await text(line.locator("b"))) === "300,00 €", await text(line.locator("b")));
  await line.locator('button[aria-label="Внести платёж"]').click();
  expect((await dialog().locator('input[name="amount"]').inputValue()) === "300", "предзаполнение остатка");
  await dialog().locator('input[name="amount"]').fill("100");
  await dialog().locator("button.submit").click();
  await dialog().waitFor({ state: "detached" });
  expect((await text(line.locator("b"))) === "200,00 €", "остаток " + (await text(line.locator("b"))));
  expect((await line.locator(".status").innerText()) === "Частично погашенная", await line.locator(".status").innerText());
});

await step("переплата долга отклоняется", async () => {
  const line = page.locator(".debt-line", { hasText: "Тест долг" });
  await line.locator('button[aria-label="Внести платёж"]').click();
  await dialog().locator('input[name="amount"]').fill("200,01");
  await dialog().locator("button.submit").click();
  await dialog().locator('[role="alert"]').waitFor();
  expect((await dialog().locator('[role="alert"]').innerText()).includes("превышает долг"), "нет сообщения о переплате");
  await dialog().locator("header button").click();
});

await step("счёт в USD с ручным курсом и пересчёт в капитал", async () => {
  await nav("Обзор");
  const before = await page.locator(".balance-card strong").innerText();
  await page.locator('button[aria-label="Создать счёт"]').click();
  const d = dialog();
  await d.locator('input[name="title"]').fill("Доллары");
  await d.locator('label:has-text("Валюта") select').selectOption("USD");
  await d.locator('input[name="amount"]').fill("1000");
  await d.locator('input[name="fx"]').fill("0,92");
  await d.locator("button.submit").click();
  await d.waitFor({ state: "detached" });
  expect((await accountRow("Доллары")) === "1 000,00 $", await accountRow("Доллары"));
  const after = await page.locator(".balance-card strong").innerText();
  const num = (s) => Number(s.replace(/[^\d]/g, ""));
  expect(num(after) - num(before) === 920, `${before} → ${after}`);
});

await step("данные сохраняются после перезагрузки", async () => {
  await page.reload({ waitUntil: "networkidle" });
  expect((await accountRow("Доллары")) === "1 000,00 $", "нет счёта после перезагрузки");
  // 17 700 − 100 (платёж по долгу списан с основного счёта) = 17 600
  expect((await accountRow("Основной счёт")) === "17 600,00 €", await accountRow("Основной счёт"));
});

await step("основная валюта USD с подтверждением курса", async () => {
  await page.locator("select.quick-currency").selectOption("USD");
  await dialog().locator('input[name="fx"]').fill("1,1");
  await dialog().locator('button.textbtn:has-text("Сохранить")').click();
  await dialog().waitFor({ state: "detached" });
  const total = await page.locator(".balance-card strong").innerText();
  expect(total.includes("$"), total);
  await page.locator("select.quick-currency").selectOption("EUR");
  await page.waitForTimeout(200);
  expect((await page.locator(".balance-card strong").innerText()).includes("€"), "возврат к EUR");
});

await step("маскировка сумм", async () => {
  await page.locator('button[aria-label="Скрыть или показать суммы"]').click();
  expect((await page.locator(".balance-card strong").innerText()) === "••••", "не скрыто");
  await page.locator('button[aria-label="Скрыть или показать суммы"]').click();
});

await step("переключение языка RU → EN → RU", async () => {
  await page.locator("button.lang-switch").click();
  expect((await page.locator("h1").innerText()) === "Financial overview", await page.locator("h1").innerText());
  expect((await page.locator("aside nav").innerText()).includes("Transactions"), "меню не переведено");
  await page.reload({ waitUntil: "networkidle" });
  expect((await page.locator("h1").innerText()) === "Financial overview", "язык не сохранился");
  await page.locator("button.lang-switch").click();
  expect((await page.locator("h1").innerText()) === "Обзор финансов", "обратно на русский");
});

await step("история операций: поиск", async () => {
  await nav("Операции");
  await page.locator('input[placeholder="Найти операцию"]').fill("Тест перевод");
  const rows = page.locator(".table button.tr");
  expect((await rows.count()) === 1, "найдено " + (await rows.count()));
});

await step("удаление операции пересчитывает остаток", async () => {
  await page.locator(".table button.tr").first().click();
  await dialog().locator("button.danger").click();
  await dialog().locator("button.danger").click();
  await dialog().waitFor({ state: "detached" });
  await nav("Обзор");
  // удалён перевод на 5 € → деньги вернулись на основной счёт
  expect((await accountRow("Основной счёт")) === "17 605,00 €", await accountRow("Основной счёт"));
});

await step("полный сброс данных", async () => {
  await nav("Профиль");
  await page.locator(".reset-zone button.danger").first().click();
  await dialog().locator("button.danger").click();
  await dialog().waitFor({ state: "detached" });
  expect((await page.locator(".panel.accounts").innerText()).includes("Добавьте первый счёт"), "счета остались");
  expect((await page.locator("select.quick-currency").inputValue()) === "EUR", "валюта");
});

await step("повреждённые данные можно сбросить из профиля", async () => {
  await page.evaluate(() => localStorage.setItem("capital-os.demo.v1", "{broken"));
  await page.reload({ waitUntil: "networkidle" });
  await page.locator('[role="alert"]').first().waitFor({ timeout: 3000 });
  await nav("Профиль");
  await page.locator(".reset-zone button.danger").first().click();
  await dialog().locator("button.danger").click();
  await dialog().waitFor({ state: "detached", timeout: 3000 });
  await page.reload({ waitUntil: "networkidle" });
  expect((await page.locator('[role="alert"]').count()) === 0, "ошибка осталась после сброса");
});

await step("мобильная вёрстка: нижняя навигация и отсутствие горизонтальной прокрутки", async () => {
  await page.setViewportSize({ width: 375, height: 812 });
  await page.evaluate(() => localStorage.clear());
  await page.reload({ waitUntil: "networkidle" });
  expect(await page.locator("nav.bottom").isVisible(), "нет нижней навигации");
  for (const v of ["Обзор", "Операции", "Аналитика", "Долги", "Профиль"]) {
    await page.locator(`nav.bottom button:has-text("${v}")`).click();
    const overflow = await page.evaluate(() => document.documentElement.scrollWidth - window.innerWidth);
    expect(overflow <= 0, `${v}: горизонтальный сдвиг ${overflow}px`);
  }
});

await step("PWA: manifest и иконки доступны", async () => {
  const m = await (await page.request.get(base + "manifest.webmanifest")).json();
  expect(m.short_name === "CAPITAL OS" && m.display === "standalone", "manifest");
  for (const i of m.icons) expect((await page.request.get(base + i.src.slice(1))).ok(), i.src);
});

await step("нет ошибок JavaScript", async () => {
  expect(pageErrors.length === 0, pageErrors.join("; "));
});

await browser.close();
for (const r of results) console.log(r.join(" — "));
const failed = results.filter((r) => r[0] === "FAIL").length;
console.log(`\n${results.length - failed}/${results.length} проверок пройдено${isOriginal ? " (оригинал 1.1)" : ""}`);
process.exitCode = failed ? 1 : 0;
