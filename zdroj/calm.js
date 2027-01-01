// Aby dlhá práca na slabom zariadení nezastavila obrazovku.

/** Slabé zariadenie: projektor a televízory. */
export const isLight = () => globalThis.document?.body?.classList.contains('light') ?? false;

let lastMove = -Infinity;
/** Človek práve stlačil kláves. */
export const moved = () => { lastMove = performance.now(); };
/** Na slabom zariadení počká, kým sa šípkami prestane hýbať. Inde nečaká. */
export const calm = (rest = 300) => new Promise(done => {
  const look = () => { const left = isLight() ? lastMove + rest - performance.now() : 0; if (left > 0) setTimeout(look, left + 5); else done(); };
  look();
});

// Drobné práce, napr. karty do pásov. Robia sa po jednej medzi snímkami, spoločne pre celé Kino.
const jobs = [];
let isRunning = false;
export async function later(...list) {
  jobs.push(...list);
  if (isRunning) return;
  isRunning = true;
  while (jobs.length) {
    await new Promise(r => setTimeout(r, 30));
    const from = performance.now();
    do try { jobs.shift()(); } catch (e) { console.error(e); } while (jobs.length && performance.now() - from < 6);
  }
  isRunning = false;
}

/** list.map(f) po kúskoch: po každých pár milisekundách sa môže prekresliť obrazovka. */
export async function each(list, f) {
  const out = [];
  let from = performance.now();
  for (const x of list) {
    if (performance.now() - from > 8) { await new Promise(r => setTimeout(r)); from = performance.now(); }
    out.push(f(x));
  }
  return out;
}

const spans = [];
/** Pomenuje prácu, aby ju správa o chybe vedela ukázať, keby trvala dlho. */
export function timed(name, f) {
  const from = performance.now();
  try { return f(); } finally {
    const to = performance.now();
    if (to - from > 20) { spans.push({ name, from, to }); if (spans.length > 40) spans.shift(); }
  }
}
/** Ktorá z pomenovaných prác zabrala z tohto času najviac? */
export function nameOfWork(from, to) {
  const share = s => Math.min(s.to, to) - Math.max(s.from, from), best = spans.filter(s => share(s) > (to - from) / 3).sort((a, b) => share(b) - share(a))[0];
  return best?.name ?? 'iné';
}
