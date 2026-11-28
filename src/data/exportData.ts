import type { BaseCurrencySetting, Book } from "../core/types";

/** Формат файла экспорта. Версия формата меняется при несовместимых изменениях. */
export interface CapitalExport {
  format: "capital-os.export";
  formatVersion: 1;
  exportedAt: string;
  bookVersion: number;
  baseCurrency: BaseCurrencySetting;
  book: Book;
}

export function buildExport(book: Book, bookVersion: number, baseCurrency: BaseCurrencySetting): CapitalExport {
  return {
    format: "capital-os.export",
    formatVersion: 1,
    exportedAt: new Date().toISOString(),
    bookVersion,
    baseCurrency,
    book,
  };
}

/** Скачать все финансовые данные пользователя одним JSON-файлом (переносимость данных, GDPR ст. 20). */
export function downloadExport(book: Book, bookVersion: number, baseCurrency: BaseCurrencySetting): void {
  const data = buildExport(book, bookVersion, baseCurrency);
  const url = URL.createObjectURL(new Blob([JSON.stringify(data, null, 2)], { type: "application/json" }));
  const link = document.createElement("a");
  link.href = url;
  link.download = "capital-os-" + data.exportedAt.slice(0, 10) + ".json";
  link.click();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}
