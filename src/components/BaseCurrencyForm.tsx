import { useState } from "react";
import { CURRENCIES, type BaseCurrencySetting, type Currency } from "../core/types";
import { identityQuote, readRateFields, saveBaseCurrency } from "../data/rates";
import { useI18n } from "../i18n/I18nProvider";
import { RateFields } from "./RateFields";

/** Выбор основной валюты отображения с подтверждением курса EUR → валюта. */
export function BaseCurrencyForm({
  current,
  initialCurrency = current.currency,
  save,
}: {
  current: BaseCurrencySetting;
  initialCurrency?: Currency;
  save: (s: BaseCurrencySetting) => void;
}) {
  const { tr, message } = useI18n();
  const [currency, setCurrency] = useState<Currency>(initialCurrency);
  const [error, setError] = useState("");
  return (
    <form
      className="base-settings"
      onSubmit={(e) => {
        e.preventDefault();
        try {
          const quote = currency === "EUR" ? identityQuote() : readRateFields(new FormData(e.currentTarget));
          const next = { currency, quote };
          saveBaseCurrency(next);
          save(next);
          setError("");
        } catch (err) {
          setError((err as Error).message);
        }
      }}
    >
      <label>
        {tr("Основная валюта")}{" "}
        <select value={currency} onChange={(e) => setCurrency(e.target.value as Currency)}>
          {CURRENCIES.map((c) => (
            <option key={c}>{c}</option>
          ))}
        </select>
      </label>
      {currency !== "EUR" && (
        <RateFields
          key={currency}
          from="EUR"
          to={currency}
          initial={currency === current.currency ? current.quote : undefined}
        />
      )}
      <button className="textbtn">{tr("Сохранить")}</button>
      {error && <p role="alert">{message(error)}</p>}
    </form>
  );
}
