/// <reference types="vite/client" />

interface ImportMetaEnv {
  readonly VITE_SUPABASE_URL?: string;
  readonly VITE_SUPABASE_ANON_KEY?: string;
  readonly VITE_AUTH_GOOGLE?: string;
  readonly VITE_AUTH_APPLE?: string;
}

/** Версия приложения (major.minor из package.json), подставляется при сборке. */
declare const __APP_VERSION__: string;
