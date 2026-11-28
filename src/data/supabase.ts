/**
 * Клиент Supabase. Создаётся только если заданы VITE_SUPABASE_URL и VITE_SUPABASE_ANON_KEY.
 * Без них приложение работает в локальном деморежиме (как текущая публикация).
 *
 * В оригинальной сборке переменные не были заданы, поэтому клиент был `null`, а пакет
 * @supabase/supabase-js был полностью вырезан сборщиком (пустой чанк database-*.js).
 * Код облачного режима ниже РЕКОНСТРУИРОВАН по сохранившимся вызовам
 * (таблица capital_books, RPC capital_write / capital_reset) и не проверен на живом проекте.
 */
import { createClient, type SupabaseClient } from "@supabase/supabase-js";

const url = import.meta.env.VITE_SUPABASE_URL as string | undefined;
const anonKey = import.meta.env.VITE_SUPABASE_ANON_KEY as string | undefined;

export const supabase: SupabaseClient | null =
  url && anonKey ? createClient(url, anonKey, { auth: { persistSession: true, autoRefreshToken: true } }) : null;
