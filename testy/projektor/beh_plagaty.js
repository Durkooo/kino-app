// Plagáty, keď server metahub mlčí, nefunguje alebo ich TMDB nemá. Použitie: beh_plagaty.js
const { chromium } = require('playwright'), M = require('./makety.js'), path = require('path');
const limit = setTimeout(() => { console.log('✗ plagáty: čas vypršal'); process.exit(1); }, 70_000), begin = Date.now(), S = M.state;
let n = 0, bad = 0; const is = (what, a, b = true) => { n++; if (JSON.stringify(a) !== JSON.stringify(b)) { bad++; console.log(`✗ ${what}: ${JSON.stringify(a)} ≠ ${JSON.stringify(b)}`); } };
(async () => {
  const browser = await chromium.launch();
  async function run(name, { key = true, ...state }, test) {
    for (const k of ['hang', 'hung', 'posters', 'dead', 'seen']) delete S[k]; Object.assign(S, state, { seen: [] });
    const ctx = await browser.newContext({ viewport: { width: 1920, height: 1080 } }), p = await ctx.newPage(), errors = []; p.setDefaultTimeout(8000); p.on('pageerror', e => errors.push(e.message));
    await M.route(ctx); await p.goto('http://127.0.0.1:8123/navod/ikona.png').catch(() => {});
    await p.goto('http://127.0.0.1:8123/'); await p.evaluate(([a, key]) => { localStorage['kino.addons'] = JSON.stringify(a); if (key) localStorage['kino.tmdb'] = '"skusobny"'; }, [M.ADDONS, key]);
    const t = { p, until: async (what, f, ms = 12000) => { const end = Date.now() + ms; while (Date.now() < end) { if (await f().catch(() => false)) return true; await p.waitForTimeout(80); } is(name + ': ' + what, await f().catch(e => e.message)); },
      theme: async () => { await p.evaluate(() => { history.replaceState({ name: 'theme', params: { id: 'oscar' }, n: 0 }, ''); location.reload(); }); await p.waitForSelector('.theme .card'); },
      // Plagáty na obrazovke: [koľko, koľko je načítaných, servery, koľko má názov v karte]
      posters: sel => p.evaluate(sel => { const c = [...document.querySelectorAll(sel + ' .card.poster')].filter(c => { const r = c.getBoundingClientRect(); return r.top >= 0 && r.bottom <= innerHeight && r.left >= 0 && r.right <= innerWidth; }), i = c.map(c => c.querySelector('img')); return [c.length, i.filter(x => x?.naturalWidth).length, [...new Set(i.filter(x => x?.naturalWidth).map(x => new URL(x.src).host))], c.filter(c => c.querySelector('.none')).length]; }, sel) };
    await test(t); is(name + ': chyby', errors, []); await ctx.close();
  }
  await run('metahub mlčí', { hang: /metahub/, posters: true }, async t => {
    const t0 = Date.now(); await t.theme(); await t.until('plagáty z TMDB', async () => { const [c, ok, hosts] = await t.posters('.theme'); return c >= 12 && ok === c && hosts.join() === 'image.tmdb.org'; }, 4000); is('hneď, bez čakania na metahub', Date.now() - t0 < 4000);
    await t.p.screenshot({ path: path.join(__dirname, 'plagaty-1.png') });
    const finds = () => S.seen.filter(x => x.includes('/find/')).length, all = finds(); is('pýta sa len na to, čo je vidno', all < 45);
    await t.p.evaluate(() => { const c = [...document.querySelectorAll('.theme .card.poster')].at(-1); c.scrollIntoView(); }); await t.until('aj na konci zoznamu', async () => { const [c, ok] = await t.posters('.theme'); return c > 3 && ok === c; }); await t.p.waitForTimeout(1700);
    S.seen.length = 0; await t.theme(); await t.until('druhýkrát z pamäte', async () => { const [c, ok] = await t.posters('.theme'); return c >= 12 && ok === c; }); is('bez otázok', finds(), 0);
  });
  await run('katalóg s mlčiacim serverom', { hang: /metahub/, posters: true }, async t => {
    const id = M.manifests.cinemeta.id + '/movie/' + M.manifests.cinemeta.catalogs.find(c => c.type === 'movie').id;
    const open = async () => { await t.p.evaluate(id => { history.replaceState({ name: 'catalog', params: { id, title: 'Katalóg' }, n: 0 }, ''); location.reload(); }, id); await t.p.waitForSelector('.catalog .card'); };
    await open(); const t0 = Date.now(); await t.until('po chvíli z TMDB', async () => { const [c, ok, hosts] = await t.posters('.catalog'); return c >= 12 && ok === c && hosts.join() === 'image.tmdb.org'; }, 11000); is('čaká najviac 6 sekúnd', Date.now() - t0 < 8000);
    // Server, ktorý mlčal, ide ďalej až na koniec poradia.
    const t1 = Date.now(); await t.p.evaluate(() => [...document.querySelectorAll('.catalog .card.poster')].at(-1).scrollIntoView()); await t.until('ďalšie plagáty', async () => { const [c, ok] = await t.posters('.catalog'); return c > 3 && ok === c; }); is('ďalšie už do 7 sekúnd', Date.now() - t1 < 7500);
  });
  await run('bez kľúča a server mlčí', { key: false, hang: /metahub/ }, async t => { await t.theme(); is('najprv nič', (await t.posters('.theme'))[3], 0); await t.until('potom názvy', async () => { const [c, , , names] = await t.posters('.theme'); return c >= 12 && names === c; }, 9000); await t.p.screenshot({ path: path.join(__dirname, 'plagaty-2.png') }); });
  await run('bez kľúča, server ide', { key: false }, async t => { await t.theme(); await t.until('plagáty z metahub', async () => { const [c, ok, hosts] = await t.posters('.theme'); return c >= 12 && ok === c && hosts.join() === 'images.metahub.space'; }, 4000); is('TMDB sa nepýta', S.seen.filter(x => x.includes('themoviedb')), []); is('bez názvov navyše', (await t.posters('.theme'))[3], 0); });
  await run('TMDB film nepozná', {}, async t => { await t.theme(); await t.until('plagáty z metahub', async () => { const [c, ok, hosts] = await t.posters('.theme'); return c >= 12 && ok === c && hosts.join() === 'images.metahub.space'; }, 5000); });
  await run('nejde nič', { dead: /\/poster\/|find|plagat/ }, async t => { await t.theme(); await t.until('názvy', async () => { const [c, , , names] = await t.posters('.theme'); return c >= 12 && names === c; }, 5000); });
  await browser.close(); clearTimeout(limit); console.log(`${bad ? '✗' : '✓'} plagáty: ${n} kontrol, ${bad} chýb, ${((Date.now() - begin) / 1000).toFixed(0)} s`); process.exit(bad ? 1 : 0);
})().catch(e => { console.log('✗ plagáty:', e.message); process.exit(1); });
