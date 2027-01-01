// Nová verzia nainštalovaného Kina. Sama sa sťahuje v appka/start.js, tu je to isté na tlačidlo a s vysvetlením, keď sa to nepodarí.
// Uložený tvar musí ostať rovnaký ako v start.js, aj staršie nainštalované balíky podľa neho Kino spúšťajú.
import { current, isApp, toast } from './ui.js';

const SITE = 'https://durkooo.github.io/kino-app/', KEY = 'kino-verzia', WAIT = 'kino-cakam', STATE = 'kino-stav';
const get = k => { try { return localStorage.getItem(k); } catch { return null; } };
const set = (k, v) => { try { v == null ? localStorage.removeItem(k) : localStorage.setItem(k, v); } catch { /* uloží sa nabudúce */ } };

/** Číslo verzie, ktorá práve beží. Je to čas jej zostavenia v sekundách. */
export const running = () => +document.documentElement.dataset.verzia || 0;
/** Novšia verzia, ktorá je už stiahnutá a čaká na otvorenie. */
export const waiting = () => { try { const v = JSON.parse(get(KEY)); return v?.n > running() && v.js && v.css ? v.n : null; } catch { return null; } };
export const label = (n = running()) => { if (!n) return ''; const d = new Date(n * 1000); return `z ${d.getDate()}. ${d.getMonth() + 1}. o ${d.getHours()}:${String(d.getMinutes()).padStart(2, '0')}`; };
/** Ako dopadlo posledné sťahovanie na pozadí, do správy o chybe. */
export const lastState = () => get(STATE);

const bytes = t => new TextEncoder().encode(t);
async function isWhole(text, sum, size) {
  // Bez zabezpečeného prostredia televízor odtlačok spočítať nevie, vtedy stačí dĺžka.
  if (!globalThis.crypto?.subtle) return !size || bytes(text).length === size;
  return Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256', bytes(text))), b => b.toString(16).padStart(2, '0')).join('') === sum;
}
const download = async (path, ms) => {
  try { const r = await fetch(SITE + path, { cache: 'no-store', signal: AbortSignal.timeout(ms) }); if (!r.ok) throw new Error('odpoveď ' + r.status); return await r.text(); } catch (e) { throw new Error(`Stránka s novou verziou neodpovedá (${e.name === 'TimeoutError' ? 'trvalo to pridlho' : e.message}). Skontrolujte internet a skúste to znova.`); }
};

/** Stiahne novšiu verziu, ak je. Vráti true, keď je pripravená, false, keď je táto najnovšia. Chyba má text pre človeka. */
export async function fetchNew(step = () => {}) {
  step('Zisťujem, či je novšia…');
  let v;
  const text = await download('verzia.json', 20000);
  try { v = JSON.parse(text); } catch { throw new Error('Stránka s novou verziou odpovedala nezrozumiteľne. Skúste to o chvíľu.'); }
  if (!(v.n > running())) return false;
  if (waiting() >= v.n) return true;
  step('Sťahujem novú verziu…');
  const [js, css] = await Promise.all([['kino.js', v.js], ['style.css', v.css]].map(([f, sum]) => download(`${f}?v=${sum.slice(0, 8)}`, 90000)));
  if (!await isWhole(js, v.js, v.jb) || !await isWhole(css, v.css, v.cb)) throw new Error('Nová verzia sa nestiahla celá. Skúste to o pár minút znova.');
  try { localStorage.setItem(KEY, JSON.stringify({ n: v.n, js, css })); } catch (e) { throw new Error(`Nová verzia sa nedala uložiť (${e.name}). Pomôže nová inštalácia z Macu.`); }
  return true;
}

/** Otvorí Kino odznova v stiahnutej verzii. */
export function apply() {
  const n = waiting();
  if (n) set(WAIT, String(n));
  location.reload();
}

/** Po spustení: povie, či sa aktualizácia z tlačidla podarila, a neskôr oznámi verziu stiahnutú na pozadí. */
export function watch() {
  if (!isApp()) return;
  const asked = +get(WAIT);
  set(WAIT, null);
  if (asked) toast(running() >= asked ? `Kino je aktualizované, verzia ${label()}.` : 'Nová verzia sa v tomto zariadení nespustila, ostáva predošlá. Pomôže nová inštalácia z Macu.', 9);
  let told = 0;
  const tell = () => {
    const n = waiting();
    if (!n || n === told || document.visibilityState === 'hidden' || ['player', 'settings'].includes(current()?.name)) return;
    told = n;
    toast('Nová verzia Kina je stiahnutá. Zapnete ju v Nastaveniach, inak sa použije pri ďalšom otvorení.', 9);
  };
  setInterval(tell, 15000);
}
