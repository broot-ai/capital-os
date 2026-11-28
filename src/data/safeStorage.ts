/**
 * Безопасная обёртка над localStorage.
 * FIX(P2-storage): в Safari Private Mode, при переполнении квоты и в некоторых WebView
 * обращение к localStorage бросает исключение — оригинал в этом случае падал целиком
 * (белый экран). Настройки (тема, язык, маскировка) теперь не ломают запуск.
 * Запись финансовых данных по-прежнему сообщает об ошибке (см. useLedger).
 */
export const storage = {
  get(key: string): string | null {
    try {
      return localStorage.getItem(key);
    } catch {
      return null;
    }
  },
  set(key: string, value: string): void {
    try {
      localStorage.setItem(key, value);
    } catch {
      /* настройки не критичны */
    }
  },
  getJSON<T>(key: string): T | null {
    try {
      return JSON.parse(localStorage.getItem(key) || "null") as T | null;
    } catch {
      return null;
    }
  },
};
