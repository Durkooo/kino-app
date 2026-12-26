// Číslo z iPhonu → adresa: stránka musí vrátiť presne to, z čoho ho Swift spočítal.
import fs from 'node:fs';
globalThis.localStorage = { getItem: () => null, setItem() {}, removeItem() {} };
const { addressOf } = await import('../web/zdroj/transfer.js'), all = Object.entries(JSON.parse(fs.readFileSync(new URL('./prenos/cisla.json', import.meta.url))));
const bad = all.filter(([ip, code]) => addressOf(String(code)) !== ip);
console.log(`čísla: ${all.length} adries, ${bad.length} chýb`, bad.slice(0, 5), ['', 'x', '70000', '999999999'].map(addressOf));
