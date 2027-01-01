// Nainštalovaný balík: rozbalí kino.wgt, otvorí ho zo súborov ako televízor a prejde uvítanie, prenos, písanie, film, novú verziu aj pokazenú verziu.
const { chromium } = require('playwright'), fs = require('fs'), path = require('path'), os = require('os'), crypto = require('crypto'), { execFileSync } = require('child_process');
const M = require('./makety.js'), WEB = path.join(__dirname, '../web'), dir = fs.mkdtempSync(path.join(os.tmpdir(), 'balik-')), SITE = 'https://durkooo.github.io/kino-app/';
execFileSync('unzip', ['-q', path.join(WEB, 'kino.wgt'), '-d', dir]);
const limit = setTimeout(() => { console.log('✗ balik: čas vypršal'); process.exit(1); }, 60_000), begin = Date.now();
let n = 0, bad = 0; const is = (what, a, b = true) => { n++; if (JSON.stringify(a) !== JSON.stringify(b)) { bad++; console.log(`✗ ${what}: ${JSON.stringify(a)} ≠ ${JSON.stringify(b)}`); } };
const sum = t => crypto.createHash('sha256').update(t).digest('hex'), js = fs.readFileSync(WEB + '/kino.js', 'utf8'), css = fs.readFileSync(WEB + '/style.css', 'utf8'), base = JSON.parse(fs.readFileSync(WEB + '/verzia.json'));
let site = { n: base.n, js, css }, broken = false; const asked = [];
(async () => {
  const profile = fs.mkdtempSync(path.join(os.tmpdir(), 'balik-p-')), ctx = await chromium.launchPersistentContext(profile, { viewport: { width: 1920, height: 1080 } }), errors = [];
  await M.route(ctx); await ctx.route(u => u.protocol === 'file:', r => r.continue());
  await ctx.addInitScript(() => { window.volane = []; window.webapis = { appcommon: { AppCommonScreenSaverState: { SCREEN_SAVER_ON: 1, SCREEN_SAVER_OFF: 0 }, setScreenSaver: v => window.volane.push(v) } }; window.tizen = { application: { getCurrentApplication: () => ({ exit: () => { window.skoncilo = true; } }) }, tvinputdevice: { registerKey() {} } }; });
  await ctx.route(u => u.href.startsWith(SITE), r => {
    const f = new URL(r.request().url()).pathname.replace('/kino-app/', ''); asked.push(f);
    if (broken) return r.abort();
    const body = { 'verzia.json': JSON.stringify({ n: site.n, js: site.sum ?? sum(site.js), css: sum(site.css) }), 'kino.js': site.js, 'style.css': site.css }[f];
    r.fulfill({ headers: { 'Access-Control-Allow-Origin': '*' }, contentType: 'text/plain; charset=utf-8', body });
  });
  const p = ctx.pages()[0], url = 'file://' + dir + '/index.html';
  p.on('pageerror', e => errors.push(e.message)); p.on('console', m => m.type() === 'error' && !/ERR_FILE_NOT_FOUND|ERR_FAILED/.test(m.text()) && errors.push(m.text()));
  const until = async (what, f, ms = 9000) => { const end = Date.now() + ms; while (Date.now() < end) { if (await f().catch(() => false)) return; await p.waitForTimeout(60); } is(what, false); };
  const version = () => p.evaluate(() => +document.documentElement.dataset.verzia), kept = () => p.evaluate(() => JSON.parse(localStorage['kino-verzia'] ?? 'null')?.n ?? null), ready = () => until('nakreslené', () => p.locator('.herotext .name').isVisible());
  const press = async (k, times = 1) => { for (let i = 0; i < times; i++) { await p.keyboard.press(k); await p.waitForTimeout(60); } }, code = c => p.evaluate(c => { const e = new KeyboardEvent('keydown', { bubbles: true, cancelable: true }); Object.defineProperty(e, 'keyCode', { value: c }); (document.activeElement ?? document.body).dispatchEvent(e); }, c);
  await p.goto(url); await ready();
  is('z balíka', await version(), base.n); is('bezpečné prostredie na šifrovanie', await p.evaluate(() => isSecureContext && !!crypto.subtle)); is('vzhľad', await p.evaluate(() => getComputedStyle(document.body).backgroundColor !== 'rgba(0, 0, 0, 0)')); is('výber', await p.evaluate(() => document.activeElement.textContent), 'Preniesť z iPhonu');
  await p.screenshot({ path: path.join(__dirname, 'balik-1.png') });
  // Písanie: prechod šípkami klávesnicu neotvorí, OK áno, Späť ju len zavrie.
  await p.evaluate(() => { localStorage['kino.tmdb'] = JSON.stringify('skusobny'); }); await p.reload(); await ready();
  await until('lupa', () => p.locator('.topbar').isVisible()); await p.evaluate(() => [...document.querySelectorAll('.topbar .round')].find(b => /Hľada/.test(b.ariaLabel ?? b.title)).click()); await p.waitForTimeout(500);
  const input = () => p.evaluate(() => { const a = document.activeElement; return [a.tagName, a.readOnly ?? null]; });
  is('hľadanie píše hneď', await input(), ['INPUT', false]); await code(10009); await p.waitForTimeout(100); is('Späť zavrie klávesnicu', await input(), ['INPUT', true]); is('ostáva v hľadaní', await p.evaluate(() => history.state.name), 'search');
  await press('Enter'); is('OK znova píše', await input(), ['INPUT', false]); await p.keyboard.type('vlak'); await code(65376); await p.waitForTimeout(400); is('Hotovo hľadá', await p.locator('.screen:not([inert]) input').inputValue(), 'vlak');
  await code(10009); await p.waitForTimeout(400); if (await p.evaluate(() => history.state.name) === 'search') { await code(10009); await p.waitForTimeout(400); } is('Späť na Domov', await p.evaluate(() => history.state.name), 'home');
  // Bez kľúča a s katalógom, ktorý neodpovedá, sa šípkami dá prejsť ďalej aj späť a katalóg skúsiť znova.
  const row = () => p.evaluate(() => { const a = document.activeElement, r = a.closest('.row'); return [r?.querySelector('h2')?.childNodes[0]?.data ?? null, a.closest('.card') ? 'karta' : a.textContent]; });
  M.state.dead = /catalog\/movie\/top/; await p.evaluate(a => { localStorage.removeItem('kino.tmdb'); localStorage['kino.addons'] = JSON.stringify(a); }, M.ADDONS); await p.reload(); await ready(); await p.waitForTimeout(500);
  is('na riadku o kľúči', (await row())[1], 'Otvoriť nastavenia'); await press('ArrowDown'); await until('výbery idú aj bez kľúča', async () => JSON.stringify(await row()) === '["Výbery","karta"]'); await press('ArrowDown'); await until('nedostupný katalóg', async () => (await row())[1] === 'Skúsiť znova'); const dead = (await row())[0];
  await press('ArrowDown'); await until('ďalší riadok', async () => (await row())[1] === 'karta'); is('je to iný riadok', (await row())[0] !== dead); await press('ArrowUp'); is('späť na nedostupný', await row(), [dead, 'Skúsiť znova']);
  M.state.dead = null; await press('Enter'); await until('načítaný', async () => (await row())[1] === 'karta'); is('ten istý riadok', (await row())[0], dead); await p.evaluate(() => { localStorage['kino.tmdb'] = JSON.stringify('skusobny'); });
  // Nová verzia sa stiahne na pozadí a použije sa pri ďalšom otvorení.
  site = { n: base.n + 10, js: js + '\n;window.nova = 1;', css: css + '\nbody{--nova:1}' }; await p.reload(); await ready(); is('zatiaľ stará', await version(), base.n); await until('stiahnutá', async () => (await kept()) === base.n + 10, 9000);
  await p.reload(); await ready(); is('nová', [await version(), await p.evaluate(() => [window.nova, getComputedStyle(document.body).getPropertyValue('--nova').trim()])], [base.n + 10, [1, '1']]); is('skúška skončila', await p.evaluate(() => localStorage['kino-skuska'] ?? null), null);
  // Poškodené stiahnutie sa neuloží.
  site = { n: base.n + 20, js: js.slice(0, 5000), css, sum: sum(js) }; await p.reload(); await ready(); await p.waitForTimeout(5600); is('poškodená sa neuloží', await kept(), base.n + 10);
  // Pokazená verzia sa zahodí a Kino sa otvorí z balíka; bez internetu tiež.
  errors.length = 0; broken = true; await p.evaluate(n => localStorage['kino-verzia'] = JSON.stringify({ n, js: 'throw new Error("pokazené")', css: 'a{}' }), base.n + 30); await p.reload(); await ready(); is('z balíka po chybe', [await version(), await kept()], [base.n, null]); is('len čakaná chyba', errors.filter(e => !/pokazené/.test(e)), []); errors.length = 0;
  await p.evaluate(n => { localStorage['kino-verzia'] = JSON.stringify({ n, js: ';', css: 'a{}' }); localStorage['kino-skuska'] = String(n); }, base.n + 30); await p.reload(); await ready(); is('po zamrznutí z balíka', await version(), base.n);
  is('staršia uložená sa nepoužije', await p.evaluate(n => { localStorage['kino-verzia'] = JSON.stringify({ n, js: ';', css: 'a{}' }); }, base.n - 5).then(async () => { await p.reload(); await ready(); return version(); }), base.n);
  is('chyby', errors, []); is('pýta sa len na verziu', [...new Set(asked)].sort(), ['kino.js', 'style.css', 'verzia.json']);
  await ctx.close(); fs.rmSync(profile, { recursive: true }); fs.rmSync(dir, { recursive: true }); clearTimeout(limit);
  console.log(`balik 1920x1080: ${n} kontrol, ${bad} chýb, ${((Date.now() - begin) / 1000).toFixed(1)} s`); process.exit(bad ? 1 : 0);
})().catch(e => { console.log('✗ balik:', e.message); process.exit(1); });
