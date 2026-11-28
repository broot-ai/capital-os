/* Типы для эталонного ядра 1.1 (JS из сборки). Сигнатуры совпадают с src/core. */
import type * as Ledger from "../../src/core/ledger";
import type * as Money from "../../src/core/money";
export declare const CURRENCIES: readonly string[];
export declare const localDate: typeof Money.localDate;
export declare const parseMinor: typeof Money.parseMinor;
export declare const applyRate: typeof Money.applyRate;
export declare const bookedDate: typeof Ledger.bookedDate;
export declare const validateBook: (book: import("../../src/core/types").Book) => void;
export declare const outstanding: typeof Ledger.outstanding;
export declare const entryCurrency: typeof Ledger.entryCurrency;
export declare const outstandingBase: typeof Ledger.outstandingBase;
export declare const entryTitle: typeof Ledger.entryTitle;
export declare const debtStatus: typeof Ledger.debtStatus;
export declare const signedAmount: typeof Ledger.signedAmount;
export declare const accountBalances: typeof Ledger.accountBalances;
export declare const summarize: typeof Ledger.summarize;
export declare const applyChange: typeof Ledger.applyChange;
