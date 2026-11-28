-- Тесты миграции capital_core на PostgreSQL 16 (после 00_auth_shim.sql и миграции).
-- Запуск: см. scripts/test-sql.sh. Любая неудачная проверка прерывает выполнение (ON_ERROR_STOP).
\set ON_ERROR_STOP on
set client_min_messages = warning;

create or replace function pg_temp.expect_error(stmt text, expected text) returns void language plpgsql as $$
declare
  failed boolean := false;
  msg text;
begin
  begin
    execute stmt;
  exception when others then
    failed := true;
    msg := sqlerrm;
  end;
  if not failed then
    raise exception 'ОЖИДАЛАСЬ ОШИБКА "%", но запрос выполнился: %', expected, stmt;
  end if;
  if msg not like '%' || expected || '%' then
    raise exception 'Ожидалась ошибка "%", получено "%" для: %', expected, msg, stmt;
  end if;
  raise notice 'ok — ошибка "%"', expected;
end $$;

create or replace function pg_temp.check(cond boolean, what text) returns void language plpgsql as $$
begin
  if not coalesce(cond, false) then raise exception 'ПРОВЕРКА НЕ ПРОЙДЕНА: %', what; end if;
  raise notice 'ok — %', what;
end $$;
set client_min_messages = notice;

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-00000000000a', 'a@test.local'),
  ('00000000-0000-0000-0000-00000000000b', 'b@test.local');

-- ---------- anon: никакого доступа ----------
set role anon;
select pg_temp.expect_error('select * from public.capital_books', 'permission denied');
select pg_temp.expect_error($$select public.capital_write(0, gen_random_uuid(), 'accounts', '{}'::jsonb, false)$$, 'permission denied');
reset role;

-- ---------- пользователь A ----------
set role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000000a', false);

select pg_temp.check(
  public.capital_write(0, '11111111-1111-1111-1111-111111111111', 'accounts',
    '{"id":"main","name":"Основной","space":"Личные","type":"Банк","currency":"EUR","opening":100000,"rate":1000000,"date":"2025-01-01"}', false) = 1,
  'создание счёта → версия 1');

select pg_temp.check(
  public.capital_write(1, '11111111-1111-1111-1111-111111111111', 'accounts',
    '{"id":"main","name":"Основной","space":"Личные","type":"Банк","currency":"EUR","opening":100000,"rate":1000000,"date":"2025-01-01"}', false) = 1,
  'повтор того же request_id не применяется повторно (идемпотентность)');

select pg_temp.check((select version from public.capital_books) = 1, 'версия не изменилась после повтора');
select pg_temp.expect_error($$select public.capital_write(0, gen_random_uuid(), 'accounts',
  '{"id":"x","name":"X","space":"Л","type":"Банк","currency":"EUR","opening":0,"rate":1000000,"date":"2025-01-01"}', false)$$,
  'Version conflict');

select pg_temp.expect_error($$update public.capital_books set version = 99$$, 'permission denied');
select pg_temp.expect_error($$insert into public.capital_history (owner, version, action) values (auth.uid(), 1, 'reset')$$, 'permission denied');
select pg_temp.expect_error($$select * from public.capital_requests$$, 'permission denied');

-- Счёт: валюта и учётный курс неизменны
select pg_temp.expect_error($$select public.capital_write(1, gen_random_uuid(), 'accounts',
  '{"id":"main","name":"Основной","space":"Личные","type":"Банк","currency":"USD","opening":100000,"rate":900000,"date":"2025-01-01"}', false)$$,
  'Currency and valuation rate are locked');
select pg_temp.expect_error($$select public.capital_write(1, gen_random_uuid(), 'accounts',
  '{"id":"eur2","name":"E","space":"Л","type":"Банк","currency":"EUR","opening":0,"rate":999999,"date":"2025-01-01"}', false)$$,
  'Invalid account');
select pg_temp.expect_error($$select public.capital_write(1, gen_random_uuid(), 'accounts',
  '{"id":"bad","name":"B","space":"Л","type":"Банк","currency":"EUR","opening":0,"rate":1000000,"date":"not-a-date"}', false)$$,
  'Invalid account');

-- Операции
select pg_temp.check(public.capital_write(1, gen_random_uuid(), 'entries',
  '{"id":"inc1","kind":"income","account":"main","amount":5000,"title":"Доход","category":"Услуги","date":"2025-03-10T12:00:00.000Z","booked":"2025-03-10","target":"","received":0,"note":"","tags":"","loan":"","due":""}', false) = 2,
  'доход сохранён');
select pg_temp.expect_error($$select public.capital_write(2, gen_random_uuid(), 'entries',
  '{"id":"z","kind":"income","account":"main","amount":0,"title":"T","category":"","date":"2025-03-10T12:00:00.000Z","booked":"2025-03-10","target":"","received":0,"note":"","tags":"","loan":"","due":""}', false)$$,
  'Invalid entry');
select pg_temp.expect_error($$select public.capital_write(2, gen_random_uuid(), 'entries',
  '{"id":"f","kind":"income","account":"main","amount":10,"title":"T","category":"","date":"2999-01-01T00:00:00.000Z","booked":"2999-01-01","target":"","received":0,"note":"","tags":"","loan":"","due":""}', false)$$,
  'Invalid entry');
select pg_temp.expect_error($$select public.capital_write(2, gen_random_uuid(), 'entries',
  '{"id":"main","kind":"income","account":"main","amount":10,"title":"T","category":"","date":"2025-03-10T12:00:00.000Z","booked":"2025-03-10","target":"","received":0,"note":"","tags":"","loan":"","due":""}', false)$$,
  'Duplicate record ID');
select pg_temp.expect_error($$select public.capital_write(2, gen_random_uuid(), 'entries',
  '{"id":"fx1","kind":"expense","account":"main","amount":9201,"original":10000,"currency":"USD","fx":920000,"fxDate":"2025-03-10","fxSource":"Manual","title":"T","category":"","date":"2025-03-10T12:00:00.000Z","booked":"2025-03-10","target":"","received":0,"note":"","tags":"","loan":"","due":""}', false)$$,
  'Invalid FX snapshot');
select pg_temp.check(public.capital_write(2, gen_random_uuid(), 'entries',
  '{"id":"fx1","kind":"expense","account":"main","amount":9200,"original":10000,"currency":"USD","fx":920000,"fxDate":"2025-03-10","fxSource":"Manual","title":"T","category":"","date":"2025-03-10T12:00:00.000Z","booked":"2025-03-10","target":"","received":0,"note":"","tags":"","loan":"","due":""}', false) = 3,
  'мультивалютная операция с верным курсом сохранена');

-- Долг и частичные погашения
select pg_temp.check(public.capital_write(3, gen_random_uuid(), 'entries',
  '{"id":"loan","kind":"borrow","account":"main","amount":30000,"title":"Заём","category":"Заём","date":"2025-03-11T12:00:00.000Z","booked":"2025-03-11","target":"","received":0,"note":"","tags":"","loan":"","due":"2099-01-01"}', false) = 4,
  'заём сохранён');
select pg_temp.expect_error($$select public.capital_write(4, gen_random_uuid(), 'entries',
  '{"id":"bad-due","kind":"borrow","account":"main","amount":1,"title":"Заём","category":"","date":"2025-03-11T12:00:00.000Z","booked":"2025-03-11","target":"","received":0,"note":"","tags":"","loan":"","due":"2025-03-01"}', false)$$,
  'Invalid due date');
select pg_temp.check(public.capital_write(4, gen_random_uuid(), 'entries',
  '{"id":"rep1","kind":"repay","account":"main","amount":10000,"title":"Платёж","category":"","date":"2025-03-12T12:00:00.000Z","booked":"2025-03-12","target":"","received":0,"note":"","tags":"","loan":"loan","due":""}', false) = 5,
  'частичное погашение');
select pg_temp.check(
  (select public.capital_outstanding(book, public.capital_find(book -> 'entries', 'loan')) from public.capital_books) = 20000,
  'остаток долга 200,00');
select pg_temp.expect_error($$select public.capital_write(5, gen_random_uuid(), 'entries',
  '{"id":"rep2","kind":"repay","account":"main","amount":20001,"title":"Платёж","category":"","date":"2025-03-12T12:00:00.000Z","booked":"2025-03-12","target":"","received":0,"note":"","tags":"","loan":"loan","due":""}', false)$$,
  'Debt overpaid');
select pg_temp.expect_error($$select public.capital_write(5, gen_random_uuid(), 'entries',
  '{"id":"loan","kind":"borrow","account":"main","amount":5000,"title":"Заём","category":"Заём","date":"2025-03-11T12:00:00.000Z","booked":"2025-03-11","target":"","received":0,"note":"","tags":"","loan":"","due":"2099-01-01"}', false)$$,
  'Debt overpaid');
select pg_temp.expect_error($$select public.capital_write(5, gen_random_uuid(), 'entries',
  '{"id":"rep3","kind":"repay","account":"main","amount":1,"title":"Платёж","category":"","date":"2025-03-10T12:00:00.000Z","booked":"2025-03-10","target":"","received":0,"note":"","tags":"","loan":"loan","due":""}', false)$$,
  'Invalid repayment');
select pg_temp.expect_error($$select public.capital_write(5, gen_random_uuid(), 'entries', '{"id":"loan"}', true)$$,
  'Delete linked payments first');
select pg_temp.expect_error($$select public.capital_write(5, gen_random_uuid(), 'entries', '{"id":"nope"}', true)$$,
  'Missing record');
select pg_temp.check(public.capital_write(5, gen_random_uuid(), 'entries', '{"id":"rep1"}', true) = 6, 'удаление платежа');

select pg_temp.check((select count(*) from public.capital_history) = 6, 'история: 6 изменений');

-- ---------- пользователь B не видит данные A ----------
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000000b', false);
select pg_temp.check((select count(*) from public.capital_books) = 0, 'RLS: B не видит книгу A');
select pg_temp.check((select count(*) from public.capital_history) = 0, 'RLS: B не видит историю A');
select pg_temp.check(public.capital_reset(6) = 0, 'сброс без облачной книги — ничего не делает');
reset role;
select pg_temp.check((select version from public.capital_books where owner = '00000000-0000-0000-0000-00000000000a') = 6,
  'книга A не тронута действиями B');
set role authenticated;

-- ---------- импорт локальных данных (B) ----------
select pg_temp.check(public.capital_import('{"accounts":[{"id":"m","name":"M","space":"Личные","type":"Банк","currency":"EUR","opening":0,"rate":1000000,"date":"2025-01-01"}],
  "entries":[{"id":"r","kind":"repay","account":"m","amount":100,"title":"P","category":"","date":"2025-02-02T10:00:00.000Z","booked":"2025-02-02","target":"","received":0,"note":"","tags":"","loan":"l","due":""},
             {"id":"l","kind":"lend","account":"m","amount":500,"title":"L","category":"","date":"2025-02-01T10:00:00.000Z","booked":"2025-02-01","target":"","received":0,"note":"","tags":"","loan":"","due":""}]}'::jsonb) = 1,
  'импорт: займы проверяются раньше погашений');
select pg_temp.expect_error($$select public.capital_import('{"accounts":[],"entries":[]}'::jsonb)$$, 'Cloud book is not empty');

-- ---------- сброс (A) ----------
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000000a', false);
select pg_temp.expect_error($$select public.capital_reset(5)$$, 'Version conflict');
select pg_temp.check(public.capital_reset(6) = 7, 'сброс → версия 7');
select pg_temp.check((select book from public.capital_books) = '{"accounts": [], "entries": []}'::jsonb, 'книга пуста');
select pg_temp.check((select count(*) from public.capital_history) = 1, 'история очищена (осталась отметка о сбросе)');

-- ---------- удаление аккаунта (A) ----------
select public.capital_delete_account();
reset role;
select pg_temp.check(not exists (select 1 from auth.users where id = '00000000-0000-0000-0000-00000000000a'), 'пользователь удалён');
select pg_temp.check(not exists (select 1 from public.capital_books where owner = '00000000-0000-0000-0000-00000000000a'), 'книга удалена каскадом');
select pg_temp.check(not exists (select 1 from public.capital_history where owner = '00000000-0000-0000-0000-00000000000a'), 'история удалена каскадом');
select pg_temp.check(exists (select 1 from public.capital_books where owner = '00000000-0000-0000-0000-00000000000b'), 'данные B на месте');
