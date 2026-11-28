import { localDate, parseMinor } from "../core/money";
import { CURRENCIES, MAX_AMOUNT, RATE_ONE, type BaseCurrencySetting, type Currency, type RateQuote } from "../core/types";
import { storage } from "./safeStorage";

export const BASE_CURRENCY_KEY = "capital.base.v11";
const RATE_ENDPOINT = "https://api.frankfurter.dev/v2/rate/";

export const identityQuote = (): RateQuote => ({ rate: RATE_ONE, date: localDate(), source: "1:1" });
export const rateCacheKey = (from: Currency, to: Currency) => "capital.rate." + from + "." + to;

const isValidQuote = (q: unknown): q is RateQuote =>
  !!q &&
  Number.isSafeInteger((q as RateQuote).rate) &&
  (q as RateQuote).rate > 0 &&
  (q as RateQuote).rate <= MAX_AMOUNT &&
  typeof (q as RateQuote).date == "string";

/** Основная валюта отображения и курс EUR → основная валюта. */
export function loadBaseCurrency(): BaseCurrencySetting {
  const saved = storage.getJSON<BaseCurrencySetting>(BASE_CURRENCY_KEY);
  return saved && CURRENCIES.includes(saved.currency) && isValidQuote(saved.quote)
    ? saved
    : { currency: "EUR", quote: identityQuote() };
}

export function saveBaseCurrency(setting: BaseCurrencySetting): void {
  storage.set(BASE_CURRENCY_KEY, JSON.stringify(setting));
}

/** Чтение полей курса (fx, fxDate, fxSource) из формы. */
export function readRateFields(form: FormData): RateQuote {
  const rate = parseMinor(String(form.get("fx")), 6);
  const date = String(form.get("fxDate"));
  const source = String(form.get("fxSource"));
  if (rate <= 0 || rate > MAX_AMOUNT || !date || date > localDate()) throw Error("Проверьте курс и дату курса");
  return { rate, date, source };
}

/** Последний сохранённый курс пары (или null). */
export function cachedRate(from: Currency, to: Currency): RateQuote | null {
  const q = storage.getJSON<RateQuote>(rateCacheKey(from, to));
  return isValidQuote(q) && typeof q.source == "string" ? q : null;
}

/**
 * Курс ЕЦБ через Frankfurter на дату `asOf` (или ближайшую предыдущую рабочую).
 * Ответ строго проверяется; при любой проблеме — исключение (пользователь вводит курс вручную).
 */
export async function fetchRate(from: Currency, to: Currency, asOf: string): Promise<RateQuote> {
  const res = await fetch(RATE_ENDPOINT + from + "/" + to + "?date=" + asOf, { signal: AbortSignal.timeout(10_000) });
  if (!res.ok) throw Error();
  const body = await res.json();
  const rate = Math.round(body.rate * 1e6);
  if (
    body.base !== from ||
    body.quote !== to ||
    !Number.isSafeInteger(rate) ||
    rate <= 0 ||
    rate > MAX_AMOUNT ||
    !/^\d{4}-\d{2}-\d{2}$/.test(body.date) ||
    body.date > asOf
  )
    throw Error();
  const quote = { rate, date: body.date, source: "Frankfurter" };
  storage.set(rateCacheKey(from, to), JSON.stringify(quote));
  return quote;
}
