/**
 * CAPITAL OS — финансовое ядро (чистые функции, без React и без хранилища).
 *
 * Перенесено из production-сборки 1:1 по поведению. Отличия от оригинала задокументированы
 * в CHANGELOG.md и помечены комментарием `FIX(...)`. Эквивалентность с оригиналом
 * проверяется тестами tests/oracle.test.ts на тысячах случайных книг.
 *
 * Книга (Book) считается неизменяемой: любое изменение создаёт новые массивы
 * (см. applyChange). На этом основан кэш погашений.
 */
import { applyRate, localDate } from "./money";
import {
  CURRENCIES,
  MAX_AMOUNT,
  RATE_ONE,
  type Account,
  type Book,
  type Collection,
  type Currency,
  type Entry,
  type EntryKind,
  type Summary,
} from "./types";

export const KIND_LABELS: Record<EntryKind, string> = {
  income: "Доход",
  expense: "Расход",
  transfer: "Перевод",
  lend: "Выдача займа",
  borrow: "Получение займа",
  repay: "Погашение",
};

/** Статусы долга. Строки одновременно являются ключами локализации. */
export const DEBT_STATUSES = ["Активная", "Частично погашенная", "Просроченная", "Погашенная"] as const;
export type DebtStatus = (typeof DEBT_STATUSES)[number];

export const emptyBook = (): Book => ({ accounts: [], entries: [] });

/** Учётная дата операции (YYYY-MM-DD). */
export const bookedDate = (entry: Entry): string => entry.booked || entry.date.slice(0, 10);

export const isLoan = (entry: Entry): boolean => entry.kind === "lend" || entry.kind === "borrow";

/**
 * FIX(P1-timezone): допуск на часовые пояса при проверке всей книги.
 * Оригинал отклонял книгу, если дата открытия счёта была «завтра» по локальным часам —
 * это случалось после перелёта на запад и полностью блокировало приложение
 * (данные не загружались, сброс тоже не работал). Новые счета по-прежнему
 * ограничены сегодняшней датой в форме.
 */
const CLOCK_TOLERANCE_MS = 14 * 60 * 60 * 1000;

/* ------------------------------------------------------------------ */
/* Погашения займов: O(E) один раз на книгу вместо O(E) на каждый займ. */
/* FIX(P1-performance): в оригинале outstanding() пробегал все операции */
/* для каждого займа на каждой точке графика (O(точки×счета×E²)).        */
/* ------------------------------------------------------------------ */
const repaymentCache = new WeakMap<Entry[], Map<string, number>>();

function repaymentsByLoan(book: Book): Map<string, number> {
  let totals = repaymentCache.get(book.entries);
  if (!totals) {
    totals = new Map();
    for (const e of book.entries)
      if (e.kind === "repay") totals.set(e.loan, (totals.get(e.loan) || 0) + (e.original ?? e.amount));
    repaymentCache.set(book.entries, totals);
  }
  return totals;
}

/** Остаток долга в валюте займа (минимальные единицы). */
export function outstanding(book: Book, loan: Entry): number {
  return (loan.original ?? loan.amount) - (repaymentsByLoan(book).get(loan.id) || 0);
}

/** Валюта операции: собственная (мультивалютная) или валюта счёта. */
export function entryCurrency(book: Book, entry: Entry): Currency {
  return entry.currency ?? book.accounts.find((a) => a.id === entry.account)!.currency;
}

/** Остаток долга в учётной валюте (EUR). */
export function outstandingBase(book: Book, loan: Entry): number {
  const account = book.accounts.find((a) => a.id === loan.account)!;
  return applyRate(applyRate(outstanding(book, loan), loan.fx ?? RATE_ONE), account.rate);
}

/** Отображаемое название: описание → категория → тип. */
export function entryTitle(entry: Entry): string {
  return entry.title.trim() || entry.category.trim() || KIND_LABELS[entry.kind];
}

export function debtStatus(book: Book, loan: Entry, today = localDate()): DebtStatus {
  const left = outstanding(book, loan);
  if (left === 0) return "Погашенная";
  if (loan.due && loan.due < today) return "Просроченная";
  if (left < (loan.original ?? loan.amount)) return "Частично погашенная";
  return "Активная";
}

/**
 * Влияние операции на остаток её счёта (в валюте счёта).
 * Доход, полученный заём и погашение выданного займа увеличивают остаток; остальное уменьшает.
 * Перевод уменьшает счёт-источник; зачисление на целевой счёт учитывается отдельно.
 * Обязательство (долг без движения денег) остаток не меняет.
 */
export function signedAmount(book: Book, entry: Entry): number {
  if (entry.recognition === "obligation") return 0;
  const inflow =
    entry.kind === "income" ||
    entry.kind === "borrow" ||
    (entry.kind === "repay" && book.entries.find((e) => e.id === entry.loan)?.kind === "lend");
  return entry.amount * (inflow ? 1 : -1);
}

/** Остатки по всем счетам в валютах счетов. */
export function accountBalances(book: Book): Map<string, number> {
  const balances = new Map(book.accounts.map((a) => [a.id, a.opening]));
  for (const e of book.entries) {
    balances.set(e.account, (balances.get(e.account) || 0) + signedAmount(book, e));
    if (e.kind === "transfer") balances.set(e.target, (balances.get(e.target) || 0) + e.received);
  }
  return balances;
}

/**
 * Сводка по книге на дату `asOf` для пространства `space` ("" — все пространства).
 * Доходы/расходы/поток считаются с даты `from` (по умолчанию — начало месяца `asOf`;
 * "" — за всё время). Все результаты — в EUR, минимальные единицы.
 */
export function summarize(book: Book, space = "", asOf = localDate(), from = asOf.slice(0, 7) + "-01"): Summary {
  const scoped: Book = {
    accounts: book.accounts.filter((a) => a.date <= asOf),
    entries: book.entries.filter((e) => bookedDate(e) <= asOf),
  };
  const balances = accountBalances(scoped);
  let cash = 0,
    assets = 0,
    liabilities = 0,
    income = 0,
    expense = 0,
    flow = 0;

  for (const account of scoped.accounts.filter((a) => !space || a.space === space)) {
    const balance = applyRate(balances.get(account.id) || 0, account.rate);
    cash += balance;
    assets += Math.max(balance, 0);
    liabilities += Math.max(-balance, 0);

    for (const e of scoped.entries) {
      if (e.account === account.id) {
        const base = applyRate(e.amount, account.rate);
        if (e.kind === "lend") assets += outstandingBase(scoped, e);
        if (e.kind === "borrow") liabilities += outstandingBase(scoped, e);
        if (bookedDate(e) >= from) {
          if (e.kind === "income") income += base;
          if (e.kind === "expense") expense += base;
          // Внутренние переводы не являются потоком; переводы в другое пространство — являются.
          if (e.kind !== "transfer" || (space && book.accounts.find((a) => a.id === e.target)?.space !== space))
            flow += applyRate(signedAmount(scoped, e), account.rate);
        }
      }
      if (
        e.kind === "transfer" &&
        e.target === account.id &&
        space &&
        book.accounts.find((a) => a.id === e.account)?.space !== space &&
        bookedDate(e) >= from
      )
        flow += applyRate(e.received, account.rate);
    }
  }

  return {
    cash,
    assets,
    liabilities,
    net: assets - liabilities,
    income,
    expense,
    flow,
    savings: income ? ((income - expense) / income) * 100 : null,
  };
}

const isSafeAmount = (n: unknown): n is number =>
  Number.isSafeInteger(n) && (n as number) > 0 && (n as number) <= MAX_AMOUNT;

/**
 * Полная проверка целостности книги. Бросает Error с текстом-ключом локализации.
 * Вызывается при каждой загрузке и перед каждой записью.
 */
export function validateBook(book: Book, now: number = Date.now()): void {
  const ids = new Set<string>();
  let turnover = 0n;
  const track = (amount: number, rate: number) => {
    turnover += BigInt(Math.abs(amount)) * BigInt(Math.max(RATE_ONE, rate));
    if (turnover > BigInt(Number.MAX_SAFE_INTEGER) * 1_000_000n)
      throw Error("Общий оборот книги превышает точный диапазон учёта");
  };
  const latestAccountDate = localDate(new Date(now + CLOCK_TOLERANCE_MS));

  for (const a of book.accounts as Account[]) {
    if (
      ids.has(a.id) ||
      !a.name.trim() ||
      !a.space.trim() ||
      !CURRENCIES.includes(a.currency) ||
      !Number.isSafeInteger(a.opening) ||
      Math.abs(a.opening) > MAX_AMOUNT ||
      !Number.isInteger(a.rate) ||
      a.rate < 1 ||
      a.rate > 1e8 ||
      (a.currency === "EUR" && a.rate !== RATE_ONE) ||
      !a.date ||
      a.date > latestAccountDate
    )
      throw Error("Проверьте параметры счёта");
    if (a.rateDate && (a.rateDate > a.date || !a.rateSource)) throw Error("Проверьте курс и дату курса");
    track(a.opening, a.rate);
    ids.add(a.id);
  }

  for (const e of book.entries) {
    const account = book.accounts.find((a) => a.id === e.account);
    const target = book.accounts.find((a) => a.id === e.target);
    if (ids.has(e.id)) throw Error("Идентификатор уже используется");
    if (!account) throw Error("Выберите существующий счёт");
    if (!e.title.trim() && (!["income", "expense"].includes(e.kind) || !e.category.trim()))
      throw Error("Введите описание операции");
    if (!(e.kind in KIND_LABELS)) throw Error("Выберите тип операции");
    if (!isSafeAmount(e.amount)) throw Error("Введите положительную сумму в пределах лимита");
    if (!Number.isFinite(Date.parse(e.date)) || bookedDate(e) < account.date)
      throw Error("Дата операции раньше открытия счёта");
    if (Date.parse(e.date) > now + 60_000) throw Error("Дата операции находится в будущем");
    if (
      (e.original !== undefined || e.currency !== undefined || e.fx !== undefined) &&
      (!e.currency ||
        !CURRENCIES.includes(e.currency) ||
        !isSafeAmount(e.original) ||
        !isSafeAmount(e.fx) ||
        applyRate(e.original, e.fx) !== e.amount ||
        (e.currency === account.currency && e.fx !== RATE_ONE) ||
        !e.fxSource?.trim() ||
        !e.fxDate?.match(/^\d{4}-\d{2}-\d{2}$/) ||
        e.fxDate > bookedDate(e))
    )
      throw Error("Проверьте курс и дату курса");
    if (
      e.recognition &&
      (!isLoan(e) ||
        e.recognition !== "obligation" ||
        !e.counterparty?.trim() ||
        !["low", "medium", "high"].includes(e.priority || "") ||
        !e.due)
    )
      throw Error("Проверьте параметры долга");
    ids.add(e.id);
    if (e.kind !== "transfer" && (e.target !== "" || e.received !== 0)) throw Error("Лишние параметры перевода");
    if (e.kind !== "repay" && e.loan !== "") throw Error("Лишняя ссылка на заём");
    if (e.due && e.due < bookedDate(e)) throw Error("Срок погашения раньше выдачи займа");
    if (
      e.kind === "transfer" &&
      (!target ||
        target.id === account.id ||
        bookedDate(e) < target.date ||
        !isSafeAmount(e.received) ||
        (account.currency === target.currency && e.amount !== e.received))
    )
      throw Error("Проверьте счёт зачисления и сумму перевода");
    track(e.amount, account.rate);
    if (e.kind === "transfer" && target) track(e.received, target.rate);
    if (e.kind === "repay") {
      const loan = book.entries.find((x) => x.id === e.loan);
      if (!loan || !isLoan(loan) || entryCurrency(book, loan) !== entryCurrency(book, e) || loan.date > e.date)
        throw Error("Платёж должен соответствовать займу и его дате");
    }
    if (isLoan(e) && outstanding(book, e) < 0) throw Error("Сумма платежей превышает долг");
  }
}

/**
 * Создание/замена (или удаление) записи с полной проверкой результата.
 * Возвращает новую книгу; исходная не меняется.
 */
export function applyChange(book: Book, collection: Collection, item: Account | Entry, deleting = false): Book {
  if (deleting && collection === "entries" && book.entries.some((e) => e.loan === item.id))
    throw Error("Сначала удалите связанные платежи");
  const list = book[collection] as Array<Account | Entry>;
  const next = {
    ...book,
    [collection]: deleting ? list.filter((x) => x.id !== item.id) : [...list.filter((x) => x.id !== item.id), item],
  } as Book;
  validateBook(next);
  return next;
}
