/**
 * Сверка реконструкции с оригиналом (инструмент разработки, не часть продукта).
 * Собирает src/ через esbuild, подставляя React/Recharts из ОРИГИНАЛЬНОГО чанка
 * recovered-build/assets/charts-*.js — так сравниваются только наш код и стили.
 * Использование: node scripts/reconstruction-check/build.mjs <esbuild-module-path> <outDir>
 */
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const [esbuildPath, outDir] = process.argv.slice(2);
const { build } = await import(esbuildPath);
const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, "../..");
const shim = (f) => path.join(here, "shims", f);
const version = JSON.parse(fs.readFileSync(path.join(root, "package.json"), "utf8")).version.split(".").slice(0, 2).join(".");

fs.rmSync(outDir, { recursive: true, force: true });
fs.mkdirSync(path.join(outDir, "assets"), { recursive: true });
await build({
  entryPoints: [path.join(root, "src/main.tsx")],
  bundle: true,
  format: "esm",
  minify: true,
  target: "es2022",
  jsx: "automatic",
  outfile: path.join(outDir, "assets/app.js"),
  external: ["/assets/charts-Z1h-gyBd.js"],
  alias: {
    react: shim("react.js"),
    "react/jsx-runtime": shim("jsx-runtime.js"),
    "react-dom/client": shim("react-dom-client.js"),
    recharts: shim("recharts.js"),
    "lucide-react": shim("lucide-react.js"),
    "@supabase/supabase-js": shim("supabase.js"),
  },
  define: {
    "import.meta.env.VITE_SUPABASE_URL": "undefined",
    "import.meta.env.VITE_SUPABASE_ANON_KEY": "undefined",
    "import.meta.env.VITE_AUTH_GOOGLE": "undefined",
    "import.meta.env.VITE_AUTH_APPLE": "undefined",
    "import.meta.env.PROD": "false",
    __APP_VERSION__: JSON.stringify(version),
  },
  loader: { ".css": "css" },
  logLevel: "warning",
});
fs.copyFileSync(path.join(root, "recovered-build/assets/charts-z1h-gybd.js"), path.join(outDir, "assets/charts-Z1h-gyBd.js"));
for (const f of ["icon-180.png", "icon-192.png", "icon-512.png", "manifest.webmanifest"])
  fs.copyFileSync(path.join(root, "public", f), path.join(outDir, f));
const html = fs
  .readFileSync(path.join(root, "index.html"), "utf8")
  .replace('<script type="module" src="/src/main.tsx"></script>', "")
  .replace("</head>", '  <script type="module" src="/assets/app.js"></script>\n    <link rel="stylesheet" href="/assets/app.css">\n  </head>');
fs.writeFileSync(path.join(outDir, "index.html"), html);
console.log("built", outDir);
