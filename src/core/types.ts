/**
 * CAPITAL OS — доменные типы финансовой книги.
 *
 * Единицы измерения (важно для всех расчётов):
 *  - Денежные суммы — целые числа в минимальных единицах (центы, копейки): 12,34 € → 1234.
 *  - Курсы — целые числа в миллионных долях: 1,085 → 1_085_000. Курс 1:1 = RATE_ONE.
 *  - Учётная валюта книги — EUR. `Account.rate` — сколько EUR за 1 единицу валюты счёта
 *    (зафиксирован на дату начального остатка и далее не меняется).
 *
 * Реконструировано из production-сборки CAPITAL OS 1.1 (см. docs/RECONSTRUCTION.md).
 */

export const CURRENCIES = ["EUR", "USD", "RUB", "AED", "CNY", "GBP", "CHF"] as const;
export type Currency = (typeof CURRENCIES)[number];

/** 1.0 в формате курса (миллионные доли). */
export const RATE_ONE = 1_000_000;
/** Максимальная сумма одной записи: 1e12 минимальных единиц = 10 млрд. */
export const MAX_AMOUNT = 1e12;

export type EntryKind = "income" | "expense" | "transfer" | "lend" | "borrow" | "repay";
export type Priority = "low" | "medium" | "high";

export interface Account {
  id: string;
  name: string;
  /** Финансовое пространство: «Личные», «Бизнес», … (свободный текст). */
  space: string;
  /** Тип: «Банк», «Кошелёк», «Накопления», «Инвестиции», «Кредитная карта». */
  type: string;
  currency: Currency;
  /** Начальный остаток в минимальных единицах валюты счёта. */
  opening: number;
  /** Учётный курс: EUR за 1 единицу валюты счёта, в миллионных долях. Для EUR = RATE_ONE. */
  rate: number;
  /** Дата начального остатка, YYYY-MM-DD (локальная). */
  date: string;
  rateSource?: string;
  rateDate?: string;
}

export interface Entry {
  id: string;
  kind: EntryKind;
  /** Счёт списания/зачисления. */
  account: string;
  /** Сумма в минимальных единицах валюты счёта (> 0). */
  amount: number;
  title: string;
  category: string;
  /** Момент операции, ISO 8601 (UTC). */
  date: string;
  /** Учётная (локальная) дата YYYY-MM-DD; если нет — берётся из `date`. */
  booked?: string;
  /** Для перевода — счёт зачисления, иначе "". */
  target: string;
  /** Для перевода — сумма зачисления в валюте целевого счёта, иначе 0. */
  received: number;
  note: string;
  tags: string;
  /** Для погашения — id займа (lend/borrow), иначе "". */
  loan: string;
  /** Срок погашения для lend/borrow, YYYY-MM-DD или "". */
  due: string;

  /* Мультивалютная операция: валюта операции ≠ валюта счёта. */
  original?: number;
  currency?: Currency;
  fx?: number;
  fxDate?: string;
  fxSource?: string;

  /* Долг без движения денег («обязательство»): учитывается только в активах/пассивах. */
  recognition?: "obligation";
  counterparty?: string;
  personNote?: string;
  priority?: Priority;
}

export interface Book {
  accounts: Account[];
  entries: Entry[];
}

export interface VersionedBook {
  version: number;
  book: Book;
}

export type Collection = "accounts" | "entries";

export interface Summary {
  /** Сумма денежных остатков (EUR, минимальные единицы). */
  cash: number;
  assets: number;
  liabilities: number;
  /** Чистый капитал = активы − обязательства. */
  net: number;
  income: number;
  expense: number;
  /** Денежный поток за период. */
  flow: number;
  /** Норма накоплений, % или null, если доходов нет. */
  savings: number | null;
}

export interface RateQuote {
  /** Курс в миллионных долях. */
  rate: number;
  date: string;
  source: string;
}

export interface BaseCurrencySetting {
  currency: Currency;
  /** Курс EUR → основная валюта. */
  quote: RateQuote;
}
