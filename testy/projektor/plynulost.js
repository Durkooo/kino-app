// Ako dlho trvá stlačenie šípky a koľko snímok vypadne, keď je zariadenie slabé. Použitie: plynulost.js <domov|vyber|zoznam> [spomalenie]
const { chromium } = require('playwright'), M = require('./makety.js'); const [what, slow = 6, css = '', tag = ''] = process.argv.slice(2);
setTimeout(() => { console.log('čas vypršal'); process.exit(1); }, 70_000);
(async () => {
  const b = await chromium.launch(), ctx = await b.newContext({ viewport: { width: 1920, height: 1080 } }), p = await ctx.newPage(); M.state.posters = true;
  await M.route(ctx); const fs = require('fs'), pics = f => fs.readFileSync(__dirname + '/jpg/' + f), real = {}; for (const k of ['w1280', 'w500', 'w342']) real[k] = [0, 1, 2, 3, 4, 5].map(i => pics(`${k}-${i}.jpg`));
  await ctx.route(/image\.tmdb\.org|images\.metahub/, r => { const u = r.request().url(), k = /w1280|original|medium/.test(u) && !/poster/.test(u) ? 'w1280' : /w342|w185|poster/.test(u) ? 'w342' : 'w500'; r.fulfill({ contentType: 'image/jpeg', headers: { 'Access-Control-Allow-Origin': '*' }, body: real[k][u.length * 7 % 6 | 0] }); }); await ctx.addInitScript(() => { window.webapis = { appcommon: { AppCommonScreenSaverState: { SCREEN_SAVER_ON: 1, SCREEN_SAVER_OFF: 0 }, setScreenSaver() {} } }; window.tizen = { application: { getCurrentApplication: () => ({ exit() {} }) }, tvinputdevice: { registerKey() {} } }; });
  await p.goto('http://127.0.0.1:8123/navod/'); await p.evaluate(a => {
    localStorage['kino.addons'] = JSON.stringify(a); localStorage['kino.tmdb'] = '"skusobny"'; const now = Date.now();
    localStorage['kino.info'] = JSON.stringify(Object.fromEntries(Array.from({ length: 250 }, (_, i) => ['movie-' + (50000 + i), { t: now - 1e6, v: { tmdb: 50000 + i, name: 'Film ' + i, overview: 'Keď sa po rokoch vráti do mesta, zistí, že '.repeat(12), names: ['a', 'b', 'c'], age: null } }])));
    localStorage['kino.ids'] = JSON.stringify(Object.fromEntries(Array.from({ length: 2500 }, (_, i) => ['movie-' + (50000 + i), { t: now - 1e6, v: 'tt' + (1000000 + i) }])));
  }, M.ADDONS);
  const state = { domov: null, vyber: { name: 'theme', params: { id: 'oscar' }, n: 0 }, zoznam: { name: 'topic', params: { id: 'local' }, n: 0 } }[what];
  if (state) await p.evaluate(s => history.replaceState(s, '', '/'), state);
  await p.goto('http://127.0.0.1:8123/'); if (state) { await p.evaluate(s => history.replaceState(s, ''), state); await p.reload(); } await p.waitForTimeout(2500); if (css) await p.addStyleTag({ content: css });
  const c = await ctx.newCDPSession(p); await c.send('Performance.enable'); await c.send('Emulation.setCPUThrottlingRate', { rate: +slow });
  await p.evaluate(() => { window.frames_ = []; let last = performance.now(); const f = n => { frames_.push(n - last); last = n; requestAnimationFrame(f); }; requestAnimationFrame(f); });
  const metrics = async () => Object.fromEntries((await c.send('Performance.getMetrics')).metrics.map(m => [m.name, m.value]));
  const sets = what === 'domov' ? [['doprava', 'ArrowRight', 12], ['nadol', 'ArrowDown', 5], ['nahor', 'ArrowUp', 4]] : [['doprava', 'ArrowRight', 5], ['nadol', 'ArrowDown', 6], ['nahor', 'ArrowUp', 5]];
  if (what === 'domov') for (let i = 0; i < 2; i++) { await p.keyboard.press('ArrowDown'); await p.waitForTimeout(500); }
  if (what === 'domov') sets.push(['držanie', 'ArrowRight', 12, 90], ['držanie späť', 'ArrowLeft', 12, 90]);
  for (const [name, key, times, gap = 450] of sets) {
    await p.waitForTimeout(700); await b.startTracing(p, { categories: ['devtools.timeline', 'disabled-by-default-devtools.timeline', 'cc'] }); await p.evaluate(() => { frames_.length = 0; }); const a = await metrics(); const t = [];
    for (let i = 0; i < times; i++) { const s = Date.now(); await p.keyboard.press(key); t.push(Date.now() - s); await p.waitForTimeout(gap); }
    const z = await metrics(), fr = await p.evaluate(() => frames_.slice(1)), d = k => ((z[k] - a[k]) * 1000 / times).toFixed(0);
    const ev = JSON.parse((await b.stopTracing()).toString()).traceEvents, sum = n => (ev.filter(e => e.ph === 'X' && n.includes(e.name)).reduce((x, e) => x + (e.dur ?? 0), 0) / 1000 / times).toFixed(0);
    console.log(`${tag}${what} ${name.padEnd(8)} na stlačenie: práca ${d('TaskDuration')} ms (skript ${d('ScriptDuration')}, rozloženie ${d('LayoutDuration')}, štýly ${d('RecalcStyleDuration')}) | snímky nad 50 ms: ${fr.filter(x => x > 50).length}/${fr.length}, najdlhšia ${Math.max(...fr).toFixed(0)} ms | raster ${sum(['RasterTask'])} ms, dekódovanie ${sum(['ImageDecodeTask', 'Decode Image'])}, kreslenie ${sum(['Paint'])}`);
  }
  if (what === 'domov') for (let i = 0; i < 2; i++) {
    await p.waitForTimeout(900); await p.evaluate(() => { frames_.length = 0; }); const t = Date.now(); await p.keyboard.press('Enter'); await p.waitForSelector('.detail .btn'); const shown = Date.now() - t; await p.waitForTimeout(1500);
    const fr = await p.evaluate(() => frames_.slice(1)); await p.evaluate(() => { frames_.length = 0; history.back(); }); await p.waitForTimeout(1000); const bk = await p.evaluate(() => frames_.slice(1));
    console.log(`${tag}detail: tlačidlá za ${shown} ms, snímky nad 50 ms: ${fr.filter(x => x > 50).length}, najdlhšia ${Math.max(...fr).toFixed(0)} ms | späť: ${bk.filter(x => x > 50).length}, najdlhšia ${Math.max(...bk).toFixed(0)} ms`);
  }
  console.log(what, 'prvkov', await p.evaluate(() => document.querySelectorAll('*').length)); await b.close(); process.exit(0);
})().catch(e => { console.log(what, 'PADLO', e.message.split('\n')[0]); process.exit(1); });
