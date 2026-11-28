import { Fragment, useEffect, useMemo, useState } from "react";
import {
  Area,
  AreaChart,
  Bar,
  BarChart,
  CartesianGrid,
  ResponsiveContainer,
  Tooltip,
  XAxis,
  YAxis,
} from "recharts";
import {
  ArrowDownLeft,
  ArrowLeftRight,
  ArrowUpRight,
  BriefcaseBusiness,
  CalendarDays,
  ChartColumn,
  ChevronRight,
  CircleUserRound,
  CreditCard,
  Eye,
  EyeOff,
  Grid2x2,
  HandCoins,
  Landmark,
  Layers,
  Menu,
  Moon,
  Pencil,
  Plus,
  ReceiptText,
  Search,
  ShoppingBasket,
  Sun,
  Trash2,
  Wallet,
  type LucideIcon,
} from "lucide-react";
import {
  accountBalances,
  bookedDate,
  entryCurrency,
  entryTitle,
  isLoan,
  KIND_LABELS,
  outstanding,
  signedAmount,
  summarize,
} from "./core/ledger";
import { applyRate, localDate } from "./core/money";
import { CURRENCIES, type BaseCurrencySetting, type Currency, type Entry, type EntryKind } from "./core/types";
import { fetchRate, identityQuote, loadBaseCurrency, saveBaseCurrency } from "./data/rates";
import { storage } from "./data/safeStorage";
import { supabase } from "./data/supabase";
import { useLedger } from "./data/useLedger";
import { downloadExport } from "./data/exportData";
import { useI18n } from "./i18n/I18nProvider";
import { BaseCurrencyForm } from "./components/BaseCurrencyForm";
import { Brand } from "./components/Brand";
import { DebtsView } from "./components/DebtsView";
import { EntryForm } from "./components/EntryForm";
import { LoginDialog } from "./components/LoginDialog";
import { Modal } from "./components/Modal";

/** Разделы приложения. Ключ — русское название (оно же ключ локализации и маршрута). */
type View = "Обзор" | "Операции" | "Счета" | "Аналитика" | "Долги" | "Профиль";
type Dialog = "" | "entry" | "account" | "detail" | "delete" | "currency" | "reset" | "login" | "deleteAccount";

const NAV: Array<[View, LucideIcon]> = [
  ["Обзор", Grid2x2],
  ["Операции", ArrowLeftRight],
  ["Счета", Wallet],
  ["Аналитика", ChartColumn],
  ["Долги", HandCoins],
];
const PAGE_TITLES: Record<View, string> = {
  Обзор: "Обзор финансов",
  Операции: "Все операции",
  Счета: "Счета и кошельки",
  Аналитика: "Финансовая аналитика",
  Долги: "Долги и займы",
  Профиль: "Профиль",
};
const CHART_COLORS = ["#9f91ff", "#60d8bc", "#71a9f3", "#e5ba78"];
const ACCOUNT_ICONS = [CreditCard, Landmark, BriefcaseBusiness, Wallet];
const PERIODS = ["Сегодня", "7 дней", "Этот месяц", "Этот год", "Всё время"];
const PERIOD_CAPTIONS = ["За сегодня", "За последние 7 дней", "За текущий месяц", "За текущий год", "За всё время"];
const RANGES: Array<[number, string]> = [
  [7, "1Н"],
  [30, "1М"],
  [90, "3М"],
  [365, "1Г"],
  [0, "Все"],
];
/** Максимум точек на графике капитала. */
const MAX_POINTS = 64;

function daysAgo(n: number): string {
  const d = new Date();
  d.setDate(d.getDate() - n);
  return localDate(d);
}

export function App() {
  const { tr, message, locale, language, toggle } = useI18n();
  const [resetVersion, setResetVersion] = useState(0);
  const [base, setBase] = useState<BaseCurrencySetting>(loadBaseCurrency);
  const formatDate = (value: string, options?: Intl.DateTimeFormatOptions) =>
    new Date(value.length === 10 ? value + "T12:00:00" : value).toLocaleDateString(locale, options);

  const ledger = useLedger();
  const book = ledger.book;
  const [view, setView] = useState<View>("Обзор");
  const [space, setSpace] = useState("");
  const [range, setRange] = useState(90);
  const [period, setPeriod] = useState(2);
  const [masked, setMasked] = useState(storage.get("capital.mask") === "1");
  const [light, setLight] = useState(storage.get("capital.theme") === "light");
  const [menuOpen, setMenuOpen] = useState(false);
  const [dialog, setDialog] = useState<Dialog>("");
  const [selected, setSelected] = useState<Entry>();
  const [loanForPayment, setLoanForPayment] = useState<Entry>();
  const [formKind, setFormKind] = useState<EntryKind>();
  const [query, setQuery] = useState("");
  const [kindFilter, setKindFilter] = useState("");
  const [accountFilter, setAccountFilter] = useState("");
  const [notice, setNotice] = useState("");
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    document.documentElement.dataset.theme = light ? "light" : "dark";
    storage.set("capital.theme", light ? "light" : "dark");
  }, [light]);
  useEffect(() => {
    storage.set("capital.mask", masked ? "1" : "0");
  }, [masked]);
  useEffect(() => {
    setDialog("");
    setSpace("");
    setAccountFilter("");
    setSelected(undefined);
    setLoanForPayment(undefined);
  }, [ledger.user]);

  const [visibleCount, setVisibleCount] = useState(10);
  const [pendingCurrency, setPendingCurrency] = useState<Currency>();
  const [switchingCurrency, setSwitchingCurrency] = useState(false);
  useEffect(() => setVisibleCount(10), [query, kindFilter, accountFilter, space, view, ledger.user]);

  /** Быстрая смена основной валюты: берём сегодняшний курс, иначе — просим подтвердить. */
  async function switchCurrency(currency: Currency) {
    setSwitchingCurrency(true);
    try {
      const quote = currency === "EUR" ? identityQuote() : await fetchRate("EUR", currency, localDate());
      if (quote.date !== localDate()) throw Error();
      const next = { currency, quote };
      saveBaseCurrency(next);
      setBase(next);
    } catch {
      setPendingCurrency(currency);
      setDialog("currency");
    } finally {
      setSwitchingCurrency(false);
    }
  }

  /**
   * Форматирование денег. Без `currency` сумма считается в EUR и пересчитывается
   * в основную валюту; с `currency` — показывается как есть в этой валюте.
   */
  const money = (amount: number, currency?: Currency, whole = false) =>
    masked
      ? "••••"
      : new Intl.NumberFormat(locale, {
          style: "currency",
          currency: currency || base.currency,
          minimumFractionDigits: whole ? 0 : 2,
          maximumFractionDigits: whole ? 0 : 2,
        }).format((currency ? amount : applyRate(amount, base.quote.rate)) / 100);

  const today = localDate();
  const periodStart = [today, daysAgo(6), today.slice(0, 7) + "-01", today.slice(0, 4) + "-01-01", ""][period];
  const periodCaption = PERIOD_CAPTIONS[period];
  const scopedAccounts = book.accounts.filter((a) => !space || a.space === space);
  const summary = summarize(book, space, today, view === "Обзор" ? periodStart : undefined);
  const balances = accountBalances(book);
  const scopedEntries = book.entries
    .filter((e) => scopedAccounts.some((a) => a.id === e.account || a.id === e.target))
    .sort((a, b) => bookedDate(b).localeCompare(bookedDate(a)) || b.date.localeCompare(a.date));
  const historyEntries = scopedEntries
    .filter((e) => !e.recognition)
    .filter(
      (e) =>
        (!kindFilter || e.kind === kindFilter) &&
        (!accountFilter || e.account === accountFilter || e.target === accountFilter) &&
        [e.title, e.category, e.note, e.tags].join(" ").toLowerCase().includes(query.toLowerCase()),
    );
  const series = useMemo(() => {
    const first = book.accounts.map((a) => a.date).sort()[0] || localDate();
    const days = range || Math.max(1, Math.ceil((Date.now() - Date.parse(first)) / 864e5));
    const points = Math.min(days, MAX_POINTS);
    return Array.from({ length: points + 1 }, (_, i) => {
      const d = daysAgo(Math.round(days * (1 - i / points)));
      return { d, v: summarize(book, space, d).net / 100 };
    });
  }, [book, range, space]);
  const change = summary.net - series[0].v * 100;
  const startNet = series[0].v * 100;
  const loans = scopedEntries.filter(isLoan);
  const openLoans = loans.filter((e) => outstanding(book, e) > 0);

  function go(next: View) {
    setView(next);
    setMenuOpen(false);
    setQuery("");
    setKindFilter("");
    setAccountFilter("");
    window.scrollTo(0, 0);
  }
  function openForm(kind?: EntryKind, loan?: Entry) {
    setSelected(undefined);
    setLoanForPayment(loan);
    setFormKind(kind);
    setDialog(book.accounts.length ? "entry" : "account");
    setMenuOpen(false);
  }
  function inspect(entry: Entry) {
    setSelected(entry);
    setDialog("detail");
    setNotice("");
  }
  function openAccount(accountId: string) {
    go("Операции");
    setAccountFilter(accountId);
  }

  const themeButton = (
    <button className="icon" title={tr("Переключить тему")} aria-label={tr("Переключить тему")} onClick={() => setLight(!light)}>
      {light ? <Moon /> : <Sun />}
    </button>
  );

  function accountList() {
    return scopedAccounts.length ? (
      scopedAccounts.map((a, i) => {
        const Icon = ACCOUNT_ICONS[i % 4];
        return (
          <button key={a.id} className="acct" onClick={() => openAccount(a.id)}>
            <span className={"tile c" + (i % 4)}>
              <Icon size={19} />
            </span>
            <span className="grow">
              <strong>{a.name}</strong>
              <small>
                {a.space} · {a.currency}
              </small>
            </span>
            <b>{money(balances.get(a.id) || 0, a.currency)}</b>
          </button>
        );
      })
    ) : (
      <p className="empty">{tr("Добавьте первый счёт.")} </p>
    );
  }

  function entryTable(entries: Entry[], grouped = false) {
    return entries.length ? (
      <div className="table">
        <div className="tr headrow">
          <span>{tr("Операция")} </span>
          <span>{tr("Счёт")} </span>
          <span>{tr(grouped ? "Время" : "Дата")}</span>
          <span>{tr("Сумма")} </span>
        </div>
        {entries.map((e, i) => {
          const account = book.accounts.find((a) => a.id === e.account)!;
          // FIX(P3-i18n): иконка «Продукты» распознаётся и для английской категории.
          const Icon =
            e.kind === "transfer"
              ? ArrowLeftRight
              : e.category === "Продукты" || e.category === "Groceries"
                ? ShoppingBasket
                : e.kind === "income"
                  ? ArrowDownLeft
                  : ReceiptText;
          return (
            <Fragment key={e.id}>
              {grouped && (i === 0 || bookedDate(entries[i - 1]) !== bookedDate(e)) && (
                <h3 className="date-heading">
                  <time dateTime={bookedDate(e)}>
                    {formatDate(bookedDate(e) + "T12:00:00", { day: "numeric", month: "long", year: "numeric" })}
                  </time>
                </h3>
              )}
              <button className="tr" onClick={() => inspect(e)}>
                <span className="rowname">
                  <span className={"tile " + (e.kind === "income" ? "c1" : e.kind === "transfer" ? "c0" : "plain")}>
                    <Icon size={17} />
                  </span>
                  <span>
                    <strong>{entryTitle(e)}</strong>
                    {e.title.trim() && <small>{e.category}</small>}
                  </span>
                </span>
                <span>{account.name}</span>
                <span>
                  {grouped
                    ? new Date(e.date).toLocaleTimeString(locale, { hour: "2-digit", minute: "2-digit" })
                    : formatDate(bookedDate(e) + "T12:00:00", { day: "numeric", month: "short" })}
                </span>
                <b className={e.kind === "income" ? "green" : ""}>
                  {e.kind === "transfer" ? "" : signedAmount(book, e) > 0 ? "+" : "−"}
                  {money(e.original ?? e.amount, entryCurrency(book, e))}
                </b>
              </button>
            </Fragment>
          );
        })}
      </div>
    ) : (
      <p className="empty">{tr("Операций по выбранным условиям пока нет.")} </p>
    );
  }

  function netWorthChart() {
    return (
      <section className="panel graph">
        <div className="sectiontitle">
          <h2>{tr("Динамика капитала")} </h2>
          <span className="legend">
            <i />
            {tr("Чистый капитал")}{" "}
          </span>
        </div>
        <div className="graphmeta">
          <div>
            <strong className="big">{money(summary.net, undefined, true)}</strong>
            <span className={"change " + (change < 0 ? "neg" : "")}>
              {change >= 0 ? <ArrowUpRight size={13} /> : <ArrowDownLeft size={13} />}{" "}
              {masked
                ? "•••"
                : startNet
                  ? (Math.abs(change / startNet) * 100).toLocaleString(locale, { maximumFractionDigits: 1 }) + "%"
                  : money(Math.abs(change), undefined, true)}
            </span>
          </div>
          <div className="seg">
            {RANGES.map(([days, label]) => (
              <button key={days} aria-pressed={range === days} className={range === days ? "sel" : ""} onClick={() => setRange(days)}>
                {tr(label)}
              </button>
            ))}
          </div>
        </div>
        <div className="chart">
          <ResponsiveContainer width="100%" height="100%">
            <AreaChart data={series} margin={{ top: 12, left: 0, right: 8, bottom: 0 }}>
              <defs>
                <linearGradient id="fill" x1="0" y1="0" x2="0" y2="1">
                  <stop offset="0%" stopColor="#42d9b1" stopOpacity={0.3} />
                  <stop offset="100%" stopColor="#42d9b1" stopOpacity={0.01} />
                </linearGradient>
              </defs>
              <CartesianGrid stroke="var(--line)" strokeDasharray="3 5" vertical={false} />
              <XAxis
                dataKey="d"
                minTickGap={25}
                tickFormatter={(d) => formatDate(d, { day: "numeric", month: "short" })}
                axisLine={false}
                tickLine={false}
                tick={{ fill: "var(--muted)", fontSize: 12 }}
              />
              <YAxis
                width={55}
                domain={["auto", "auto"]}
                tickCount={4}
                tickFormatter={(v) =>
                  masked
                    ? "•••"
                    : new Intl.NumberFormat(locale, { notation: "compact" }).format(
                        applyRate(Math.round(Number(v) * 100), base.quote.rate) / 100,
                      )
                }
                axisLine={false}
                tickLine={false}
                tick={{ fill: "var(--muted)", fontSize: 12 }}
              />
              <Tooltip
                formatter={(v) => [money(Number(v) * 100), tr("Капитал")]}
                labelFormatter={(d) => formatDate(d, { day: "numeric", month: "long", year: "numeric" })}
                contentStyle={{ background: "var(--panel)", border: "1px solid var(--line)", borderRadius: 10 }}
              />
              <Area type="linear" dataKey="v" stroke="#54dfb6" strokeWidth={2.8} fill="url(#fill)" isAnimationActive={false} />
            </AreaChart>
          </ResponsiveContainer>
        </div>
      </section>
    );
  }

  const byCategory = new Map<string, number>();
  for (const e of scopedEntries.filter((x) => x.kind === "expense" && bookedDate(x).slice(0, 7) === localDate().slice(0, 7))) {
    const account = book.accounts.find((a) => a.id === e.account)!;
    byCategory.set(e.category, (byCategory.get(e.category) || 0) + applyRate(e.amount, account.rate));
  }
  const kpis: Array<[string, number, LucideIcon, string]> = [
    ["Общий баланс", summary.cash, Wallet, "c0"],
    ["Доходы", summary.income, ArrowDownLeft, "c1"],
    ["Расходы", summary.expense, ArrowUpRight, "c3"],
  ];
  const monthly = Array.from({ length: 6 }, (_, i) => {
    const now = new Date();
    const monthEnd = new Date(now.getFullYear(), now.getMonth() - 5 + i + 1, 0);
    const s = summarize(book, space, localDate(monthEnd));
    return { month: formatDate(localDate(monthEnd), { month: "short" }), Доходы: s.income / 100, Расходы: s.expense / 100 };
  });

  const account = (id: string) => book.accounts.find((a) => a.id === id);

  return (
    <div className="app">
      {menuOpen && <button className="scrim" aria-label={tr("Закрыть меню")} onClick={() => setMenuOpen(false)} />}
      <aside className={menuOpen ? "side shown" : "side"}>
        <Brand />
        <div className="navlabel">{tr("Рабочее пространство")} </div>
        <nav>
          {NAV.map(([name, Icon]) => (
            <button key={name} className={view === name ? "active" : ""} onClick={() => go(name)}>
              <Icon size={19} />
              {tr(name)}
            </button>
          ))}
        </nav>
        <div className="sidefoot">
          <button className={"profile " + (view === "Профиль" ? "active" : "")} onClick={() => go("Профиль")}>
            <span className="avatar">
              <CircleUserRound />
            </span>
            <span>
              <strong>{ledger.session ? tr("Мой профиль") : tr("Демо-профиль")}</strong>
              <small>{tr("Настройки профиля")} </small>
            </span>
            <ChevronRight size={16} />
          </button>
        </div>
      </aside>
      <main>
        <header className="top">
          <div className="crumb">
            <button className="icon mobile" aria-label={tr("Открыть меню")} onClick={() => setMenuOpen(true)}>
              <Menu />
            </button>
            <Layers size={16} />
            <span>{tr("Пространство")} </span>
            <span className="slash">/</span>
            <b>{tr(view)}</b>
          </div>
          <div className="tools">
            <span className="demolabel">
              <i />
              {ledger.session ? tr("Облако") : tr("Деморежим")}
            </span>
            <button
              className="icon"
              title={tr("Скрыть или показать суммы")}
              aria-label={tr("Скрыть или показать суммы")}
              onClick={() => setMasked(!masked)}
            >
              {masked ? <EyeOff /> : <Eye />}
            </button>
            <button
              className="icon lang-switch"
              aria-label={language === "ru" ? "Switch to English" : "Переключить на русский"}
              onClick={toggle}
            >
              {language === "ru" ? "EN" : "RU"}
            </button>
            {view === "Обзор" && (
              <select
                className="quick-currency"
                aria-label={tr("Основная валюта")}
                disabled={switchingCurrency}
                value={base.currency}
                onChange={(e) => switchCurrency(e.target.value as Currency)}
              >
                {CURRENCIES.map((c) => (
                  <option key={c}>{c}</option>
                ))}
              </select>
            )}
            {themeButton}
          </div>
        </header>
        <div className="content">
          <div className="intro">
            <div>
              <div className="date">
                <CalendarDays size={14} />
                {formatDate(localDate(), { weekday: "long", day: "numeric", month: "long", year: "numeric" })}
              </div>
              <h1>{tr(PAGE_TITLES[view])}</h1>
            </div>
            <button className="primary" onClick={() => openForm()}>
              <Plus size={18} />
              {tr("Добавить операцию")}{" "}
            </button>
          </div>
          <div className="overview-controls">
            <div className="scope">
              <Layers size={15} />
              <select
                aria-label={tr("Финансовое пространство")}
                value={space}
                onChange={(e) => {
                  setSpace(e.target.value);
                  setAccountFilter("");
                }}
              >
                <option value="">{tr("Все пространства")} </option>
                {[...new Set(book.accounts.map((a) => a.space))].map((s) => (
                  <option key={s}>{s}</option>
                ))}
              </select>
            </div>
            {view === "Обзор" && (
              <label className="report-slider">
                <span>{tr(PERIODS[period])}</span>
                <input
                  type="range"
                  min="0"
                  max={PERIODS.length - 1}
                  step="1"
                  value={period}
                  aria-label={tr("Период обзора")}
                  aria-valuetext={tr(PERIODS[period])}
                  onChange={(e) => setPeriod(Number(e.target.value))}
                />
              </label>
            )}
          </div>
          {base.currency !== "EUR" && view !== "Обзор" && view !== "Профиль" && (
            <small className="rate-summary">
              {base.currency} · {tr("Дата курса")} {formatDate(base.quote.date + "T12:00:00", { dateStyle: "medium" })}{" "}
              {base.quote.date < today && tr("Используется предыдущий курс")}
            </small>
          )}
          {ledger.error && (
            <p role="alert">
              {message(ledger.error)} <button onClick={ledger.refresh}>{tr("Обновить")} </button>
            </p>
          )}
          {ledger.loading ? (
            <p className="empty">{tr("Загрузка данных…")} </p>
          ) : (
            <>
              {view === "Обзор" && (
                <>
                  <div className="kpis">
                    {kpis.map(([label, value, Icon, tone], i) =>
                      i === 0 ? (
                        <article key={label} className="panel kpi balance-card">
                          <div className="balance-label">
                            <span className={"tile " + tone}>
                              <Icon size={18} />
                            </span>
                            <span>{tr(label)}</span>
                          </div>
                          <section className="balance-value">
                            <strong>{money(value, undefined, true)}</strong>
                            {base.currency !== "EUR" && (
                              <small>
                                {tr("Курс на")}{" "}
                                <time dateTime={base.quote.date}>{formatDate(base.quote.date, { dateStyle: "medium" })}</time>
                                {base.quote.date < today && <span>{tr("Используется предыдущий курс")}</span>}
                              </small>
                            )}
                          </section>
                        </article>
                      ) : (
                        <article key={label} className="panel kpi">
                          <div>
                            <span className={"tile " + tone}>
                              <Icon size={18} />
                            </span>
                            <span>{tr(label)}</span>
                          </div>
                          <strong>{money(value, undefined, true)}</strong>
                          <small>{tr(periodCaption)}</small>
                        </article>
                      ),
                    )}
                  </div>
                  <div className="middle">
                    {netWorthChart()}
                    <section className="panel accounts">
                      <div className="sectiontitle">
                        <h2>
                          {tr("Мои счета")} <small>{scopedAccounts.length}</small>
                        </h2>
                        <button className="icon" aria-label={tr("Создать счёт")} onClick={() => setDialog("account")}>
                          <Plus size={16} />
                        </button>
                      </div>
                      {accountList()}
                    </section>
                  </div>
                  <div className="payments">
                    <section className="panel">
                      <h2>{tr("Предстоящие платежи")} </h2>
                      {openLoans
                        .filter((e) => e.due && e.kind === "borrow")
                        .sort((a, b) => a.due.localeCompare(b.due))
                        .slice(0, 3)
                        .map((e) => (
                          <button key={e.id} className="acct" onClick={() => inspect(e)}>
                            <span className="grow">
                              <strong>{entryTitle(e)}</strong>
                              <small>
                                {e.due < localDate() ? tr("Просрочен · ") : ""}
                                {formatDate(e.due + "T12:00:00", { dateStyle: "medium" })}
                              </small>
                            </span>
                            {money(outstanding(book, e), entryCurrency(book, e))}
                          </button>
                        ))}
                      {!openLoans.some((e) => e.due && e.kind === "borrow") && (
                        <p className="empty">{tr("Платежей со сроком пока нет.")} </p>
                      )}
                    </section>
                  </div>
                </>
              )}
              {view === "Операции" && (
                <section className="panel">
                  <div className="filters">
                    <label className="search">
                      <Search size={17} />
                      <input placeholder={tr("Найти операцию")} value={query} onChange={(e) => setQuery(e.target.value)} />
                    </label>
                    <select aria-label={tr("Тип операции")} value={kindFilter} onChange={(e) => setKindFilter(e.target.value)}>
                      <option value="">{tr("Все типы")} </option>
                      {Object.entries(KIND_LABELS).map(([k, label]) => (
                        <option key={k} value={k}>
                          {tr(label)}
                        </option>
                      ))}
                    </select>
                    <select
                      aria-label={tr("Фильтр по счёту")}
                      value={accountFilter}
                      onChange={(e) => setAccountFilter(e.target.value)}
                    >
                      <option value="">{tr("Все счета")} </option>
                      {scopedAccounts.map((a) => (
                        <option key={a.id} value={a.id}>
                          {a.name}
                        </option>
                      ))}
                    </select>
                  </div>
                  {entryTable(historyEntries.slice(0, visibleCount), true)}
                  {visibleCount < historyEntries.length && (
                    <button className="more-history" onClick={() => setVisibleCount((n) => n + 10)}>
                      {tr("Ещё")}
                    </button>
                  )}
                </section>
              )}
              {view === "Счета" && (
                <section className="panel">
                  <div className="sectiontitle">
                    <h2>{tr("Счета и остатки")} </h2>
                    <button className="textbtn" onClick={() => setDialog("account")}>
                      <Plus size={16} />
                      {tr("Новый счёт")}{" "}
                    </button>
                  </div>
                  {accountList()}
                </section>
              )}
              {view === "Долги" && <DebtsView book={book} items={loans} money={money} inspect={inspect} add={openForm} />}
              {view === "Аналитика" && (
                <>
                  {netWorthChart()}
                  <div className="middle lower">
                    <section className="panel">
                      <h2>{tr("Доходы и расходы")} </h2>
                      <div className="legend">
                        <i />
                        {tr("Доходы")} <i style={{ background: CHART_COLORS[0] }} />
                        {tr("Расходы")}{" "}
                      </div>
                      <div className="chart">
                        <ResponsiveContainer>
                          <BarChart data={monthly}>
                            <XAxis dataKey="month" tick={{ fill: "var(--muted)" }} />
                            <Tooltip formatter={(v) => money(Number(v) * 100)} contentStyle={{ background: "var(--panel)" }} />
                            <Bar name={tr("Доходы")} dataKey="Доходы" fill={CHART_COLORS[1]} radius={[4, 4, 0, 0]} />
                            <Bar name={tr("Расходы")} dataKey="Расходы" fill={CHART_COLORS[0]} radius={[4, 4, 0, 0]} />
                          </BarChart>
                        </ResponsiveContainer>
                      </div>
                    </section>
                    <section className="panel">
                      <h2>{tr("За текущий месяц")} </h2>
                      <div className="fact">
                        {tr("Норма накоплений")}{" "}
                        <b>
                          {masked
                            ? "•••"
                            : summary.savings === null
                              ? "—"
                              : summary.savings.toLocaleString(locale, { maximumFractionDigits: 1 }) + "%"}
                        </b>
                      </div>
                      <small>{tr("(Доходы − расходы) / доходы × 100%")} </small>
                    </section>
                  </div>
                  <div className="lower">
                    <section className="panel">
                      <h2>{tr("Расходы по категориям")} </h2>
                      {!byCategory.size && <p className="empty">{tr("Расходов в этом месяце пока нет.")} </p>}
                      {[...byCategory]
                        .sort((a, b) => b[1] - a[1])
                        .map(([category, value], i) => (
                          <div key={category}>
                            <div className="fact">
                              {category}
                              <b>{money(value)}</b>
                            </div>
                            <div className="track">
                              <i style={{ width: (100 * value) / summary.expense + "%", background: CHART_COLORS[i % 4] }} />
                            </div>
                          </div>
                        ))}
                    </section>
                  </div>
                </>
              )}
              {view === "Профиль" && (
                <section className="panel">
                  <h2>{ledger.session?.user.email || tr("Демо-профиль")}</h2>
                  <BaseCurrencyForm current={base} save={setBase} />
                  <p>
                    {ledger.session
                      ? tr("Облачная тестовая книга. Используйте демонстрационные данные.")
                      : tr("Демонстрационные данные сохраняются в этом браузере.")}
                  </p>
                  <button
                    className="primary"
                    onClick={async () => {
                      if (ledger.session) {
                        const res = await supabase!.auth.signOut();
                        if (res.error) setNotice(res.error.message);
                      } else setDialog("login");
                    }}
                  >
                    {ledger.session ? tr("Выйти") : tr("Подключение Supabase")}
                  </button>
                  {notice && <p role="status">{message(notice)}</p>}
                  <div className="fact">
                    {tr("Версия")} <b>CAPITAL OS {__APP_VERSION__}</b>
                  </div>
                  <div className="reset-zone">
                    <button className="textbtn" onClick={() => downloadExport(book, ledger.version, base)}>
                      {tr("Экспорт данных (JSON)")}
                    </button>
                    <button
                      className="textbtn danger"
                      onClick={() => {
                        setNotice("");
                        setResetVersion(ledger.version);
                        setDialog("reset");
                      }}
                    >
                      {tr("Сбросить финансовые данные")}
                    </button>
                    {ledger.session && (
                      <button className="textbtn danger" onClick={() => setDialog("deleteAccount")}>
                        {tr("Удалить аккаунт")}
                      </button>
                    )}
                  </div>
                </section>
              )}
            </>
          )}
        </div>
      </main>
      <nav className="bottom">
        {(
          [
            ["Обзор", Grid2x2],
            ["Операции", ArrowLeftRight],
            ["Добавить", Plus],
            ["Аналитика", ChartColumn],
            ["Долги", HandCoins],
            ["Профиль", CircleUserRound],
          ] as Array<[string, LucideIcon]>
        ).map(([name, Icon]) => (
          <button
            key={name}
            className={view === name ? "current" : ""}
            onClick={() => (name === "Добавить" ? openForm() : go(name as View))}
          >
            <Icon size={20} />
            {tr(name)}
          </button>
        ))}
      </nav>

      {(dialog === "entry" || dialog === "account") && (
        <EntryForm
          key={dialog + ledger.user + (selected?.id || "")}
          mode={dialog}
          obligation={view === "Долги" && !selected && formKind === "borrow"}
          book={book}
          entry={dialog === "entry" ? selected : undefined}
          loan={loanForPayment}
          kind={formKind}
          save={async (collection, item) => {
            // Защита от редактирования устаревшей версии операции.
            if (
              selected &&
              dialog === "entry" &&
              JSON.stringify(book.entries.find((e) => e.id === selected.id)) !== JSON.stringify(selected)
            )
              throw Error("Операция изменилась. Откройте её снова.");
            await ledger.save(collection, item);
          }}
          close={() => setDialog("")}
        />
      )}

      {dialog === "currency" && (
        <Modal title={tr("Основная валюта")} close={() => setDialog("")}>
          <p>{tr("Подтвердите курс для выбранной валюты.")}</p>
          <BaseCurrencyForm
            initialCurrency={pendingCurrency}
            current={base}
            save={(next) => {
              setBase(next);
              setDialog("");
            }}
          />
        </Modal>
      )}

      {dialog === "reset" && (
        <Modal
          title={tr("Сбросить финансовые данные?")}
          close={() => {
            if (!busy) setDialog("");
          }}
        >
          <p>
            {tr(
              ledger.user === "demo"
                ? "Будут удалены все счета, операции и долги демопрофиля в этом браузере."
                : "Будут удалены все счета, операции, долги и история изменений вашего аккаунта.",
            )}
          </p>
          <p>{tr("Отменить сброс невозможно. Язык, тема и основная валюта сохранятся.")}</p>
          {notice && <p role="alert">{message(notice)}</p>}
          <div className="actions">
            <button disabled={busy} onClick={() => setDialog("")}>
              {tr("Отмена")}
            </button>
            <button
              className="danger"
              disabled={busy}
              onClick={async () => {
                setBusy(true);
                setNotice("");
                try {
                  await ledger.reset(resetVersion);
                  setSpace("");
                  setAccountFilter("");
                  setKindFilter("");
                  setQuery("");
                  setSelected(undefined);
                  setLoanForPayment(undefined);
                  setDialog("");
                  go("Обзор");
                } catch (e) {
                  setNotice((e as Error).message);
                } finally {
                  setBusy(false);
                }
              }}
            >
              {tr("Удалить все финансовые данные")}
            </button>
          </div>
        </Modal>
      )}

      {dialog === "deleteAccount" && (
        <Modal title={tr("Удалить аккаунт?")} close={() => !busy && setDialog("")}>
          <p>{tr("Аккаунт, все финансовые данные и история изменений будут удалены без возможности восстановления.")}</p>
          {notice && <p role="alert">{message(notice)}</p>}
          <div className="actions">
            <button disabled={busy} onClick={() => setDialog("")}>
              {tr("Отмена")}
            </button>
            <button
              className="danger"
              disabled={busy}
              onClick={async () => {
                setBusy(true);
                setNotice("");
                try {
                  const res = await supabase!.rpc("capital_delete_account");
                  if (res.error) throw res.error;
                  await supabase!.auth.signOut();
                  setDialog("");
                } catch (e) {
                  setNotice((e as Error).message);
                } finally {
                  setBusy(false);
                }
              }}
            >
              {tr("Удалить аккаунт")}
            </button>
          </div>
        </Modal>
      )}

      {dialog === "login" && <LoginDialog close={() => setDialog("")} />}

      {dialog === "detail" && selected && (
        <Modal title={entryTitle(selected)} close={() => setDialog("")}>
          <div className="detail">
            <strong className="big">{money(selected.original ?? selected.amount, entryCurrency(book, selected))}</strong>
            {Object.entries({
              Тип: tr(KIND_LABELS[selected.kind]),
              [selected.kind === "borrow" ? "Кому я должен" : "Кто мне должен"]: selected.counterparty,
              "Сведения о человеке или организации": selected.personNote,
              Приоритет: selected.priority
                ? tr({ low: "Низкий", medium: "Средний", high: "Высокий" }[selected.priority])
                : "",
              "Сумма по счёту": selected.fx ? money(selected.amount, account(selected.account)?.currency) : "",
              "Курс операции":
                selected.fx && !masked
                  ? (selected.fx / 1e6).toLocaleString(locale, { maximumFractionDigits: 6 }) +
                    " · " +
                    (selected.fxSource === "Manual" ? tr("Ручной ввод") : selected.fxSource) +
                    " · " +
                    formatDate(selected.fxDate + "T12:00:00", { dateStyle: "medium" })
                  : "",
              Категория: selected.category,
              Счёт: account(selected.account)?.name,
              Дата: new Date(selected.date).toLocaleString(locale),
              Зачисление: selected.target
                ? money(selected.received, account(selected.target)?.currency) + " · " + account(selected.target)?.name
                : "",
              "Курс сделки":
                selected.target && !masked
                  ? (selected.received / selected.amount).toLocaleString(locale, { maximumFractionDigits: 6 }) +
                    tr(" · ручной, ") +
                    formatDate(bookedDate(selected), { dateStyle: "medium" })
                  : "",
              Срок: selected.due ? formatDate(selected.due + "T12:00:00", { dateStyle: "medium" }) : "",
              Комментарий: selected.note,
              Теги: selected.tags,
            })
              .filter(([, value]) => value)
              .map(([label, value]) => (
                <div key={label} className="fact">
                  {tr(label)}
                  <b>{value}</b>
                </div>
              ))}
            {isLoan(selected) && (
              <>
                <h3>{tr("История погашений")} </h3>
                {book.entries
                  .filter((e) => e.loan === selected.id)
                  .map((e) => (
                    <button key={e.id} className="fact history-payment" onClick={() => inspect(e)}>
                      {formatDate(e.date, { day: "numeric", month: "short" })}
                      <b>{money(e.original ?? e.amount, entryCurrency(book, e))}</b>
                    </button>
                  ))}
                <div className="fact">
                  {tr("Остаток")} <b>{money(outstanding(book, selected), entryCurrency(book, selected))}</b>
                </div>
              </>
            )}
            <div className="actions">
              <button
                onClick={() => {
                  setFormKind(selected.kind);
                  setLoanForPayment(undefined);
                  setDialog("entry");
                }}
              >
                <Pencil size={15} />
                {tr("Изменить")}{" "}
              </button>
              <button className="danger" onClick={() => setDialog("delete")}>
                <Trash2 size={15} />
                {tr("Удалить")}{" "}
              </button>
            </div>
          </div>
        </Modal>
      )}

      {dialog === "delete" && selected && (
        <Modal title={tr("Удалить операцию?")} close={() => setDialog("")}>
          <p>
            «{entryTitle(selected)}
            {tr("» будет удалена. Остатки по счетам пересчитаются.")}{" "}
          </p>
          <div className="actions">
            <button onClick={() => setDialog("detail")}>{tr("Отмена")} </button>
            <button
              className="danger"
              disabled={busy}
              onClick={async () => {
                setBusy(true);
                try {
                  if (JSON.stringify(book.entries.find((e) => e.id === selected.id)) !== JSON.stringify(selected))
                    throw Error("Операция изменилась. Откройте её снова.");
                  await ledger.save("entries", selected, true);
                  setDialog("");
                } catch (e) {
                  setNotice((e as Error).message);
                } finally {
                  setBusy(false);
                }
              }}
            >
              {tr("Удалить")}{" "}
            </button>
          </div>
          {notice && <p role="alert">{message(notice)}</p>}
        </Modal>
      )}
    </div>
  );
}
