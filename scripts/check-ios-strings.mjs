// Проверка: у каждой русской строки интерфейса iOS есть английский перевод
// (WebStrings.swift — общий словарь с веб-версией, ExtraStrings.swift — только iOS).
import fs from "node:fs";
import path from "node:path";
const dict = new Set();
for (const f of ["ios/CapitalOS/Localization/WebStrings.swift", "ios/CapitalOS/Localization/ExtraStrings.swift"])
  for (const m of fs.readFileSync(f, "utf8").matchAll(/^\s*("(?:[^"\\\n]|\\.)*"):/gm)) dict.add(JSON.parse(m[1]));
const ALLOWED = new Set(["Русский"]); // название языка не переводится
const files = [];
(function walk(d) { for (const f of fs.readdirSync(d)) { const p = path.join(d, f); fs.statSync(p).isDirectory() ? walk(p) : p.endsWith(".swift") && !p.includes("Localization") && files.push(p); } })("ios/CapitalOS");
const missing = [];
for (const f of files)
  fs.readFileSync(f, "utf8").split("\n").forEach((line, i) => {
    const code = line.replace(/\/\/.*$/, "");
    for (const m of code.matchAll(/"((?:[^"\\]|\\.)*)"/g)) {
      const k = m[1];
      if (/[А-яЁё]/.test(k) && !k.includes("\\(") && !dict.has(k) && !dict.has(k.trim()) && !ALLOWED.has(k)) missing.push(`${f}:${i + 1}: ${k}`);
    }
  });
if (missing.length) { console.error("Нет перевода:\n" + missing.join("\n")); process.exit(1); }
console.log(`iOS: все строки переведены (${dict.size} в словаре, ${files.length} файлов)`);
