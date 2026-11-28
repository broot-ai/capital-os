import { useCallback, useEffect, useRef, useState } from "react";
import type { Session } from "@supabase/supabase-js";
import { applyChange, emptyBook } from "../core/ledger";
import type { Account, Collection, Entry, VersionedBook } from "../core/types";
import { readDemo, writeDemo } from "./demoStore";
import { supabase } from "./supabase";

const DEMO_USER = "demo";

/**
 * Хранилище книги: локальный деморежим или облачная книга Supabase (если настроен).
 * Синхронизация: перезагрузка при фокусе окна, при изменении в другой вкладке и раз в 30 с.
 */
export function useLedger() {
  const [session, setSession] = useState<Session | null>(null);
  const [authReady, setAuthReady] = useState(!supabase);
  const [state, setState] = useState<VersionedBook>({ version: 0, book: emptyBook() });
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");
  const generation = useRef(0); // смена пользователя/подписки
  const request = useRef(0); // последний запрос загрузки
  const [loadedFor, setLoadedFor] = useState<string | null>(null);
  const user = session?.user.id || DEMO_USER;

  // Реконструировано: подписка на сессию Supabase (в оригинальной сборке вырезана, т.к. клиента не было).
  useEffect(() => {
    if (!supabase) return;
    supabase.auth.getSession().then(({ data }) => {
      setSession(data.session);
      setAuthReady(true);
    });
    const { data } = supabase.auth.onAuthStateChange((_event, next) => setSession(next));
    return () => data.subscription.unsubscribe();
  }, []);

  const refresh = useCallback(async () => {
    if (!authReady) return;
    const requestId = ++request.current;
    const gen = generation.current;
    try {
      let next: VersionedBook;
      if (user === DEMO_USER) next = readDemo();
      else {
        const res = await supabase!.from("capital_books").select("book,version").eq("owner", user).maybeSingle();
        if (res.error) throw res.error;
        next = (res.data as VersionedBook | null) || { version: 0, book: emptyBook() };
      }
      if (requestId === request.current && gen === generation.current) {
        setState(next);
        setLoadedFor(user);
        setError("");
      }
    } catch (e) {
      if (gen === generation.current) setError(String((e as Error).message));
    } finally {
      if (requestId === request.current) setLoading(false);
    }
  }, [user, authReady]);

  useEffect(() => {
    generation.current++;
    setLoading(true);
    refresh();
    const onChange = () => {
      refresh();
    };
    window.addEventListener("focus", onChange);
    window.addEventListener("storage", onChange);
    const timer = setInterval(onChange, 30_000);
    return () => {
      generation.current++;
      clearInterval(timer);
      window.removeEventListener("focus", onChange);
      window.removeEventListener("storage", onChange);
    };
  }, [refresh]);

  const ready = loadedFor === user && !loading;

  async function reset(expectedVersion: number) {
    // FIX(P1-reset): сброс разрешён и тогда, когда книга не загрузилась из-за повреждения.
    const failedToLoad = !loading && loadedFor !== user && !!error;
    if (!ready && !failedToLoad) throw Error("Дождитесь загрузки");
    if (user === DEMO_USER) await writeDemo(emptyBook(), expectedVersion, failedToLoad);
    else {
      const res = await supabase!.rpc("capital_reset", { expected: expectedVersion });
      if (res.error) throw res.error;
    }
    await refresh();
  }

  async function save(collection: Collection, item: Account | Entry, deleting = false) {
    if (!ready) throw Error("Дождитесь загрузки");
    const next = applyChange(state.book, collection, item, deleting);
    if (user === DEMO_USER) await writeDemo(next, state.version);
    else {
      const res = await supabase!.rpc("capital_write", {
        expected: state.version,
        request_id: crypto.randomUUID(),
        collection,
        item,
        deleting,
      });
      if (res.error) {
        await refresh();
        throw res.error;
      }
    }
    await refresh();
  }

  return {
    book: loadedFor === user ? state.book : emptyBook(),
    loading: loading || !authReady,
    user,
    session,
    save,
    reset,
    version: state.version,
    error,
    refresh,
  };
}

export type Ledger = ReturnType<typeof useLedger>;
