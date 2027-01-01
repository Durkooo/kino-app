// Úspornejšie kreslenie na televízore a projektore: text hneď, veľký obrázok až po zastavení, výber ostáva na mieste. Použitie: beh_svetle.js
const { chromium } = require('playwright'), M = require('./makety.js');
const limit = setTimeout(() => { console.log('✗ svetlé: čas vypršal'); process.exit(1); }, 60_000), begin = Date.now();
let n = 0, bad = 0; const is = (what, a, b = true) => { n++; if (JSON.stringify(a) !== JSON.stringify(b)) { bad++; console.log(`✗ ${what}: ${JSON.stringify(a)} ≠ ${JSON.stringify(b)}`); } };
(async () => {
  const b = await chromium.launch();
  for (const [name, ua, isLight] of [['projektor', 'Mozilla/5.0 (SMART-TV; LINUX; Tizen 9.0) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 TV Safari/537.36', true], ['LG', 'Mozilla/5.0 (Web0S; Linux/SmartTV) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/108.0.0.0 Safari/537.36', true], ['počítač', undefined, false]]) {
    const ctx = await b.newContext({ viewport: { width: 1920, height: 1080 }, userAgent: ua }), p = await ctx.newPage(), errors = []; p.setDefaultTimeout(8000); p.on('pageerror', e => errors.push(e.message)); await M.route(ctx);
    await p.goto('http://127.0.0.1:8123/navod/'); await p.evaluate(a => { localStorage['kino.addons'] = JSON.stringify(a); localStorage['kino.tmdb'] = '"skusobny"'; }, M.ADDONS); await p.goto('http://127.0.0.1:8123/');
    const until = async (what, f, ms = 6000) => { const end = Date.now() + ms; while (Date.now() < end) { if (await f().catch(() => false)) return; await p.waitForTimeout(40); } is(name + ': ' + what, false); };
    const look = () => p.evaluate(() => { const a = document.activeElement; return { card: a.closest('.card') ? a.ariaLabel : null, text: document.querySelector('.herotext .name')?.textContent, pics: [...document.querySelectorAll('.home > .stage img')].map(i => i.src) }; });
    is(name + ': úsporné', await p.evaluate(() => document.body.classList.contains('light')), isLight);
    await p.keyboard.press('ArrowDown'); await until('karta', async () => (await look()).card); await until('obrázok', async () => (await look()).pics.length === 1); await p.waitForTimeout(1600);
    await p.evaluate(() => { window.zmeny = 0; new MutationObserver(l => l.forEach(m => m.addedNodes.forEach(x => x.tagName === 'IMG' && window.zmeny++))).observe(document.querySelector('.home > .stage'), { childList: true }); });
    const before = (await look()).card; let same = 0; for (let i = 0; i < 6; i++) { await p.keyboard.press('ArrowRight'); await p.waitForTimeout(110); const l = await look(); if (l.card === l.text) same++; }
    const now = await look(); is(name + ': posunulo sa', now.card !== before); is(name + ': text hneď', same >= 5); if (isLight) is(name + ': cestou najviac jeden obrázok', await p.evaluate(() => window.zmeny) <= 1);
    await until('obrázok po zastavení', async () => { const l = await look(); return l.pics.length === 1 && l.card === l.text && (await p.evaluate(() => window.zmeny)) >= 1; });
    // Návrat z detailu: výber ostane na tej istej karte.
    await p.keyboard.press('Enter'); await until('detail', () => p.locator('.detail').isVisible()); await p.goBack(); await until('späť na tej istej karte', async () => (await look()).card === now.card);
    for (let i = 0; i < 4; i++) { await p.keyboard.press('ArrowDown'); await p.waitForTimeout(450); }
    is(name + ': vzdialené riadky', await p.evaluate(() => { const r = [...document.querySelectorAll('.home .row')], at = r.findIndex(x => x.contains(document.activeElement)); return at > 1 && r.every((x, i) => (getComputedStyle(x).visibility === 'hidden') === (document.body.classList.contains('light') && Math.abs(i - at) > 1)); }));
    is(name + ': výber vidno', await p.evaluate(() => { const r = document.activeElement.getBoundingClientRect(); return r.top > 600 && r.bottom < 1080; }));
    is(name + ': chyby', errors, []); await ctx.close();
  }
  await b.close(); clearTimeout(limit); console.log(`${bad ? '✗' : '✓'} svetlé: ${n} kontrol, ${bad} chýb, ${((Date.now() - begin) / 1000).toFixed(0)} s`); process.exit(bad ? 1 : 0);
})().catch(e => { console.log('✗ svetlé:', e.message); process.exit(1); });
