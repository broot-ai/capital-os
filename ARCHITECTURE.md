# ARCHITECTURE — техническая архитектура CAPITAL OS

## Стек

| Слой | Технология | Примечание |
|---|---|---|
| UI | React 18.3.1, TypeScript (strict) | Версия React взята из сборки 1.1 |
| Графики | Recharts 2.x | AreaChart (капитал), BarChart (доходы/расходы) |
| Иконки | lucide-react 0.468.0 | Точная версия из сборки |
| Сборка | Vite 6 | Чанки как в 1.1: `charts` (React+Recharts), `database` (Supabase) |
| Стили | Plain CSS (скомпилированный Tailwind preflight + собственная дизайн-система) | Tailwind как зависимость не нужен |
| PWA | `manifest.webmanifest` + `sw.js`, генерируется плагином в `vite.config.ts` | Precache, офлайн-запуск |
| Backend | Supabase (Auth + PostgreSQL + RLS + RPC) | Необязательный, без него — деморежим |
| Mobile | Capacitor 7 (iOS / Android) | Конфиг готов, нативные проекты не созданы |

## Слои кода

```
┌──────────────────────────── UI (React) ────────────────────────────┐
│ App.tsx — оболочка, разделы (Обзор, Операции, Счета, Аналитика,     │
│           Долги, Профиль), графики, модальные окна                  │
│ components/ — EntryForm, RateFields, BaseCurrencyForm, DebtsView,   │
│               LoginDialog, Modal, Brand                             │
│ i18n/ — I18nProvider (tr, message), en.ts, serverErrors.ts          │
├──────────────────────────── data/ ─────────────────────────────────┤
│ useLedger — единый интерфейс книги: { book, save, reset, version }  │
│   ├─ demoStore — localStorage + Web Locks + версия (деморежим)      │
│   └─ supabase — select capital_books / rpc capital_write|reset      │
│ rates — курсы Frankfurter (ЕЦБ), кэш, основная валюта               │
│ exportData — экспорт JSON · safeStorage — безопасный localStorage   │
├──────────────────────────── core/ (чистые функции) ─────────────────┤
│ types — модель · money — parseMinor, applyRate, localDate           │
│ ledger — validateBook, applyChange, summarize, accountBalances,     │
│          outstanding, debtStatus, signedAmount · demo — демо-книга  │
└─────────────────────────────────────────────────────────────────────┘
```

Зависимости направлены только вниз: `core` не знает о React и хранилище. Это позволяет тестировать ядро в Node и переиспользовать его на сервере (Edge Functions) или в нативном виджете.

## Модель данных

- **Book** = `{ accounts: Account[], entries: Entry[] }`, версия — целое число.
- **Деньги** — целые минимальные единицы (центы). **Курсы** — целые миллионные доли.
- **Учётная валюта** — EUR. У каждого счёта есть `rate` (EUR за 1 единицу валюты счёта), зафиксированный на дату начального остатка (см. AUDIT P1-4).
- **Основная валюта отображения** — любая из 7. Пересчитывается из EUR по курсу `quote`, который пользователь подтверждает.
- **Entry.kind**: `income`, `expense`, `transfer` (с `target`/`received`), `lend`, `borrow` (займы, `due`, контрагент), `repay` (погашение, ссылка `loan`).
- **Мультивалютная операция**: `original` + `currency` + `fx` + `fxDate` + `fxSource`; `amount` всегда в валюте счёта и строго равен `applyRate(original, fx)`.
- **Обязательство** (`recognition: "obligation"`): долг без движения денег. Учитывается в активах/пассивах, на остатки не влияет.

### Ключевые расчёты (`core/ledger.ts`)

| Показатель | Формула |
|---|---|
| Остаток счёта | `opening + Σ signedAmount(entry) + Σ received (входящие переводы)` |
| Общий баланс (cash) | Σ остатков в EUR |
| Активы | Σ положительных остатков + остатки выданных займов |
| Обязательства | Σ отрицательных остатков (кредитки) + остатки полученных займов |
| Чистый капитал | Активы − Обязательства |
| Норма накоплений | (Доходы − Расходы) / Доходы × 100 % |
| Остаток долга | сумма займа − Σ погашений (в валюте займа) |

## Хранение и синхронизация

**Деморежим.** localStorage `capital-os.demo.v1` = `{ version, book }`. Запись: Web Locks → проверка версии → запись `version + 1`. Перечитывание: при фокусе окна, событии `storage` (другая вкладка) и раз в 30 с.

**Облако** (`supabase/migrations`):
- `capital_books(owner, book jsonb, version)` — RLS: читать только свою строку.
- `capital_write(expected, request_id, collection, item, deleting)` — проверка версии, идемпотентность, серверная валидация записи и инвариантов книги, история.
- `capital_reset(expected)`, `capital_import(book)` (перенос локальных данных в пустую облачную книгу), `capital_delete_account()`.
- `capital_history` — журнал изменений: аудит и основа для восстановления.
- `capital_requests` — обработанные `request_id`.

Ограничение текущей модели (книга одним документом) и план перехода на нормализованные таблицы — AUDIT P1-5, ROADMAP этап 2.

## PWA

`vite.config.ts → pwaServiceWorker()` после сборки генерирует `sw.js`:
- precache всех файлов `dist/`, имя кэша — хэш содержимого (новый релиз → старый кэш удаляется);
- `/` отдаётся из кэша: приложение запускается офлайн;
- внешние запросы (курсы, Supabase) не кэшируются.

## Мобильная архитектура (Capacitor)

```
dist/ (PWA) ──cap sync──► ios/App (WKWebView) ── плагины: Secure Storage, Biometric, Push, Camera
                       └► android/app (WebView)
```

Целевые нативные модули (ROADMAP этап 3): Face ID / Touch ID (разблокировка), Keychain/Keystore (ключ шифрования локальной БД и токен сессии), SQLite + шифрование вместо localStorage, Push-уведомления (сроки долгов), сканирование чеков (камера + OCR), виджеты iOS (WidgetKit, данные через App Group), подписки (StoreKit 2 / Google Play Billing через RevenueCat или нативно).

Ядро `core/` переносится без изменений. Слой `data/` получает реализацию для SQLite. UI остаётся общим.

## Сборка

`vite.config.ts`: `manualChunks` повторяет 1.1 (`charts`, `database`). `__APP_VERSION__` (major.minor из package.json) показывается в профиле.

## iOS-приложение (`ios/`, с 29.11.2026)

Нативный SwiftUI (iOS 26, Liquid Glass) вместо обёртки Capacitor — решение владельца. `capacitor.config.ts` остаётся как вариант для Android.

```
ios/CapitalCore (Swift Package, только Foundation)  ← порт src/core, сверка на общих JSON-фикстурах
ios/CapitalOS
  App/        CapitalOSApp, RootView (TabView + tabViewBottomAccessory), блокировка, шторка
  Model/      AppSettings (UserDefaults), LedgerStore (JSON-файл, Data Protection), AppState, Services
              (курсы Frankfurter, Face ID, локальные уведомления)
  Design/     палитра веб-версии, фон, GlassCard, AmountText (моноширинные цифры)
  Views/      Overview, Transactions, Analytics, Debts, Accounts, формы, Profile/настройки
  Localization/ WebStrings (генерируется из src/i18n/en.ts) + ExtraStrings (только iOS)
```

Формат данных и файла экспорта у iOS и веб-версии один и тот же, поэтому книгу можно переносить в обе стороны.
