// Генерирует ios/CapitalOS/Localization/WebStrings.swift из словаря веб-версии (src/i18n/en.ts),
// чтобы iOS и веб говорили одинаково. Запуск: node scripts/generate-ios-strings.mjs
import fs from "node:fs";
const src = fs.readFileSync("src/i18n/en.ts", "utf8") + fs.readFileSync("src/i18n/serverErrors.ts", "utf8").replace(/.*/s, "");
const pairs = [...src.matchAll(/^\s*("(?:[^"\\]|\\.)*"):\s*\n?\s*("(?:[^"\\]|\\.)*"),?$/gm)].map((m) => [JSON.parse(m[1]), JSON.parse(m[2])]);
const esc = (s) => JSON.stringify(s).replace(/\\u([0-9a-f]{4})/gi, (_, h) => `\\u{${h}}`);
const body = pairs.map(([k, v]) => `        ${esc(k)}: ${esc(v)},`).join("\n");
fs.writeFileSync("ios/CapitalOS/Localization/WebStrings.swift",
`// АВТОГЕНЕРАЦИЯ из src/i18n/en.ts — не править вручную (node scripts/generate-ios-strings.mjs).
enum WebStrings {
    static let en: [String: String] = [
${body}
    ]
}
`);
console.log("strings:", pairs.length);
