import { useEffect, useRef, type ReactNode } from "react";
import { X } from "lucide-react";
import { useI18n } from "../i18n/I18nProvider";

/** Модальное окно на нативном <dialog> (фокус-ловушка и Esc — средствами браузера). */
export function Modal({ title, close, children }: { title: ReactNode; close: () => void; children: ReactNode }) {
  const { tr } = useI18n();
  const ref = useRef<HTMLDialogElement>(null);
  useEffect(() => {
    ref.current?.showModal();
  }, []);
  return (
    <dialog ref={ref} onCancel={close}>
      <header>
        <h2>{title}</h2>
        <button className="icon" onClick={close} aria-label={tr("Закрыть")}>
          <X size={18} />
        </button>
      </header>
      {children}
    </dialog>
  );
}
