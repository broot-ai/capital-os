import { RATE_ONE, type Account, type Book, type Entry } from "../src/core/types";

export const OPEN = "2025-01-01";

export function account(id: string, extra: Partial<Account> = {}): Account {
  return {
    id,
    name: "Счёт " + id,
    space: "Личные",
    type: "Банк",
    currency: "EUR",
    opening: 0,
    rate: RATE_ONE,
    date: OPEN,
    ...extra,
  };
}

let seq = 0;
export function entry(extra: Partial<Entry> & Pick<Entry, "kind" | "amount">): Entry {
  const date = extra.date || "2025-03-10T12:00:00.000Z";
  return {
    id: "e" + ++seq,
    account: "main",
    title: "Тест",
    category: "",
    date,
    booked: date.slice(0, 10),
    target: "",
    received: 0,
    note: "",
    tags: "",
    loan: "",
    due: "",
    ...extra,
  };
}

export const book = (accounts: Account[], entries: Entry[] = []): Book => ({ accounts, entries });
