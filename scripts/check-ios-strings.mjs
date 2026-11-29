// Проверка: у каждой русской строки интерфейса iOS есть английский перевод.
// Словари: ios/Shared/Localization/WebStrings.swift (общий с веб-версией) и ExtraStrings.swift (только iOS).
// Проверяются: 1) все литералы внутри вызовов tr(…) во всех файлах; 2) прочие русские литералы интерфейса,
// кроме системных имён (действия Siri, названия виджетов — регистрируются в системе на русском),
// подсказок модели ИИ (@Guide), шаблонов и демо-данных.
import fs from "node:fs";
import path from "node:path";
const dict = new Set();
for (const f of ["ios/Shared/Localization/WebStrings.swift", "ios/Shared/Localization/ExtraStrings.swift"])
  for (const m of fs.readFileSync(f, "utf8").matchAll(/^\s*("(?:[^"\\\n]|\\.)*"):/gm)) dict.add(JSON.parse(m[1]));
const has = (k) => dict.has(k) || dict.has(k.trim());
const SYSTEM_FILES = ["CapitalIntents.swift", "SharedIntents.swift", "CapitalWidgets.swift", "TransactionExtractor.swift", "WidgetSnapshot.swift"];
const IGNORE_LINE = /@Guide|@Parameter|IntentDescription|LocalizedStringResource|DisplayRepresentation|configurationDisplayName|\.description\(|\.displayName\(|NSRegularExpression|Pattern|"Русский"|SiriSettingsView|static let phrases|^\s*\("[^"]*CAPITAL OS"/;
const files = [];
function walk(d) { for (const f of fs.readdirSync(d)) { const p = path.join(d, f); fs.statSync(p).isDirectory() ? walk(p) : p.endsWith(".swift") && !p.includes("Localization") && files.push(p); } }
["ios/CapitalOS", "ios/Shared", "ios/CapitalWidgets"].forEach(walk);
const missing = [];
const cyr = /[А-яЁё]/;
for (const f of files) {
  const system = SYSTEM_FILES.includes(path.basename(f));
  fs.readFileSync(f, "utf8").split("\n").forEach((line, i) => {
    const code = line.replace(/\/\/.*$/, "");
    const report = (k) => { if (cyr.test(k) && !k.includes("\\(") && !has(k)) missing.push(`${f}:${i + 1}: ${k}`); };
    // 1) литералы внутри tr(...)
    for (const call of code.matchAll(/\btr\(((?:[^()]|\([^()]*\))*)\)/g))
      for (const m of call[1].matchAll(/"((?:[^"\\]|\\.)*)"/g)) report(m[1]);
    // 2) остальные русские литералы интерфейса
    if (!system && !IGNORE_LINE.test(code)) for (const m of code.matchAll(/"((?:[^"\\]|\\.)*)"/g)) report(m[1]);
  });
}
// Ключи, которые передаются в tr() через переменные (названия разделов, тем, фраз Siri и т. п.)
const indirect = [...fs.readFileSync("ios/CapitalOS/Views/Settings/MoreSettings.swift", "utf8").matchAll(/\("([^"]+)", "([^"]+)"\),/g)].map((m) => m[2]);
for (const k of indirect) if (!has(k)) missing.push(`фраза Siri: ${k}`);
if (missing.length) { console.error("Нет перевода:\n" + [...new Set(missing)].join("\n")); process.exit(1); }
console.log(`iOS: все строки переведены (${dict.size} в словаре, ${files.length} файлов)`);
