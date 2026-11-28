import { useState } from "react";
import { LockKeyhole } from "lucide-react";
import { supabase } from "../data/supabase";
import { useI18n } from "../i18n/I18nProvider";
import { Modal } from "./Modal";

const GOOGLE_ENABLED = import.meta.env.VITE_AUTH_GOOGLE === "1";
const APPLE_ENABLED = import.meta.env.VITE_AUTH_APPLE === "1";

/**
 * Вход / регистрация.
 * Без Supabase — пояснение про деморежим (точно как в текущей публикации).
 * С Supabase — форма email + пароль (РЕКОНСТРУКЦИЯ по сохранившимся строкам интерфейса)
 * и, при включённых флагах, OAuth через Google / Sign in with Apple.
 */
export function LoginDialog({ close }: { close: () => void }) {
  const { tr, message } = useI18n();
  const [signUp, setSignUp] = useState(false);
  const [notice, setNotice] = useState("");
  const [busy, setBusy] = useState(false);

  if (!supabase)
    return (
      <Modal title={tr("Учётная запись")} close={close}>
        <div className="setup">
          <LockKeyhole />
          <p>
            {tr(
              "Сейчас открыт локальный деморежим. Для входа подключите проект Supabase по инструкции в README.",
            )}{" "}
          </p>
        </div>
      </Modal>
    );

  const client = supabase;
  async function oauth(provider: "google" | "apple") {
    const { error } = await client.auth.signInWithOAuth({ provider, options: { redirectTo: location.origin } });
    if (error) setNotice(error.message);
  }

  return (
    <Modal title={tr("Учётная запись")} close={close}>
      <form
        className="setup"
        onSubmit={async (e) => {
          e.preventDefault();
          const form = new FormData(e.currentTarget);
          const credentials = { email: String(form.get("email")), password: String(form.get("password")) };
          setBusy(true);
          setNotice("");
          try {
            const { data, error } = signUp
              ? await client.auth.signUp(credentials)
              : await client.auth.signInWithPassword(credentials);
            if (error) throw error;
            if (signUp && !data.session) setNotice("Проверьте почту для подтверждения регистрации.");
            else close();
          } catch (err) {
            setNotice((err as Error).message);
          } finally {
            setBusy(false);
          }
        }}
      >
        <LockKeyhole />
        <label>
          Email <input name="email" type="email" autoComplete="email" required />
        </label>
        <label>
          {tr("Пароль")}{" "}
          <input
            name="password"
            type="password"
            minLength={8}
            autoComplete={signUp ? "new-password" : "current-password"}
            required
          />
        </label>
        <button className="primary submit" disabled={busy}>
          {tr(signUp ? "Зарегистрироваться" : "Войти")}
        </button>
        <button type="button" className="textbtn" onClick={() => setSignUp(!signUp)}>
          {tr(signUp ? "Уже есть аккаунт" : "Создать аккаунт")}
        </button>
        {GOOGLE_ENABLED && (
          <button type="button" className="textbtn" onClick={() => oauth("google")}>
            {tr("Войти через Google")}
          </button>
        )}
        {APPLE_ENABLED && (
          <button type="button" className="textbtn" onClick={() => oauth("apple")}>
            {tr("Войти через Apple")}
          </button>
        )}
        {notice && <p role="status">{message(notice)}</p>}
      </form>
    </Modal>
  );
}
