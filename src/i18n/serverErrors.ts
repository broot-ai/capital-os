/**
 * Перевод ошибок Supabase/сервера на русский. Ключ — английский текст ошибки.
 */
export const SERVER_ERRORS_RU: Record<string, string> = {
  "Invalid login credentials": "Неверная почта или пароль",
  "Email not confirmed": "Подтвердите адрес электронной почты",
  "User already registered": "Пользователь уже зарегистрирован",
  "Failed to fetch": "Не удалось подключиться к серверу",
  "Authorization required": "Войдите в аккаунт",
  "Debt overpaid": "Сумма платежей превышает долг",
  "Invalid FX snapshot": "Проверьте курс и дату курса",
  "Version conflict. Refresh and retry.": "Данные обновились. Откройте форму снова",
  "Currency and valuation rate are locked": "Нельзя изменить валюту или учётный курс счёта",
  "Missing record": "Запись отсутствует",
  "Duplicate record ID": "Идентификатор уже используется",
  "Invalid repayment": "Проверьте сумму, валюту и дату погашения",
  "Invalid due date": "Проверьте срок погашения",
  // --- Ошибки миграции supabase/migrations/20261128000001 (добавлено в 1.2) ---
  "Invalid account": "Проверьте параметры счёта",
  "Invalid entry": "Проверьте данные операции",
  "Invalid request": "Некорректный запрос",
  "Delete linked payments first": "Сначала удалите связанные платежи",
  "Account has transactions": "По счёту есть операции",
  "Cloud book is not empty": "Облачная книга уже содержит данные",
  "Book too large": "Книга превышает допустимый размер",
};
