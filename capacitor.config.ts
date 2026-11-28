import type { CapacitorConfig } from "@capacitor/cli";

/**
 * Capacitor: нативные оболочки iOS/Android вокруг собранного PWA (dist/).
 * Нативные проекты (ios/, android/) ещё НЕ созданы: `npx cap add ios` выполняется на Mac
 * с Xcode после выбора Bundle ID и Apple Team (см. APP_STORE_READINESS.md).
 */
const config: CapacitorConfig = {
  appId: "app.capitalos.mobile", // TODO: подтвердить Bundle ID до регистрации в App Store Connect
  appName: "CAPITAL OS",
  webDir: "dist",
  backgroundColor: "#0d1014",
  ios: {
    contentInset: "never",
    limitsNavigationsToAppBoundDomains: true,
  },
  android: {
    allowMixedContent: false,
  },
  server: {
    androidScheme: "https",
  },
};

export default config;
