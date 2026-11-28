-- =====================================================================================
-- CAPITAL OS — облачная книга (Supabase / PostgreSQL)
--
-- Контракт совместим с клиентом 1.1/1.2 (src/data/useLedger.ts):
--   select book, version from capital_books where owner = auth.uid()
--   rpc capital_write(expected, request_id, collection, item, deleting) → новая версия
--   rpc capital_reset(expected)                                       → новая версия
-- Дополнительно: capital_import (миграция локальных данных), capital_delete_account.
--
-- Принципы безопасности:
--   * RLS включён на всех таблицах; клиент может только ЧИТАТЬ свои строки.
--   * Любая запись — только через SECURITY DEFINER функции с фиксированным search_path,
--     которые берут владельца из auth.uid() (подделать owner из клиента нельзя).
--   * Серверная проверка повторяет проверки клиента (src/core/ledger.ts → validateBook),
--     чтобы в облако не попала книга, которую клиент потом не сможет открыть.
--   * Оптимистичная блокировка по version + идемпотентность по request_id.
--   * Каждое изменение пишется в историю (capital_history) — аудит и восстановление.
--
-- Тексты ошибок — английские ключи, которые клиент переводит (src/i18n/serverErrors.ts).
-- Проверено на PostgreSQL 16 с имитацией схемы auth (supabase/tests/). На реальном
-- проекте Supabase миграция ещё НЕ применялась.
-- =====================================================================================

-- ---------- Таблицы ----------------------------------------------------------------

create table if not exists public.capital_books (
  owner      uuid primary key references auth.users (id) on delete cascade,
  book       jsonb not null default '{"accounts": [], "entries": []}'::jsonb,
  version    bigint not null default 0 check (version >= 0),
  updated_at timestamptz not null default now(),
  constraint capital_books_shape check (
    jsonb_typeof(book -> 'accounts') = 'array' and jsonb_typeof(book -> 'entries') = 'array'
  )
);

create table if not exists public.capital_requests (
  request_id uuid primary key,
  owner      uuid not null references auth.users (id) on delete cascade,
  version    bigint not null,
  created_at timestamptz not null default now()
);
create index if not exists capital_requests_owner_idx on public.capital_requests (owner, created_at);

create table if not exists public.capital_history (
  id         bigint generated always as identity primary key,
  owner      uuid not null references auth.users (id) on delete cascade,
  version    bigint not null,
  action     text not null check (action in ('upsert', 'delete', 'reset', 'import')),
  collection text,
  item_id    text,
  before     jsonb,
  after      jsonb,
  created_at timestamptz not null default now()
);
create index if not exists capital_history_owner_idx on public.capital_history (owner, id desc);

-- ---------- RLS и права -----------------------------------------------------------

alter table public.capital_books    enable row level security;
alter table public.capital_requests enable row level security;
alter table public.capital_history  enable row level security;

drop policy if exists capital_books_select_own on public.capital_books;
create policy capital_books_select_own on public.capital_books
  for select to authenticated using ((select auth.uid()) = owner);

drop policy if exists capital_history_select_own on public.capital_history;
create policy capital_history_select_own on public.capital_history
  for select to authenticated using ((select auth.uid()) = owner);
-- capital_requests: политик нет → клиенту недоступна вовсе.

revoke all on public.capital_books, public.capital_requests, public.capital_history from public, anon, authenticated;
grant select on public.capital_books, public.capital_history to authenticated;

-- ---------- Вспомогательные проверки ---------------------------------------------

create or replace function public.capital_int(v jsonb, lo numeric, hi numeric)
returns boolean language sql immutable set search_path = '' as $$
  select coalesce(jsonb_typeof(v) = 'number' and (v::text)::numeric = trunc((v::text)::numeric)
                  and (v::text)::numeric between lo and hi, false)
$$;

create or replace function public.capital_date(v text)
returns boolean language plpgsql immutable set search_path = '' as $$
begin
  if v is null or v !~ '^\d{4}-\d{2}-\d{2}$' then return false; end if;
  perform v::date;
  return true;
exception when others then
  return false;
end $$;

create or replace function public.capital_ts(v text)
returns timestamptz language plpgsql stable set search_path = '' as $$
begin
  return v::timestamptz;
exception when others then
  return null;
end $$;

-- Текстовое поле: строка, длина ≤ max; required → непустая после trim.
create or replace function public.capital_text(item jsonb, key text, max_len int, required boolean default false)
returns boolean language sql immutable set search_path = '' as $$
  select case
    when not (item ? key) then not required
    when jsonb_typeof(item -> key) <> 'string' then false
    else char_length(item ->> key) <= max_len and (not required or btrim(item ->> key) <> '')
  end
$$;

create or replace function public.capital_currency(v text)
returns boolean language sql immutable set search_path = '' as $$
  select v in ('EUR', 'USD', 'RUB', 'AED', 'CNY', 'GBP', 'CHF')
$$;

-- Пересчёт по курсу (миллионные доли), округление половины от нуля — как applyRate() в клиенте.
create or replace function public.capital_apply_rate(amount numeric, rate numeric)
returns numeric language sql immutable set search_path = '' as $$
  select sign(amount) * round(abs(amount) * rate / 1000000)
$$;

create or replace function public.capital_find(arr jsonb, id text)
returns jsonb language sql immutable set search_path = '' as $$
  select e from jsonb_array_elements(arr) e where e ->> 'id' = id limit 1
$$;

create or replace function public.capital_without(arr jsonb, id text)
returns jsonb language sql immutable set search_path = '' as $$
  select coalesce(jsonb_agg(e), '[]'::jsonb) from jsonb_array_elements(arr) e where e ->> 'id' is distinct from id
$$;

-- Остаток займа в валюте займа после всех погашений в книге.
create or replace function public.capital_outstanding(book jsonb, loan jsonb)
returns numeric language sql immutable set search_path = '' as $$
  select coalesce((loan ->> 'original')::numeric, (loan ->> 'amount')::numeric)
       - coalesce((select sum(coalesce((e ->> 'original')::numeric, (e ->> 'amount')::numeric))
                   from jsonb_array_elements(book -> 'entries') e
                   where e ->> 'kind' = 'repay' and e ->> 'loan' = loan ->> 'id'), 0)
$$;

create or replace function public.capital_entry_currency(book jsonb, entry jsonb)
returns text language sql immutable set search_path = '' as $$
  select coalesce(entry ->> 'currency', public.capital_find(book -> 'accounts', entry ->> 'account') ->> 'currency')
$$;

-- ---------- Проверка одной записи относительно книги --------------------------------

create or replace function public.capital_check_account(book jsonb, item jsonb)
returns void language plpgsql stable set search_path = '' as $$
declare
  existing jsonb := public.capital_find(book -> 'accounts', item ->> 'id');
begin
  if jsonb_typeof(item) <> 'object'
     or not public.capital_text(item, 'id', 100, true)
     or not public.capital_text(item, 'name', 100, true)
     or not public.capital_text(item, 'space', 100, true)
     or not public.capital_text(item, 'type', 50)
     or not public.capital_currency(item ->> 'currency')
     or not public.capital_int(item -> 'opening', -1e12, 1e12)
     or not public.capital_int(item -> 'rate', 1, 1e8)
     or (item ->> 'currency' = 'EUR' and item -> 'rate' <> '1000000'::jsonb)
     or not public.capital_date(item ->> 'date')
     or (case when public.capital_date(item ->> 'date') then (item ->> 'date')::date > current_date + 1 else true end)
     or (item ? 'rateDate' and (not public.capital_date(item ->> 'rateDate')
                                 or item ->> 'rateDate' > item ->> 'date'
                                 or not public.capital_text(item, 'rateSource', 50, true)))
  then
    raise exception 'Invalid account' using errcode = 'P0001';
  end if;
  if public.capital_find(book -> 'entries', item ->> 'id') is not null then
    raise exception 'Duplicate record ID' using errcode = 'P0001';
  end if;
  if existing is not null and (existing ->> 'currency' <> item ->> 'currency' or existing -> 'rate' <> item -> 'rate') then
    raise exception 'Currency and valuation rate are locked' using errcode = 'P0001';
  end if;
  -- Счёт нельзя «открыть» позже уже существующих операций по нему.
  if exists (select 1 from jsonb_array_elements(book -> 'entries') e
             where (e ->> 'account' = item ->> 'id' or e ->> 'target' = item ->> 'id')
               and coalesce(nullif(e ->> 'booked', ''), left(e ->> 'date', 10)) < item ->> 'date') then
    raise exception 'Invalid account' using errcode = 'P0001';
  end if;
end $$;

create or replace function public.capital_check_entry(book jsonb, item jsonb)
returns void language plpgsql stable set search_path = '' as $$
declare
  kind    text := item ->> 'kind';
  acc     jsonb := public.capital_find(book -> 'accounts', item ->> 'account');
  tgt     jsonb := public.capital_find(book -> 'accounts', item ->> 'target');
  booked  text := coalesce(nullif(item ->> 'booked', ''), left(item ->> 'date', 10));
  at      timestamptz := public.capital_ts(item ->> 'date');
  loan    jsonb;
  has_fx  boolean := item ? 'original' or item ? 'currency' or item ? 'fx';
begin
  if jsonb_typeof(item) <> 'object' or not public.capital_text(item, 'id', 100, true) then
    raise exception 'Invalid entry' using errcode = 'P0001';
  end if;
  if public.capital_find(book -> 'accounts', item ->> 'id') is not null then
    raise exception 'Duplicate record ID' using errcode = 'P0001';
  end if;
  if acc is null
     or kind is null or kind not in ('income', 'expense', 'transfer', 'lend', 'borrow', 'repay')
     or not public.capital_int(item -> 'amount', 1, 1e12)
     or at is null or at > now() + interval '60 seconds'
     or not public.capital_date(booked) or booked < acc ->> 'date'
     or not public.capital_text(item, 'title', 150)
     or not public.capital_text(item, 'category', 100)
     or not public.capital_text(item, 'note', 2000)
     or not public.capital_text(item, 'tags', 500)
     or not public.capital_text(item, 'counterparty', 150)
     or not public.capital_text(item, 'personNote', 1500)
     or not public.capital_text(item, 'target', 100)
     or not public.capital_text(item, 'loan', 100)
     or not public.capital_text(item, 'due', 10)
     or not public.capital_int(item -> 'received', 0, 1e12)
     or (btrim(coalesce(item ->> 'title', '')) = ''
         and (kind not in ('income', 'expense') or btrim(coalesce(item ->> 'category', '')) = ''))
  then
    raise exception 'Invalid entry' using errcode = 'P0001';
  end if;

  if has_fx and (
       not public.capital_currency(item ->> 'currency')
       or not public.capital_int(item -> 'original', 1, 1e12)
       or not public.capital_int(item -> 'fx', 1, 1e12)
       or (case when public.capital_int(item -> 'original', 1, 1e12) and public.capital_int(item -> 'fx', 1, 1e12)
                then public.capital_apply_rate((item ->> 'original')::numeric, (item ->> 'fx')::numeric) <> (item ->> 'amount')::numeric
                else true end)
       or (item ->> 'currency' = acc ->> 'currency' and item -> 'fx' <> '1000000'::jsonb)
       or not public.capital_text(item, 'fxSource', 50, true)
       or not public.capital_date(item ->> 'fxDate')
       or item ->> 'fxDate' > booked)
  then
    raise exception 'Invalid FX snapshot' using errcode = 'P0001';
  end if;

  if item ? 'recognition' and (
       kind not in ('lend', 'borrow') or item ->> 'recognition' <> 'obligation'
       or btrim(coalesce(item ->> 'counterparty', '')) = ''
       or coalesce(item ->> 'priority', '') not in ('low', 'medium', 'high')
       or coalesce(item ->> 'due', '') = '')
  then
    raise exception 'Invalid entry' using errcode = 'P0001';
  end if;

  if coalesce(item ->> 'due', '') <> '' and (not public.capital_date(item ->> 'due') or item ->> 'due' < booked) then
    raise exception 'Invalid due date' using errcode = 'P0001';
  end if;

  if kind = 'transfer' then
    if tgt is null or tgt ->> 'id' = acc ->> 'id' or booked < tgt ->> 'date'
       or not public.capital_int(item -> 'received', 1, 1e12)
       or (acc ->> 'currency' = tgt ->> 'currency' and item -> 'amount' <> item -> 'received') then
      raise exception 'Invalid entry' using errcode = 'P0001';
    end if;
  elsif coalesce(item ->> 'target', '') <> '' or item -> 'received' <> '0'::jsonb then
    raise exception 'Invalid entry' using errcode = 'P0001';
  end if;

  if kind = 'repay' then
    loan := public.capital_find(book -> 'entries', item ->> 'loan');
    if loan is null or loan ->> 'kind' not in ('lend', 'borrow')
       or public.capital_entry_currency(book, loan) <> public.capital_entry_currency(book, item)
       or public.capital_ts(loan ->> 'date') > at then
      raise exception 'Invalid repayment' using errcode = 'P0001';
    end if;
  elsif coalesce(item ->> 'loan', '') <> '' then
    raise exception 'Invalid entry' using errcode = 'P0001';
  end if;
end $$;

-- Инварианты всей книги после изменения (дешёвые, O(n)).
create or replace function public.capital_check_book(book jsonb)
returns void language plpgsql stable set search_path = '' as $$
begin
  if jsonb_array_length(book -> 'accounts') > 1000 or jsonb_array_length(book -> 'entries') > 100000
     or pg_column_size(book) > 20 * 1024 * 1024 then
    raise exception 'Book too large' using errcode = 'P0001';
  end if;
  if exists (select 1 from jsonb_array_elements(book -> 'entries') l
             where l ->> 'kind' in ('lend', 'borrow') and public.capital_outstanding(book, l) < 0) then
    raise exception 'Debt overpaid' using errcode = 'P0001';
  end if;
end $$;

-- ---------- RPC: запись --------------------------------------------------------------

create or replace function public.capital_write(
  expected bigint, request_id uuid, collection text, item jsonb, deleting boolean default false
) returns bigint
language plpgsql security definer set search_path = '' as $$
declare
  uid     uuid := auth.uid();
  row     public.capital_books;
  done    bigint;
  arr     jsonb;
  before  jsonb;
  next    jsonb;
begin
  if uid is null then raise exception 'Authorization required' using errcode = '42501'; end if;
  if collection not in ('accounts', 'entries') or item is null or jsonb_typeof(item) <> 'object' then
    raise exception 'Invalid request' using errcode = 'P0001';
  end if;

  insert into public.capital_books (owner) values (uid) on conflict (owner) do nothing;
  select * into row from public.capital_books where owner = uid for update;

  -- Идемпотентность: повтор того же запроса не применяется второй раз.
  select r.version into done from public.capital_requests r where r.request_id = capital_write.request_id and r.owner = uid;
  if done is not null then return done; end if;

  if row.version <> expected then raise exception 'Version conflict. Refresh and retry.' using errcode = 'P0001'; end if;

  arr := row.book -> collection;
  before := public.capital_find(arr, item ->> 'id');

  if deleting then
    if before is null then raise exception 'Missing record' using errcode = 'P0001'; end if;
    if collection = 'entries' and exists (select 1 from jsonb_array_elements(row.book -> 'entries') e
                                          where e ->> 'loan' = item ->> 'id') then
      raise exception 'Delete linked payments first' using errcode = 'P0001';
    end if;
    if collection = 'accounts' and exists (select 1 from jsonb_array_elements(row.book -> 'entries') e
                                           where e ->> 'account' = item ->> 'id' or e ->> 'target' = item ->> 'id') then
      raise exception 'Account has transactions' using errcode = 'P0001';
    end if;
    next := jsonb_set(row.book, array[collection], public.capital_without(arr, item ->> 'id'));
  else
    if collection = 'accounts' then perform public.capital_check_account(row.book, item);
    else perform public.capital_check_entry(row.book, item);
    end if;
    next := jsonb_set(row.book, array[collection], public.capital_without(arr, item ->> 'id') || jsonb_build_array(item));
  end if;

  perform public.capital_check_book(next);

  update public.capital_books set book = next, version = version + 1, updated_at = now() where owner = uid;
  insert into public.capital_requests (request_id, owner, version) values (capital_write.request_id, uid, row.version + 1);
  insert into public.capital_history (owner, version, action, collection, item_id, before, after)
    values (uid, row.version + 1, case when deleting then 'delete' else 'upsert' end, collection, item ->> 'id',
            before, case when deleting then null else item end);
  return row.version + 1;
end $$;

-- ---------- RPC: полный сброс -----------------------------------------------------

create or replace function public.capital_reset(expected bigint)
returns bigint language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  current_version bigint;
begin
  if uid is null then raise exception 'Authorization required' using errcode = '42501'; end if;
  select version into current_version from public.capital_books where owner = uid for update;
  if current_version is null then return 0; end if;
  if current_version <> expected then raise exception 'Version conflict. Refresh and retry.' using errcode = 'P0001'; end if;
  update public.capital_books
     set book = '{"accounts": [], "entries": []}'::jsonb, version = version + 1, updated_at = now()
   where owner = uid;
  -- «Будут удалены … и история изменений вашего аккаунта» (текст подтверждения в клиенте).
  delete from public.capital_history where owner = uid;
  delete from public.capital_requests where owner = uid;
  insert into public.capital_history (owner, version, action) values (uid, current_version + 1, 'reset');
  return current_version + 1;
end $$;

-- ---------- RPC: перенос локальной книги в облако ------------------------------------
-- Разрешён только в пустую облачную книгу. Каждая запись проходит те же проверки.

create or replace function public.capital_import(book jsonb)
returns bigint language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  row public.capital_books;
  acc jsonb;
  ent jsonb;
  built jsonb := '{"accounts": [], "entries": []}'::jsonb;
begin
  if uid is null then raise exception 'Authorization required' using errcode = '42501'; end if;
  if jsonb_typeof(book -> 'accounts') <> 'array' or jsonb_typeof(book -> 'entries') <> 'array' then
    raise exception 'Invalid request' using errcode = 'P0001';
  end if;
  insert into public.capital_books (owner) values (uid) on conflict (owner) do nothing;
  select * into row from public.capital_books where owner = uid for update;
  if jsonb_array_length(row.book -> 'accounts') > 0 or jsonb_array_length(row.book -> 'entries') > 0 then
    raise exception 'Cloud book is not empty' using errcode = 'P0001';
  end if;
  for acc in select * from jsonb_array_elements(book -> 'accounts') loop
    if public.capital_find(built -> 'accounts', acc ->> 'id') is not null then
      raise exception 'Duplicate record ID' using errcode = 'P0001';
    end if;
    perform public.capital_check_account(built, acc);
    built := jsonb_set(built, '{accounts}', (built -> 'accounts') || jsonb_build_array(acc));
  end loop;
  -- Займы раньше погашений, иначе погашение не найдёт свой заём.
  for ent in select e from jsonb_array_elements(book -> 'entries') e order by (e ->> 'kind' = 'repay') loop
    if public.capital_find(built -> 'entries', ent ->> 'id') is not null then
      raise exception 'Duplicate record ID' using errcode = 'P0001';
    end if;
    perform public.capital_check_entry(built, ent);
    built := jsonb_set(built, '{entries}', (built -> 'entries') || jsonb_build_array(ent));
  end loop;
  perform public.capital_check_book(built);
  update public.capital_books set book = built, version = version + 1, updated_at = now() where owner = uid;
  insert into public.capital_history (owner, version, action, after) values (uid, row.version + 1, 'import', built);
  return row.version + 1;
end $$;

-- ---------- RPC: удаление аккаунта (требование App Store 5.1.1(v)) -------------------

create or replace function public.capital_delete_account()
returns void language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
begin
  if uid is null then raise exception 'Authorization required' using errcode = '42501'; end if;
  -- Каскад удаляет capital_books, capital_history, capital_requests.
  delete from auth.users where id = uid;
end $$;

-- ---------- Права на функции ---------------------------------------------------------

revoke all on function
  public.capital_write(bigint, uuid, text, jsonb, boolean),
  public.capital_reset(bigint),
  public.capital_import(jsonb),
  public.capital_delete_account()
from public, anon;
grant execute on function
  public.capital_write(bigint, uuid, text, jsonb, boolean),
  public.capital_reset(bigint),
  public.capital_import(jsonb),
  public.capital_delete_account()
to authenticated;
