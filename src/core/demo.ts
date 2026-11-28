import { localDate } from "./money";
import { RATE_ONE, type Account, type Book, type Entry, type EntryKind } from "./types";

/**
 * Демонстрационная книга: 4 счёта, ~60 операций за полгода, один заём со сроком.
 * Перенесена из оригинала без изменений (суммы, даты, названия).
 */
export function createDemoBook(now: Date = new Date()): Book {
  const daysAgo = (n: number) => {
    const d = new Date(now);
    d.setDate(d.getDate() - n);
    return d;
  };

  const accounts: Account[] = (
    [
      ["main", "Основной счёт", "Личные", "Банк", 1_834_000],
      ["reserve", "Резерв", "Личные", "Накопления", 3_600_000],
      ["studio", "Studio North", "Бизнес", "Банк", 1_280_000],
      ["cash", "Наличные", "Личные", "Кошелёк", 85_000],
    ] as const
  ).map(([id, name, space, type, opening]) => ({
    id,
    name,
    space,
    type,
    opening,
    rate: RATE_ONE,
    currency: "EUR",
    date: localDate(daysAgo(366)),
  }));

  const entries: Entry[] = [];
  function add(
    days: number,
    kind: EntryKind,
    amount: number,
    title: string,
    category: string,
    account = "main",
    extra: Partial<Entry> = {},
  ) {
    const at = daysAgo(days);
    at.setHours(days ? 14 : 0, 0, 0, 0);
    entries.push({
      id: "demo-" + entries.length,
      kind,
      amount,
      title,
      category,
      account,
      date: at.toISOString(),
      booked: localDate(at),
      target: "",
      received: 0,
      note: "",
      tags: "",
      loan: "",
      due: "",
      ...extra,
    });
  }

  for (let i = 180; i > 4; i -= 6) {
    add(i, "income", 68_000 + (i % 7) * 16_000, "Studio North", "Услуги", "studio");
    add(i - 2, "expense", 38_000 + (i % 5) * 12_000, "Поставщик", "Материалы", "studio");
  }
  add(14, "borrow", 240_000, "Оборудование студии", "Заём", "studio", { due: localDate(daysAgo(-8)) });
  add(4, "income", 320_000, "Studio North", "Оплата проекта", "studio");
  add(3, "expense", 12_900, "Adobe Creative Cloud", "Подписки", "studio");
  add(2, "transfer", 65_000, "В резерв", "Перевод", "main", { target: "reserve", received: 65_000 });
  add(1, "expense", 8_490, "REWE", "Продукты");
  add(0, "income", 245_000, "Дизайн-консалтинг", "Услуги", "studio");

  return { accounts, entries };
}
