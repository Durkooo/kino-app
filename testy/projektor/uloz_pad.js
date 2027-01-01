// Uloží sa stiahnutá verzia, keď sa Kino ukončí natvrdo (vypnutie projektora) po N sekundách? Použitie: uloz_pad.js <priečinok balíka> <sekundy> <plný|prázdny> [kill|exit]
const { chromium } = require('playwright'), M = require('./makety.js'), fs = require('fs'), path = require('path'), os = require('os');
const [dir, sec, full, how = 'kill'] = process.argv.slice(2), prof = fs.mkdtempSync(path.join(os.tmpdir(), 'pad-')), types = { js: 'text/javascript', css: 'text/css', json: 'application/json' };
const open = async () => {
  const ctx = await chromium.launchPersistentContext(prof, { viewport: { width: 960, height: 540 } });
  await ctx.addInitScript(() => { window.webapis = { appcommon: { AppCommonScreenSaverState: { SCREEN_SAVER_ON: 1, SCREEN_SAVER_OFF: 0 }, setScreenSaver() {} } }; window.tizen = { application: { getCurrentApplication: () => ({ exit() {} }) }, tvinputdevice: { registerKey() {} } }; });
  await M.route(ctx);
  await ctx.route(u => u.protocol === 'file:', r => r.continue());
  await ctx.route('https://durkooo.github.io/**', r => { const f = new URL(r.request().url()).pathname.split('/').pop(); return r.fulfill({ body: fs.readFileSync(path.join(__dirname, '../web', f)), contentType: types[f.split('.').pop()], headers: { 'access-control-allow-origin': '*' } }); });
  return [ctx, ctx.pages()[0]];
};
const url = 'file://' + path.join(__dirname, dir, 'index.html');
(async () => {
  let [ctx, p] = await open();
  // Zariadenie, ktoré sa už používa: addony, história a zapamätané údaje. Najprv sa zapíše na disk celé.
  await p.goto('file://' + path.join(__dirname, dir, 'ikona.png'));
  await p.evaluate(([a, full]) => {
    const now = Date.now(), many = (n, f) => Object.fromEntries(Array.from({ length: n }, (_, i) => f(i)));
    localStorage['kino.addons'] = JSON.stringify(a); localStorage['kino.tmdb'] = '"skusobny"';
    if (full === 'plný') {
      localStorage['kino.info'] = JSON.stringify(many(250, i => ['movie-' + (5000 + i), { t: now, v: { tmdb: 5000 + i, name: 'Film ' + i, overview: 'Keď sa po rokoch vráti do mesta, zistí, že '.repeat(12), names: ['a', 'b', 'c'], aliases: [] } }]));
      localStorage['kino.ids'] = JSON.stringify(many(2500, i => ['movie-' + (5000 + i), { t: now, v: 'tt' + (1000000 + i) }])); localStorage['kino.finds'] = JSON.stringify(many(1500, i => ['tt' + (1000000 + i), { t: now, v: { tmdb: 5000 + i, isMovie: true } }]));
      localStorage['kino.progress'] = JSON.stringify(many(120, i => [M_id(i), { metaId: M_id(i), type: 'movie', name: 'Movie ' + i, videoId: M_id(i), position: 3000, duration: 7000, updated: now - i * 1000 }]));
    }
    function M_id(i) { return 'tt7' + String(i + 1).padStart(6, '0'); }
  }, [M.ADDONS, full]);
  await p.waitForTimeout(1000); await ctx.close();
  [ctx, p] = await open(); await p.goto(url);
  await p.waitForFunction(() => localStorage['kino-verzia'], null, { timeout: 20000 }); const at = (Date.now() - await p.evaluate(() => performance.timeOrigin)) / 1000;
  await p.waitForTimeout(Math.max(0, +sec - at) * 1000);
  if (how === 'kill') { for (const d of fs.readdirSync('/proc')) if (/^\d+$/.test(d) && +d !== process.pid) { try { if (fs.readFileSync(`/proc/${d}/cmdline`, 'utf8').includes('--user-data-dir=' + prof)) process.kill(+d, 9); } catch { /* skončil sám */ } } await new Promise(r => setTimeout(r, 500)); } else await ctx.close();
  [ctx, p] = await open(); await p.goto('file://' + path.join(__dirname, dir, 'ikona.png'));
  const n = await p.evaluate(() => JSON.parse(localStorage['kino-verzia'] ?? 'null')?.n ?? null);
  console.log(`${dir} ${full} ${how}: stiahnuté po ${at.toFixed(1)} s, ukončené po ${sec} s → ${n ? 'uložené' : 'STRATENÉ'}`); await ctx.close(); fs.rmSync(prof, { recursive: true, force: true }); process.exit(0);
})().catch(e => { console.log(dir, sec, full, 'PADLO', e.message.split('\n')[0]); process.exit(1); });
