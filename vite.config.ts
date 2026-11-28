import { createHash } from "node:crypto";
import { readdirSync, readFileSync, statSync, writeFileSync } from "node:fs";
import { join, relative } from "node:path";
import { defineConfig, type Plugin } from "vite";
import react from "@vitejs/plugin-react";
import pkg from "./package.json";

/**
 * Генерация Service Worker после сборки (воспроизводит sw.js из production-сборки 1.1):
 *  - precache всех файлов dist/ (кроме самого sw.js);
 *  - имя кэша = "capital-os-" + хэш содержимого → при каждом релизе старый кэш удаляется;
 *  - навигация на "/" отдаётся из кэша (офлайн-запуск), прочие GET того же origin — cache-first
 *    только для файлов из списка; внешние запросы (курсы, Supabase) не кэшируются.
 */
function pwaServiceWorker(): Plugin {
  let outDir = "dist";
  return {
    name: "capital-os-service-worker",
    apply: "build",
    configResolved(config) {
      outDir = config.build.outDir;
    },
    writeBundle() {
      const walk = (dir: string): string[] =>
        readdirSync(dir).flatMap((f) => (statSync(join(dir, f)).isDirectory() ? walk(join(dir, f)) : [join(dir, f)]));
      const files = walk(outDir)
        .map((f) => "/" + relative(outDir, f).split("\\").join("/"))
        .filter((f) => f !== "/sw.js")
        .sort();
      const hash = createHash("sha256");
      for (const f of files) hash.update(f).update(readFileSync(join(outDir, f)));
      const name = "capital-os-" + hash.digest("hex").slice(0, 16);
      const sw = `const name=${JSON.stringify(name)}, files=${JSON.stringify(files)};
self.addEventListener('install',e=>e.waitUntil(caches.open(name).then(c=>c.addAll(files))));
self.addEventListener('activate',e=>e.waitUntil(caches.keys().then(keys=>Promise.all(keys.filter(k=>k.startsWith('capital-os-')&&k!==name).map(k=>caches.delete(k)))).then(()=>self.clients.claim())));
self.addEventListener('fetch',e=>{const u=new URL(e.request.url);if(e.request.method!=='GET'||u.origin!==location.origin)return;
if(e.request.mode==='navigate'&&u.pathname==='/'){e.respondWith(caches.open(name).then(c=>c.match('/index.html')).then(r=>r||fetch(e.request)));return}
if(files.includes(u.pathname))e.respondWith(caches.open(name).then(c=>c.match(u.pathname)).then(r=>r||fetch(e.request)))});
`;
      writeFileSync(join(outDir, "sw.js"), sw);
    },
  };
}

export default defineConfig({
  plugins: [react(), pwaServiceWorker()],
  define: {
    __APP_VERSION__: JSON.stringify(pkg.version.split(".").slice(0, 2).join(".")),
  },
  build: {
    target: "es2022",
    rollupOptions: {
      output: {
        // Те же чанки, что в сборке 1.1: React + Recharts → charts, Supabase → database.
        manualChunks: {
          charts: ["react", "react-dom", "recharts"],
          database: ["@supabase/supabase-js"],
        },
      },
    },
  },
});
