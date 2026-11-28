import { validateBook } from "../core/ledger";
import { createDemoBook } from "../core/demo";
import type { Book, VersionedBook } from "../core/types";

/** Ключ демо-книги в localStorage. Формат: { version, book }. */
export const DEMO_KEY = "capital-os.demo.v1";

/** Чтение демо-книги; при первом запуске создаётся демонстрационная книга. */
export function readDemo(): VersionedBook {
  const raw = localStorage.getItem(DEMO_KEY);
  if (!raw) {
    const fresh = { version: 0, book: createDemoBook() };
    localStorage.setItem(DEMO_KEY, JSON.stringify(fresh));
    return fresh;
  }
  const parsed = JSON.parse(raw) as VersionedBook;
  validateBook(parsed.book);
  return parsed;
}

/**
 * Запись с оптимистичной блокировкой: запись принимается, только если версия в хранилище
 * совпадает с той, от которой строилось изменение (защита от параллельных вкладок).
 * Web Locks API сериализует записи между вкладками.
 *
 * FIX(P1-reset): при сбросе (`force`) повреждённая книга не проверяется — иначе
 * испорченные данные блокировали и загрузку, и сброс одновременно.
 */
export async function writeDemo(book: Book, expectedVersion: number, force = false): Promise<void> {
  const write = () => {
    let current: number;
    try {
      current = readDemo().version;
    } catch (error) {
      if (!force) throw error;
      current = expectedVersion;
    }
    if (current !== expectedVersion) throw Error("Данные обновились. Откройте форму снова");
    localStorage.setItem(DEMO_KEY, JSON.stringify({ book, version: expectedVersion + 1 }));
  };
  if (navigator.locks) await navigator.locks.request(DEMO_KEY, write);
  else write();
}
