import { useState } from "react";
import { Plus } from "lucide-react";
import { DEBT_STATUSES, debtStatus, entryCurrency, entryTitle, outstanding, outstandingBase } from "../core/ledger";
import { localDate } from "../core/money";
import type { Book, Currency, Entry, EntryKind } from "../core/types";
import { useI18n } from "../i18n/I18nProvider";

export function DebtsView({
  book,
  items,
  money,
  inspect,
  add,
}: {
  book: Book;
  items: Entry[];
  money: (amount: number, currency?: Currency) => string;
  inspect: (e: Entry) => void;
  add: (kind: EntryKind, loan?: Entry) => void;
}) {
  const { tr, locale } = useI18n();
  const [kind, setKind] = useState("");
  const [status, setStatus] = useState("");
  const [dueFrom, setDueFrom] = useState("");
  const [dueTo, setDueTo] = useState("");
  const total = (k: EntryKind) => items.filter((e) => e.kind === k).reduce((sum, e) => sum + outstandingBase(book, e), 0);
  const iOwe = total("borrow");
  const owedToMe = total("lend");
  const filtered = items
    .filter(
      (e) =>
        (!kind || kind === e.kind) &&
        (!status || debtStatus(book, e) === status) &&
        (!dueFrom || e.due >= dueFrom) &&
        (!dueTo || (!!e.due && e.due <= dueTo)),
    )
    .sort((a, b) => (a.due || "9999").localeCompare(b.due || "9999"));
  const groups: Array<[string, Entry[]]> = [
    ["Просроченные задолженности", filtered.filter((e) => debtStatus(book, e) === DEBT_STATUSES[2])],
    ["Предстоящие платежи", filtered.filter((e) => e.due >= localDate() && outstanding(book, e) > 0)],
    ["Без срока", filtered.filter((e) => !e.due && outstanding(book, e) > 0)],
    ["Погашенные задолженности", filtered.filter((e) => outstanding(book, e) === 0)],
  ];

  return (
    <>
      <div className="debt-totals">
        {(
          [
            ["Я должен", iOwe],
            ["Мне должны", owedToMe],
            ["Чистая долговая позиция", owedToMe - iOwe],
          ] as const
        ).map(([label, value]) => (
          <article key={label} className="panel kpi">
            <small>{tr(label)}</small>
            <strong>{money(value)}</strong>
          </article>
        ))}
      </div>
      <section className="panel">
        <div className="sectiontitle">
          <h2>{tr("Реестр задолженностей")}</h2>
          <button className="textbtn" onClick={() => add("borrow")}>
            <Plus size={16} />
            {tr("Новый долг")}
          </button>
        </div>
        <div className="filters debtfilters">
          <label>
            {tr("Тип")}
            <select value={kind} onChange={(e) => setKind(e.target.value)}>
              <option value="">{tr("Все типы")}</option>
              <option value="borrow">{tr("Я должен")}</option>
              <option value="lend">{tr("Мне должны")}</option>
            </select>
          </label>
          <label>
            {tr("Статус")}
            <select value={status} onChange={(e) => setStatus(e.target.value)}>
              <option value="">{tr("Все")}</option>
              {DEBT_STATUSES.map((s) => (
                <option key={s} value={s}>
                  {tr(s)}
                </option>
              ))}
            </select>
          </label>
          <label>
            {tr("Срок от")}
            <input type="date" value={dueFrom} max={dueTo || undefined} onChange={(e) => setDueFrom(e.target.value)} />
          </label>
          <label>
            {tr("Срок до")}
            <input type="date" value={dueTo} min={dueFrom || undefined} onChange={(e) => setDueTo(e.target.value)} />
          </label>
        </div>
        {groups.map(
          ([title, list]) =>
            list.length > 0 && (
              <section key={title}>
                <h3>{tr(title)}</h3>
                {list.map((e) => {
                  const s = debtStatus(book, e);
                  return (
                    <div key={e.id} className="acct debt-line">
                      <button className="grow flat" onClick={() => inspect(e)}>
                        <strong>{entryTitle(e)}</strong>
                        <small>
                          {tr(e.kind === "borrow" ? "Я должен" : "Мне должны")}
                          {e.counterparty && " · " + e.counterparty} ·{" "}
                          {e.due ? new Date(e.due + "T12:00:00").toLocaleDateString(locale) : tr("Без срока")}
                        </small>
                        <span className={"status status-" + DEBT_STATUSES.indexOf(s)}>{tr(s)}</span>
                      </button>
                      <b>{money(outstanding(book, e), entryCurrency(book, e))}</b>
                      {outstanding(book, e) > 0 && (
                        <button className="icon" aria-label={tr("Внести платёж")} onClick={() => add("repay", e)}>
                          <Plus size={16} />
                        </button>
                      )}
                    </div>
                  );
                })}
              </section>
            ),
        )}
        {!filtered.length && <p className="empty">{tr("Нет подходящих задолженностей")}</p>}
      </section>
    </>
  );
}
