import { useRef, useState, type FormEvent } from "react";
import { entryCurrency, isLoan, KIND_LABELS, outstanding } from "../core/ledger";
import { applyRate, localDate, parseMinor } from "../core/money";
import { CURRENCIES, RATE_ONE, type Account, type Book, type Collection, type Currency, type Entry, type EntryKind } from "../core/types";
import { readRateFields } from "../data/rates";
import { useI18n } from "../i18n/I18nProvider";
import { Modal } from "./Modal";
import { RateFields } from "./RateFields";

export interface EntryFormProps {
  mode: "entry" | "account";
  /** Создание долга-обязательства из раздела «Долги». */
  obligation?: boolean;
  book: Book;
  entry?: Entry;
  /** Заём, по которому вносится платёж. */
  loan?: Entry;
  kind?: EntryKind;
  save: (collection: Collection, item: Account | Entry) => Promise<void>;
  close: () => void;
}

export function EntryForm(props: EntryFormProps) {
  const { tr, message, locale } = useI18n();
  const { entry, book } = props;
  const [kind, setKind] = useState<EntryKind>(props.kind || entry?.kind || "expense");
  const [accountId, setAccountId] = useState(props.loan?.account || entry?.account || book.accounts[0]?.id || "");
  const [targetId, setTargetId] = useState(entry?.target || book.accounts.find((a) => a.id !== accountId)?.id || "");
  const [newAccountCurrency, setNewAccountCurrency] = useState<Currency>("EUR");
  const [error, setError] = useState("");
  const [saving, setSaving] = useState(false);
  const [loanId, setLoanId] = useState(props.loan?.id || entry?.loan || "");
  const id = useRef(entry?.id || crypto.randomUUID());

  const account = book.accounts.find((a) => a.id === accountId);
  const target = book.accounts.find((a) => a.id === targetId);
  const openLoans = book.entries.filter((e) => isLoan(e) && (outstanding(book, e) > 0 || entry?.loan === e.id));
  const loanKind = kind === "lend" || kind === "borrow";
  const isObligation = loanKind && (props.obligation || entry?.recognition === "obligation");
  const loan = openLoans.find((e) => e.id === loanId);
  const [chosenCurrency, setChosenCurrency] = useState<Currency | undefined>(entry?.currency);
  const currency =
    kind === "repay" && loan
      ? entryCurrency(book, loan)
      : kind === "transfer"
        ? account?.currency
        : chosenCurrency || account?.currency;
  const foreign = !!account && !!currency && currency !== account.currency;
  const [asOf, setAsOf] = useState(entry?.booked || localDate());

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (saving) return;
    const form = new FormData(event.currentTarget);
    const field = (name: string) => String(form.get(name) || "").trim();
    setError("");
    setSaving(true);
    try {
      if (props.mode === "account") {
        const quote = newAccountCurrency === "EUR" ? undefined : readRateFields(form);
        await props.save("accounts", {
          id: id.current,
          name: field("title"),
          space: field("space"),
          currency: newAccountCurrency,
          type: field("type"),
          opening: parseMinor(field("amount")),
          rate: quote?.rate ?? RATE_ONE,
          ...(quote ? { rateSource: quote.source, rateDate: quote.date } : {}),
          date: field("date"),
        });
      } else {
        const amount = parseMinor(field("amount"));
        const fx = foreign ? readRateFields(form) : { rate: RATE_ONE, date: field("date").slice(0, 10), source: "1:1" };
        const accountAmount = applyRate(amount, fx.rate);
        await props.save("entries", {
          id: id.current,
          kind,
          account: accountId,
          ...(foreign
            ? { original: amount, currency: currency!, fx: fx.rate, fxDate: fx.date, fxSource: fx.source }
            : {}),
          ...(isObligation ? { recognition: "obligation" as const } : {}),
          ...(loanKind
            ? {
                counterparty: field("counterparty"),
                personNote: field("personNote").trim(),
                priority: field("priority") as Entry["priority"],
              }
            : {}),
          target: kind === "transfer" ? targetId : "",
          amount: accountAmount,
          received:
            kind === "transfer" ? (account?.currency === target?.currency ? accountAmount : parseMinor(field("received"))) : 0,
          booked: field("date").slice(0, 10),
          date: new Date(field("date")).toISOString(),
          title: field("title"),
          category: field("category") || tr(KIND_LABELS[kind]),
          note: field("note"),
          tags: field("tags"),
          loan: kind === "repay" ? loanId : "",
          due: loanKind ? field("due") : "",
        });
      }
      props.close();
    } catch (err) {
      setError((err as Error).message);
    } finally {
      setSaving(false);
    }
  }

  const when = new Date(entry?.date || Date.now());
  const localDateTime = new Date(when.getTime() - when.getTimezoneOffset() * 60_000).toISOString().slice(0, 16);

  return (
    <Modal
      title={props.mode === "account" ? tr("Новый счёт") : tr(entry ? "Редактирование операции" : "Новая операция")}
      close={props.close}
    >
      <form onSubmit={submit}>
        {props.mode === "account" ? (
          <>
            <label>
              {tr("Название счёта")}{" "}
              <input required name="title" maxLength={100} autoFocus placeholder={tr("Например, основной счёт")} />
            </label>
            <div className="pair">
              <label>
                {tr("Пространство")}{" "}
                <input name="space" list="spaces" defaultValue={tr("Личные")} required />
                <datalist id="spaces">
                  {[
                    ...new Set([tr("Личные"), tr("Бизнес"), tr("Семья"), tr("Инвестиции"), ...book.accounts.map((a) => a.space)]),
                  ].map((s) => (
                    <option key={s}>{s}</option>
                  ))}
                </datalist>
              </label>
              <label>
                {tr("Тип")}{" "}
                <select name="type">
                  {[tr("Банк"), tr("Кошелёк"), tr("Накопления"), tr("Инвестиции"), tr("Кредитная карта")].map((t) => (
                    <option key={t}>{t}</option>
                  ))}
                </select>
              </label>
            </div>
            <div className="pair">
              <label>
                {tr("Начальный остаток")} <input name="amount" defaultValue="0" inputMode="decimal" required />
              </label>
              <label>
                {tr("Валюта")}{" "}
                <select value={newAccountCurrency} onChange={(e) => setNewAccountCurrency(e.target.value as Currency)}>
                  {CURRENCIES.map((c) => (
                    <option key={c}>{c}</option>
                  ))}
                </select>
              </label>
            </div>
            <label>
              {tr("Дата начального остатка")}{" "}
              <input
                required
                name="date"
                type="date"
                max={localDate()}
                defaultValue={localDate()}
                onChange={(e) => setAsOf(e.target.value || localDate())}
              />
            </label>
            {newAccountCurrency !== "EUR" && (
              <RateFields key={newAccountCurrency + asOf} from={newAccountCurrency} to="EUR" asOf={asOf} />
            )}
          </>
        ) : (
          <>
            <label>
              {tr("Тип операции")}{" "}
              <select value={kind} onChange={(e) => setKind(e.target.value as EntryKind)}>
                {Object.entries(KIND_LABELS)
                  .filter(([k]) => !(props.obligation || entry?.recognition) || k === "lend" || k === "borrow")
                  .map(([k, label]) => (
                    <option key={k} value={k}>
                      {tr(isObligation ? (k === "borrow" ? "Я должен" : "Мне должны") : label)}
                    </option>
                  ))}
              </select>
            </label>
            {kind === "repay" && (
              <label>
                {tr("Заём")}{" "}
                <select value={loanId} required onChange={(e) => setLoanId(e.target.value)}>
                  <option value="">{tr("Выберите заём")} </option>
                  {openLoans.map((l) => (
                    <option key={l.id} value={l.id}>
                      {l.title} · {(outstanding(book, l) / 100).toLocaleString(locale)} {entryCurrency(book, l)}
                    </option>
                  ))}
                </select>
              </label>
            )}
            <label>
              {tr("Счёт")}{" "}
              <select
                value={accountId}
                onChange={(e) => {
                  setAccountId(e.target.value);
                  setTargetId(book.accounts.find((a) => a.id !== e.target.value)?.id || "");
                }}
                required
              >
                {book.accounts.map((a) => (
                  <option key={a.id} value={a.id}>
                    {a.name} · {a.currency}
                  </option>
                ))}
              </select>
            </label>
            {kind === "transfer" && (
              <label>
                {tr("Куда перевести")}{" "}
                <select value={targetId} onChange={(e) => setTargetId(e.target.value)} required>
                  <option value="">{tr("Выберите счёт")} </option>
                  {book.accounts
                    .filter((a) => a.id !== accountId)
                    .map((a) => (
                      <option key={a.id} value={a.id}>
                        {a.name} · {a.currency}
                      </option>
                    ))}
                </select>
              </label>
            )}
            {kind !== "transfer" && kind !== "repay" && (
              <label>
                {tr("Валюта")}{" "}
                <select
                  aria-label={tr("Валюта операции")}
                  value={currency || "EUR"}
                  onChange={(e) => setChosenCurrency(e.target.value as Currency)}
                >
                  {CURRENCIES.map((c) => (
                    <option key={c}>{c}</option>
                  ))}
                </select>
              </label>
            )}
            {foreign && (
              <RateFields
                key={[currency, account!.currency, asOf].join("-")}
                from={currency!}
                to={account!.currency}
                asOf={asOf}
                initial={
                  entry?.fx && entry.currency === currency && entry.account === accountId && asOf === entry.booked
                    ? { rate: entry.fx, date: entry.fxDate!, source: entry.fxSource! }
                    : undefined
                }
              />
            )}
            <div className="pair">
              <label>
                {tr("Сумма ·")} {currency}
                <input
                  required
                  name="amount"
                  inputMode="decimal"
                  placeholder="0,00"
                  defaultValue={
                    entry ? (entry.original ?? entry.amount) / 100 : props.loan ? outstanding(book, props.loan) / 100 : ""
                  }
                />
              </label>
              <label>
                {tr("Дата и время")}{" "}
                <input
                  type="datetime-local"
                  required
                  name="date"
                  defaultValue={localDateTime}
                  onChange={(e) => setAsOf(e.target.value.slice(0, 10) || localDate())}
                />
              </label>
            </div>
            {kind === "transfer" && account?.currency !== target?.currency && (
              <label>
                {tr("Зачислено ·")} {target?.currency}
                <input name="received" required inputMode="decimal" defaultValue={entry ? entry.received / 100 : ""} />
                <small>{tr("Курс сделки определяется по двум введённым суммам.")} </small>
              </label>
            )}
            <label>
              {isLoan({ kind } as Entry)
                ? tr("Название задолженности")
                : tr(kind === "income" || kind === "expense" ? "Описание (необязательно)" : "Описание / контрагент")}
              <input
                required={kind !== "income" && kind !== "expense"}
                name="title"
                maxLength={150}
                defaultValue={entry?.title || props.loan?.title || ""}
                placeholder={tr("Например, оплата проекта")}
              />
            </label>
            <label>
              {tr("Категория")}{" "}
              <input
                name="category"
                list="cats"
                defaultValue={entry?.category || ""}
                placeholder={tr("Выберите или введите свою")}
              />
              <datalist id="cats">
                {[
                  ...new Set([
                    tr("Продукты"),
                    tr("Услуги"),
                    tr("Зарплата"),
                    tr("Транспорт"),
                    tr("Подписки"),
                    ...book.entries.map((e) => e.category),
                  ]),
                ].map((c) => (
                  <option key={c}>{c}</option>
                ))}
              </datalist>
            </label>
            {loanKind && (
              <div className="pair">
                <label>
                  {tr(kind === "borrow" ? "Кому я должен" : "Кто мне должен")}{" "}
                  <input required={!!isObligation} name="counterparty" defaultValue={entry?.counterparty || ""} />
                </label>
                <label>
                  {tr("Приоритет")}{" "}
                  <select name="priority" defaultValue={entry?.priority || "medium"}>
                    <option value="low">{tr("Низкий")} </option>
                    <option value="medium">{tr("Средний")} </option>
                    <option value="high">{tr("Высокий")} </option>
                  </select>
                </label>
              </div>
            )}
            {loanKind && (
              <label>
                {tr("Сведения о человеке или организации")}
                <textarea
                  name="personNote"
                  maxLength={1500}
                  rows={2}
                  defaultValue={entry?.personNote || ""}
                  placeholder={tr("Например, как связаться. Необязательно.")}
                />
              </label>
            )}
            {loanKind && (
              <label>
                {tr("Срок погашения")} <input type="date" required={!!isObligation} name="due" defaultValue={entry?.due} />
              </label>
            )}
            <details>
              <summary>{tr("Комментарий и теги")} </summary>
              <label>
                {tr("Комментарий")} <textarea name="note" defaultValue={entry?.note} />
              </label>
              <label>
                {tr("Теги")} <input name="tags" defaultValue={entry?.tags} />
              </label>
            </details>
          </>
        )}
        {error && <p role="alert">{message(error)}</p>}
        <button className="primary submit" disabled={saving}>
          {tr(saving ? "Сохранение…" : "Сохранить")}
        </button>
      </form>
    </Modal>
  );
}
