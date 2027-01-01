// Zmeria úpravu zvuku: reč má ostať rovnako hlasná, výbuch o dosť tichší, šepot aspoň taký, aký bol.
const { chromium } = require('playwright'), fs = require('fs'), path = require('path');
const src = fs.readFileSync(path.join(__dirname, '../../web/zdroj/night.js'), 'utf8').replace(/export /g, '');
(async () => {
  const b = await chromium.launch(), p = await b.newPage(); await p.goto('about:blank');
  const r = await p.evaluate(async src => {
    const chain = new Function(src + '; return chain;')(), R = 48000, out = {};
    const run = async (fill, wet) => {
      const c = new OfflineAudioContext(2, R * 6, R), buf = c.createBuffer(2, R * 6, R); for (const k of [0, 1]) fill(buf.getChannelData(k));
      const s = c.createBufferSource(); s.buffer = buf; if (wet) { const x = chain(c); s.connect(x.input); x.output.connect(c.destination); } else s.connect(c.destination);
      s.start(); return (await c.startRendering()).getChannelData(0);
    };
    const db = (d, a, b) => { let n = 0; for (let i = a * R; i < b * R; i++) n += d[i] * d[i]; return 10 * Math.log10(n / ((b - a) * R)); }, peak = d => 20 * Math.log10(d.reduce((m, x) => Math.max(m, Math.abs(x)), 0));
    // Reč: pásmový šum 200 – 4000 Hz po slabikách. Výbuch: hlboký šum. Hlasitosti ako na skutočných filmoch (reč okolo -27 dB).
    let seed = 7; const rnd = () => (seed = (seed * 16807) % 2147483647) / 1073741823.5 - 1;
    const speech = lvl => d => { let a = 0, z = 0, sum = 0; for (let i = 0; i < d.length; i++) { const x = rnd(); a += (x - a) * 0.4; z += (a - z) * 0.026; const e = Math.max(0, Math.sin(2 * Math.PI * 3.5 * i / R)); d[i] = (a - z) * e; sum += d[i] ** 2; } const k = 10 ** (lvl / 20) / Math.sqrt(sum / d.length); for (let i = 0; i < d.length; i++) d[i] *= k; };
    const boom = lvl => d => { let a = 0, sum = 0; for (let i = 0; i < d.length; i++) { a += (rnd() - a) * 0.03; d[i] = a; sum += a * a; } const k = 10 ** (lvl / 20) / Math.sqrt(sum / d.length); for (let i = 0; i < d.length; i++) d[i] = Math.max(-1, Math.min(1, d[i] * k)); };
    for (const [n, f] of [['šepot -40', speech(-40)], ['reč -27', speech(-27)], ['krik -18', speech(-18)], ['hudba -20', boom(-20)], ['výbuch -12', boom(-12)], ['výbuch -8', boom(-8)]]) { const a = await run(f, false), w = await run(f, true); out[n] = [db(a, 1, 6), db(w, 1, 6), db(w, 1, 6) - db(a, 1, 6), 'špička ' + peak(w).toFixed(1), 'prvá desatina ' + (db(w, 0, 0.1) - db(a, 0, 0.1)).toFixed(1)].map(x => typeof x === 'number' ? +x.toFixed(1) : x); }
    return out;
  }, src);
  console.log(r); await b.close();
})();
