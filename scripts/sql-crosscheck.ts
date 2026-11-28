/**
 * Сверка серверной проверки (SQL) с клиентской (src/core/ledger.ts): 400 случайных книг + демо-книга.
 * Сервер должен принимать ровно те книги, которые принимает клиент.
 * Запуск: scripts/sql-crosscheck.sh (нужны tsx и PostgreSQL).
 */
import * as core from "../src/core/ledger";
import { localDate, applyRate } from "../src/core/money";
import { CURRENCIES, RATE_ONE } from "../src/core/types";
import { createDemoBook } from "../src/core/demo";
import fs from "node:fs";
let seed = 2026; const r = () => ((seed = (seed * 1664525 + 1013904223) >>> 0) / 2 ** 32);
const pick = <T,>(xs: readonly T[]) => xs[Math.floor(r() * xs.length)];
const int = (a: number, b: number) => a + Math.floor(r() * (b - a + 1));
const NOW = Date.now(), DAY = 864e5;
function book() {
  const accounts = Array.from({ length: int(1, 4) }, (_, i) => { const c = r() < .6 ? "EUR" : pick(CURRENCIES);
    return { id: "a" + i, name: "A" + i, space: pick(["Личные", "Бизнес"]), type: "Банк", currency: c, opening: int(-5e4, 5e5), rate: c === "EUR" ? RATE_ONE : int(1e4, 5e6), date: localDate(new Date(NOW - int(200, 400) * DAY)) }; });
  const entries: any[] = [];
  for (let i = 0; i < int(0, 25); i++) {
    const acc = pick(accounts); const when = new Date(NOW - int(1, 180) * DAY);
    const loans = entries.filter(e => e.kind === "lend" || e.kind === "borrow");
    let kind = pick(["income", "expense", "transfer", "lend", "borrow", "repay"]);
    if (kind === "repay" && !loans.length) kind = "income"; if (kind === "transfer" && accounts.length < 2) kind = "expense";
    const e: any = { id: "e" + i, kind, account: acc.id, amount: int(1, 2e5), title: r() < .8 ? "T" : "", category: pick(["", "C"]), date: when.toISOString(), booked: localDate(when), target: "", received: 0, note: "", tags: "", loan: "", due: "" };
    if (kind === "transfer") { const t = pick(accounts.filter(a => a.id !== acc.id)); e.target = t.id; e.received = t.currency === acc.currency ? e.amount : int(1, 2e5); }
    if (kind === "lend" || kind === "borrow") { e.due = r() < .5 ? localDate(new Date(NOW + int(-300, 60) * DAY)) : ""; if (r() < .3) Object.assign(e, { recognition: "obligation", counterparty: "X", priority: "low", due: e.due || "2099-01-01" }); }
    if (kind === "repay") { const l = pick(loans); e.loan = l.id; e.account = r() < .9 ? l.account : acc.id; e.amount = int(1, l.amount); e.date = new Date(Math.max(Date.parse(l.date) + 1000, Date.parse(e.date) - int(-5, 5) * DAY)).toISOString(); e.booked = localDate(new Date(e.date)); }
    if (r() < .2 && kind !== "transfer" && kind !== "repay") { const fx = int(1e4, 3e6), o = int(1, 1e5); Object.assign(e, { original: o, currency: pick(CURRENCIES.filter(c => c !== acc.currency)), fx, fxDate: r() < .9 ? e.booked : "2099-01-01", fxSource: "Manual", amount: applyRate(o, fx) }); if (e.amount <= 0) continue; }
    if (r() < .08) Object.assign(e, pick([{ amount: 0 }, { account: "zz" }, { id: "a0" }, { title: "", category: "" }, { due: "2000-01-01" }, { received: 5 }]));
    entries.push(e);
  }
  return { accounts, entries };
}
const out: any[] = [{ book: createDemoBook(), clientOk: true }];
for (let i = 0; i < 400; i++) { const b = book(); let ok = true; try { core.validateBook(b); } catch { ok = false; } out.push({ book: b, clientOk: ok }); }
const q = (s: string) => s.replace(/'/g, "''");
const sql = ["create temp table res(i int, client boolean, server boolean, err text);", "grant all on res to authenticated;"];
out.forEach((b, i) => {
  const uid = "00000000-0000-0000-0000-" + String(i + 1000).padStart(12, "0");
  sql.push(`insert into auth.users(id) values ('${uid}');`, `set role authenticated; select null from set_config('request.jwt.claim.sub','${uid}',false);`, `do $$ begin perform public.capital_import('${q(JSON.stringify(b.book))}'::jsonb); insert into res values (${i},${b.clientOk},true,null); exception when others then insert into res values (${i},${b.clientOk},false,sqlerrm); end $$; reset role;`);
});
sql.push("select 'client='||client||' server='||server||' count='||count(*) from res group by client, server order by 1;", "select 'MISMATCH '||i||' '||coalesce(err,'') from res where client <> server;");
fs.writeFileSync(process.argv[2] || "crosscheck.sql", sql.join("\n"));
console.log("books", out.length, "client-valid", out.filter(x => x.clientOk).length);
