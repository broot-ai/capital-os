import { createContext, useContext, useEffect, useState, type ReactNode } from "react";
import { EN } from "./en";
import { SERVER_ERRORS_RU } from "./serverErrors";
import { storage } from "../data/safeStorage";

export type Language = "ru" | "en";
const LOCALES: Record<Language, string> = { ru: "ru-RU", en: "en-GB" };
const LANGUAGE_KEY = "capital.language";

const I18nContext = createContext<{ language: Language; toggle: () => void }>({ language: "ru", toggle: () => {} });

export function I18nProvider({ children }: { children: ReactNode }) {
  const [language, setLanguage] = useState<Language>(() => (storage.get(LANGUAGE_KEY) === "en" ? "en" : "ru"));
  useEffect(() => {
    document.documentElement.lang = language;
    document.title = language === "en" ? "CAPITAL OS · Financial dashboard" : "CAPITAL OS · Финансовая панель";
    storage.set(LANGUAGE_KEY, language);
  }, [language]);
  return (
    <I18nContext.Provider value={{ language, toggle: () => setLanguage((l) => (l === "ru" ? "en" : "ru")) }}>
      {children}
    </I18nContext.Provider>
  );
}

/**
 * tr(text)      — перевод интерфейсной строки (русский — исходный язык, ключ = текст).
 * message(err)  — безопасный текст ошибки: известные ключи переводятся,
 *                 неизвестные технические ошибки заменяются общей фразой (не показываем внутренности).
 */
export function useI18n() {
  const { language, toggle } = useContext(I18nContext);
  const tr = (text: string): string =>
    language === "en" && Object.hasOwn(EN, text.trim()) ? text.replace(text.trim(), () => EN[text.trim()]) : text;
  const message = (text: string): string =>
    Object.hasOwn(EN, text.trim())
      ? tr(text)
      : Object.hasOwn(SERVER_ERRORS_RU, text)
        ? language === "ru"
          ? SERVER_ERRORS_RU[text]
          : text
        : language === "en"
          ? "Could not complete the request. Check your inputs and connection."
          : "Не удалось выполнить запрос. Проверьте данные и подключение.";
  return { language, locale: LOCALES[language], tr, toggle, message };
}
