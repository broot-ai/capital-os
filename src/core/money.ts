import { MAX_AMOUNT, RATE_ONE } from "./types";

/**
 * Локальная календарная дата в формате YYYY-MM-DD (по часовому поясу устройства).
 */
export function localDate(d: Date = new Date()): string {
  return new Date(d.getTime() - d.getTimezoneOffset() * 60_000).toISOString().slice(0, 10);
}

/**
 * Разбор введённой пользователем суммы/курса в целые минимальные единицы без потери точности.
 * "12,5" при decimals=2 → 1250; "1.085" при decimals=6 → 1085000.
 * Никаких операций с плавающей точкой над дробной частью.
 */
export function parseMinor(text: string, decimals = 2): number {
  const normalized = text.trim().replace(",", ".");
  if (!new RegExp("^-?\\d+(?:\\.\\d{1," + decimals + "})?$").test(normalized))
    throw Error("Проверьте точность суммы или курса");
  const [whole, fraction = ""] = normalized.replace("-", "").split(".");
  const value = Number(whole + fraction.padEnd(decimals, "0")) * (normalized.startsWith("-") ? -1 : 1);
  if (!Number.isSafeInteger(value) || Math.abs(value) > MAX_AMOUNT) throw Error("Значение слишком велико");
  return value;
}

/**
 * Пересчёт суммы по курсу (курс в миллионных долях) с округлением половины вверх по модулю.
 * Используется BigInt, чтобы произведение не теряло точность.
 */
export function applyRate(amount: number, rate: number): number {
  const product = BigInt(Math.abs(amount)) * BigInt(rate);
  return Math.sign(amount) * Number((product + 500_000n) / 1_000_000n);
}

export { RATE_ONE };
