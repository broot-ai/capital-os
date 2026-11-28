import { useState } from "react";
import { localDate } from "../core/money";
import type { Currency, RateQuote } from "../core/types";
import { cachedRate, fetchRate } from "../data/rates";
import { useI18n } from "../i18n/I18nProvider";

/**
 * Поля курса для формы: курс (1 from → to), дата курса и скрытый источник.
 * Курс подтягивается из кэша/сети или вводится вручную; дата курса не позже `asOf`.
 * Значения читаются формой через readRateFields().
 */
export function RateFields({
  from,
  to,
  initial,
  asOf = localDate(),
}: {
  from: Currency;
  to: Currency;
  initial?: RateQuote;
  asOf?: string;
}) {
  const { tr, message, locale } = useI18n();
  const cached = cachedRate(from, to);
  const start = initial || (cached && cached.date <= asOf ? cached : null);
  const [rate, setRate] = useState(start ? String(start.rate / 1e6) : "");
  const [date, setDate] = useState(start?.date || asOf);
  const [source, setSource] = useState(start?.source || "Manual");
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);

  async function load() {
    setBusy(true);
    setError("");
    try {
      const q = await fetchRate(from, to, asOf);
      setRate(String(q.rate / 1e6));
      setDate(q.date);
      setSource(q.source);
    } catch {
      setError("Курс недоступен. Введите курс вручную или подтвердите сохранённый.");
    } finally {
      setBusy(false);
    }
  }

  return (
    <fieldset className="ratebox">
      <legend>
        {tr("Курс")} · 1 {from} → {to}
      </legend>
      <div className="pair">
        <label>
          {tr("Курс")}
          <input
            required
            inputMode="decimal"
            name="fx"
            value={rate}
            onChange={(e) => {
              setRate(e.target.value);
              setSource("Manual");
            }}
          />
        </label>
        <label>
          {tr("Дата курса")}
          <input
            required
            name="fxDate"
            type="date"
            max={asOf}
            value={date}
            onChange={(e) => {
              setDate(e.target.value);
              setSource("Manual");
            }}
          />
        </label>
      </div>
      <input type="hidden" name="fxSource" value={source} />
      <small>
        {source === "Manual" ? tr("Ручной ввод") : source} ·{" "}
        {date && new Date(date + "T12:00:00").toLocaleDateString(locale)} {date < asOf && tr("Используется предыдущий курс")}
      </small>
      <button type="button" className="textbtn" disabled={busy} onClick={load}>
        {tr(busy ? "Загрузка…" : "Получить курс")}
      </button>
      {error && <p role="alert">{message(error)}</p>}
    </fieldset>
  );
}
