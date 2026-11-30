# CAPITAL OS

**Your financial operating system.** Don't just track money. Build wealth.

Финансовое PWA: счета и кошельки, доходы, расходы, переводы, долги и займы с частичными погашениями, 7 валют, аналитика капитала, RU/EN, светлая и тёмная тема. Цель — коммерческий продукт в App Store и Google Play.

> **Статус 1.2.** Исходный код **восстановлен** из production-сборки 1.1 (исходники были утеряны). Поведение совпадает с оригиналом: интерфейс сверен попиксельно, финансовое ядро — на 8 000 случайных книг. Что именно восстановлено и как это проверено — в [docs/RECONSTRUCTION.md](docs/RECONSTRUCTION.md).

**iOS-приложение (SwiftUI + Liquid Glass):** см. [ios/README.md](ios/README.md).

## Быстрый старт

Нужен Node.js 20+.

```bash
npm install          # первый запуск создаст package-lock.json — закоммитьте его
npm run dev          # http://localhost:5173, локальный деморежим
npm test             # тесты финансового ядра, хранилища и локализации
npm run build        # production-сборка в dist/ (+ генерация sw.js)
npm run preview      # проверить сборку локально
```

Без переменных окружения приложение работает в **деморежиме**: данные хранятся в браузере (localStorage), при первом запуске создаётся демонстрационная книга.

## Облачный режим (Supabase) — необязательно

1. Создайте проект Supabase (бесплатный тариф подходит для разработки).
2. Примените миграции из `supabase/migrations/` (Supabase CLI: `supabase db push` или SQL Editor).
3. Скопируйте `.env.example` → `.env.local` и заполните `VITE_SUPABASE_URL`, `VITE_SUPABASE_ANON_KEY`.
4. В Authentication → Providers включите Email (и при желании Google / Apple), затем выставьте `VITE_AUTH_GOOGLE=1` / `VITE_AUTH_APPLE=1`.

Ключ `anon` публичный по замыслу Supabase. Защиту данных обеспечивают RLS и серверные функции (см. [SECURITY.md](SECURITY.md)). **`service_role`-ключ никогда не кладите в клиент и в репозиторий.**

## Проверки

| Команда | Что проверяет | Требования |
|---|---|---|
| `npm test` | 52 теста: ядро, эквивалентность оригиналу, хранилище, сброс, экспорт, локализация | Node 20+ |
| `npm run typecheck` | TypeScript strict | `npm install` |
| `node scripts/ui-smoke.mjs <url>` | 19 сквозных сценариев в браузере: доход/расход/перевод, долг и частичное погашение, валюты, языки, сохранение, сброс, мобильная вёрстка, PWA | `playwright` |
| `scripts/test-sql.sh` | 43 проверки SQL: RLS, права, версии, идемпотентность, долги, сброс, импорт, удаление аккаунта | PostgreSQL 14+ (`createdb`, `psql`) |
| `scripts/sql-crosscheck.sh` | Сервер принимает ровно те книги, что и клиент (401 книга) | PostgreSQL + `tsx` |

## Структура

```
src/
  core/         финансовое ядро: типы, деньги, проверки, расчёты (без React)
  data/         хранилище: деморежим, Supabase, курсы валют, экспорт
  components/   формы, модальные окна, раздел «Долги»
  i18n/         RU/EN
  styles/       дизайн-система (перенесена из 1.1 без изменений)
  App.tsx       оболочка, разделы, графики
supabase/       миграции и SQL-тесты
tests/          тесты ядра и эталон (оригинальное ядро 1.1)
recovered-build/ исходный архив 1.1 — не изменять
scripts/        UI-тест, SQL-тесты, сверка реконструкции
```

## Документация

[ARCHITECTURE](ARCHITECTURE.md) · [AUDIT](AUDIT.md) · [SECURITY](SECURITY.md) · [APP_STORE_READINESS](APP_STORE_READINESS.md) · [ROADMAP](ROADMAP.md) · [CHANGELOG](CHANGELOG.md) · [CLAUDE.md](CLAUDE.md) (правила для ИИ) · [Реконструкция](docs/RECONSTRUCTION.md)

## Ветки

- `main` — стабильная версия. На старте содержит только исходный архив 1.1 и описание.
- `recovery-backup` — неизменяемая копия исходного архива. **Не трогать.**
- `development` — текущая разработка. В `main` попадает только через Pull Request после одобрения владельца.

Действующая публикация на Netlify из этого репозитория **не управляется** и не меняется.
