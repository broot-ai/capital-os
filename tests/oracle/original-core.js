// @ts-nocheck
/**
 * ЭТАЛОН (оракул) для тестов: финансовое ядро CAPITAL OS 1.1, извлечённое из production-сборки
 * recovered-build/assets/index-*.js (строки ядра, отформатированы prettier, БЕЗ ИЗМЕНЕНИЙ логики).
 * Не используется в приложении. Нужен, чтобы доказать, что src/core ведёт себя так же, как оригинал.
 */
/* eslint-disable */
const te = ["EUR", "USD", "RUB", "AED", "CNY", "GBP", "CHF"],
  Se = () => ({ accounts: [], entries: [] }),
  D = (t = new Date()) =>
    new Date(t.getTime() - t.getTimezoneOffset() * 6e4)
      .toISOString()
      .slice(0, 10),
  oe = {
    income: "Доход",
    expense: "Расход",
    transfer: "Перевод",
    lend: "Выдача займа",
    borrow: "Получение займа",
    repay: "Погашение",
  };
function Ce(t, a = 2) {
  const c = t.trim().replace(",", ".");
  if (!new RegExp("^-?\\d+(?:\\.\\d{1," + a + "})?$").test(c))
    throw Error("Проверьте точность суммы или курса");
  const [h, r = ""] = c.replace("-", "").split("."),
    i = Number(h + r.padEnd(a, "0")) * (c.startsWith("-") ? -1 : 1);
  if (!Number.isSafeInteger(i) || Math.abs(i) > 1e12)
    throw Error("Значение слишком велико");
  return i;
}
function _(t, a) {
  const c = BigInt(Math.abs(t)) * BigInt(a);
  return Math.sign(t) * Number((c + 500000n) / 1000000n);
}
const O = (t) => t.booked || t.date.slice(0, 10);
function yt(t) {
  var r, i, d;
  const a = new Set();
  let c = 0n;
  const h = (s, j) => {
    if (
      ((c += BigInt(Math.abs(s)) * BigInt(Math.max(1e6, j))),
      c > BigInt(Number.MAX_SAFE_INTEGER) * 1000000n)
    )
      throw Error("Общий оборот книги превышает точный диапазон учёта");
  };
  for (const s of t.accounts) {
    if (
      a.has(s.id) ||
      !s.name.trim() ||
      !s.space.trim() ||
      !te.includes(s.currency) ||
      !Number.isSafeInteger(s.opening) ||
      Math.abs(s.opening) > 1e12 ||
      !Number.isInteger(s.rate) ||
      s.rate < 1 ||
      s.rate > 1e8 ||
      (s.currency === "EUR" && s.rate !== 1e6) ||
      !s.date ||
      s.date > D()
    )
      throw Error("Проверьте параметры счёта");
    if (s.rateDate && (s.rateDate > s.date || !s.rateSource))
      throw Error("Проверьте курс и дату курса");
    (h(s.opening, s.rate), a.add(s.id));
  }
  for (const s of t.entries) {
    const j = t.accounts.find((m) => m.id === s.account),
      x = t.accounts.find((m) => m.id === s.target);
    if (a.has(s.id)) throw Error("Идентификатор уже используется");
    if (!j) throw Error("Выберите существующий счёт");
    if (
      !s.title.trim() &&
      (!["income", "expense"].includes(s.kind) || !s.category.trim())
    )
      throw Error("Введите описание операции");
    if (!(s.kind in oe)) throw Error("Выберите тип операции");
    if (!Number.isSafeInteger(s.amount) || s.amount <= 0 || s.amount > 1e12)
      throw Error("Введите положительную сумму в пределах лимита");
    if (!Number.isFinite(Date.parse(s.date)) || O(s) < j.date)
      throw Error("Дата операции раньше открытия счёта");
    if (Date.parse(s.date) > Date.now() + 6e4)
      throw Error("Дата операции находится в будущем");
    if (
      (s.original !== void 0 || s.currency !== void 0 || s.fx !== void 0) &&
      (!s.currency ||
        !te.includes(s.currency) ||
        !Number.isSafeInteger(s.original) ||
        s.original <= 0 ||
        s.original > 1e12 ||
        !Number.isSafeInteger(s.fx) ||
        s.fx <= 0 ||
        s.fx > 1e12 ||
        _(s.original, s.fx) !== s.amount ||
        (s.currency === j.currency && s.fx !== 1e6) ||
        !((r = s.fxSource) != null && r.trim()) ||
        !((i = s.fxDate) != null && i.match(/^\d{4}-\d{2}-\d{2}$/)) ||
        s.fxDate > O(s))
    )
      throw Error("Проверьте курс и дату курса");
    if (
      s.recognition &&
      (!["lend", "borrow"].includes(s.kind) ||
        s.recognition !== "obligation" ||
        !((d = s.counterparty) != null && d.trim()) ||
        !["low", "medium", "high"].includes(s.priority || "") ||
        !s.due)
    )
      throw Error("Проверьте параметры долга");
    if (
      (a.add(s.id),
      s.kind !== "transfer" && (s.target !== "" || s.received !== 0))
    )
      throw Error("Лишние параметры перевода");
    if (s.kind !== "repay" && s.loan !== "")
      throw Error("Лишняя ссылка на заём");
    if (s.due && s.due < O(s))
      throw Error("Срок погашения раньше выдачи займа");
    if (
      s.kind === "transfer" &&
      (!x ||
        x.id === j.id ||
        O(s) < x.date ||
        !Number.isSafeInteger(s.received) ||
        s.received <= 0 ||
        s.received > 1e12 ||
        (j.currency === x.currency && s.amount !== s.received))
    )
      throw Error("Проверьте счёт зачисления и сумму перевода");
    if (
      (h(s.amount, j.rate),
      s.kind === "transfer" && x && h(s.received, x.rate),
      s.kind === "repay")
    ) {
      const m = t.entries.find((p) => p.id === s.loan);
      if (
        !m ||
        !["lend", "borrow"].includes(m.kind) ||
        W(t, m) !== W(t, s) ||
        m.date > s.date
      )
        throw Error("Платёж должен соответствовать займу и его дате");
    }
    if (["lend", "borrow"].includes(s.kind) && z(t, s) < 0)
      throw Error("Сумма платежей превышает долг");
  }
}
function z(t, a) {
  return (
    (a.original ?? a.amount) -
    t.entries
      .filter((c) => c.kind === "repay" && c.loan === a.id)
      .reduce((c, h) => c + (h.original ?? h.amount), 0)
  );
}
function W(t, a) {
  return a.currency ?? t.accounts.find((c) => c.id === a.account).currency;
}
function Ue(t, a) {
  const c = t.accounts.find((h) => h.id === a.account);
  return _(_(z(t, a), a.fx ?? 1e6), c.rate);
}
function pe(t) {
  return t.title.trim() || t.category.trim() || oe[t.kind];
}
function qe(t, a, c = D()) {
  const h = z(t, a);
  return h === 0
    ? "Погашенная"
    : a.due && a.due < c
      ? "Просроченная"
      : h < (a.original ?? a.amount)
        ? "Частично погашенная"
        : "Активная";
}
function Je(t, a) {
  var c;
  return a.recognition === "obligation"
    ? 0
    : a.amount *
        (["income", "borrow"].includes(a.kind) ||
        (a.kind === "repay" &&
          ((c = t.entries.find((h) => h.id === a.loan)) == null
            ? void 0
            : c.kind) === "lend")
          ? 1
          : -1);
}
function jt(t) {
  const a = new Map(t.accounts.map((c) => [c.id, c.opening]));
  for (const c of t.entries)
    (a.set(c.account, (a.get(c.account) || 0) + Je(t, c)),
      c.kind === "transfer" &&
        a.set(c.target, (a.get(c.target) || 0) + c.received));
  return a;
}
function Te(t, a = "", c = D(), h = c.slice(0, 7) + "-01") {
  var v, I;
  const r = {
      accounts: t.accounts.filter((k) => k.date <= c),
      entries: t.entries.filter((k) => O(k) <= c),
    },
    i = jt(r);
  let d = 0,
    s = 0,
    j = 0,
    x = 0,
    m = 0,
    p = 0;
  for (const k of r.accounts.filter((N) => !a || N.space === a)) {
    const N = _(i.get(k.id) || 0, k.rate);
    ((d += N), (s += Math.max(N, 0)), (j += Math.max(-N, 0)));
    for (const S of r.entries) {
      if (S.account === k.id) {
        const A = _(S.amount, k.rate);
        (S.kind === "lend" && (s += Ue(r, S)),
          S.kind === "borrow" && (j += Ue(r, S)),
          O(S) >= h &&
            (S.kind === "income" && (x += A),
            S.kind === "expense" && (m += A),
            (S.kind !== "transfer" ||
              (a &&
                ((v = t.accounts.find((L) => L.id === S.target)) == null
                  ? void 0
                  : v.space) !== a)) &&
              (p += _(Je(r, S), k.rate))));
      }
      S.kind === "transfer" &&
        S.target === k.id &&
        a &&
        ((I = t.accounts.find((A) => A.id === S.account)) == null
          ? void 0
          : I.space) !== a &&
        O(S) >= h &&
        (p += _(S.received, k.rate));
    }
  }
  return {
    cash: d,
    assets: s,
    liabilities: j,
    net: s - j,
    income: x,
    expense: m,
    flow: p,
    savings: x ? ((x - m) / x) * 100 : null,
  };
}
function Xt(t, a, c, h = !1) {
  if (h && a === "entries" && t.entries.some((d) => d.loan === c.id))
    throw Error("Сначала удалите связанные платежи");
  const r = t[a],
    i = {
      ...t,
      [a]: h
        ? r.filter((d) => d.id !== c.id)
        : [...r.filter((d) => d.id !== c.id), c],
    };
  return (yt(i), i);
}
export { te as CURRENCIES, D as localDate, Ce as parseMinor, _ as applyRate, O as bookedDate, yt as validateBook, z as outstanding, W as entryCurrency, Ue as outstandingBase, pe as entryTitle, qe as debtStatus, Je as signedAmount, jt as accountBalances, Te as summarize, Xt as applyChange };
