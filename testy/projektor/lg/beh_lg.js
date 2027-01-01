// Balík pre televízor LG: rozbalí kino.ipk ako televízor, otvorí ho zo súborov a prejde šípky, kurzor, klávesnicu, film, skončenie aj novú verziu.
const { chromium } = require('playwright'), fs = require('fs'), path = require('path'), os = require('os'), crypto = require('crypto'), { execFileSync } = require('child_process');
const M = require('./makety.js'), WEB = path.join(__dirname, '../web'), dir = fs.mkdtempSync(path.join(os.tmpdir(), 'lg-')), SITE = 'https://durkooo.github.io/kino-app/';
execFileSync('ar', ['x', path.join(WEB, 'kino.ipk')], { cwd: dir }); execFileSync('tar', ['xzf', 'data.tar.gz'], { cwd: dir });
const limit = setTimeout(() => { console.log('✗ lg: čas vypršal'); process.exit(1); }, 60_000), begin = Date.now();
let n = 0, bad = 0; const is = (what, a, b = true) => { n++; if (JSON.stringify(a) !== JSON.stringify(b)) { bad++; console.log(`✗ ${what}: ${JSON.stringify(a)} ≠ ${JSON.stringify(b)}`); } };
const sum = t => crypto.createHash('sha256').update(t).digest('hex'), js = fs.readFileSync(WEB + '/kino.js', 'utf8'), css = fs.readFileSync(WEB + '/style.css', 'utf8'), base = JSON.parse(fs.readFileSync(WEB + '/verzia.json'));
const HOME = dir + '/usr/palm/applications/com.tv.kino', info = JSON.parse(fs.readFileSync(HOME + '/appinfo.json'));
is('súbory', fs.readdirSync(HOME).sort(), ['appinfo.json', 'icon.png', 'index.html', 'kino.js', 'largeIcon.png', 'start.js', 'style.css']); is('hlavná stránka', [info.main, info.type, info.disableBackHistoryAPI], ['index.html', 'web', true]);
is('ikony', ['icon', 'largeIcon'].map(x => fs.readFileSync(`${HOME}/${x}.png`).readUInt32BE(16)), [80, 130]); is('popis balíka', JSON.parse(fs.readFileSync(dir + '/usr/palm/packages/com.tv.kino/packageinfo.json')).app, 'com.tv.kino');
let site = { n: base.n, js, css };
(async () => {
  const ctx = await chromium.launchPersistentContext(fs.mkdtempSync(path.join(os.tmpdir(), 'lg-p-')), { viewport: { width: 1920, height: 1080 }, args: ['--autoplay-policy=no-user-gesture-required'], userAgent: 'Mozilla/5.0 (Web0S; Linux/SmartTV) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/108.0.5359.211 Safari/537.36 WebAppManager' }), errors = [];
  await M.route(ctx); await ctx.route(u => u.protocol === 'file:', r => r.continue());
  await ctx.addInitScript(a => { window.PalmSystem = {}; window.close = () => { window.skoncilo = true; }; if (!localStorage['kino.hotovo']) { localStorage['kino.hotovo'] = '1'; localStorage['kino.addons'] = JSON.stringify(a); localStorage['kino.tmdb'] = '"skusobny"'; } }, M.ADDONS);
  await ctx.route(u => u.href.startsWith(SITE), r => { const f = new URL(r.request().url()).pathname.replace('/kino-app/', ''); r.fulfill({ headers: { 'Access-Control-Allow-Origin': '*' }, contentType: 'text/plain; charset=utf-8', body: { 'verzia.json': JSON.stringify({ n: site.n, js: sum(site.js), css: sum(site.css) }), 'kino.js': site.js, 'style.css': site.css }[f] }); });
  const p = ctx.pages()[0]; p.on('pageerror', e => errors.push(e.message)); p.on('console', m => m.type() === 'error' && errors.push(m.text()));
  const until = async (what, f, ms = 9000) => { const end = Date.now() + ms; while (Date.now() < end) { if (await f().catch(() => false)) { n++; return; } await p.waitForTimeout(60); } is(what, false); };
  const press = async (...k) => { for (const x of k) { await p.keyboard.press(x); await p.waitForTimeout(80); } }, code = async c => { await p.evaluate(c => (document.activeElement ?? document.body).dispatchEvent(new KeyboardEvent('keydown', { keyCode: c, bubbles: true, cancelable: true })), c); await p.waitForTimeout(150); };
  const keys = () => p.evaluate(() => document.body.classList.contains('keys')), name = () => p.evaluate(() => history.state.name), version = () => p.evaluate(() => +document.documentElement.dataset.verzia), ready = () => until('nakreslené', () => p.locator('.herotext .name').isVisible()), input = () => p.evaluate(() => { const a = document.activeElement; return [a.tagName, a.readOnly ?? null]; });
  await p.goto('file://' + HOME + '/index.html'); await ready(); is('verzia z balíka', await version(), base.n); is('je to appka', await p.evaluate(() => document.body.classList.contains('app'))); is('šípky od začiatku', await keys());
  await until('karty', async () => await p.locator('.row:not([inert]) .card').count() > 5);
  // Kurzor ovládača: schová výber šípkami, ukáže šípky na obrazovke; šípka na ovládači výber vráti.
  await p.mouse.move(900, 300); await p.mouse.move(920, 320); await p.waitForTimeout(100); is('kurzor prepne', await keys(), false); is('vidno šípky dolu a hore', await p.locator('.pager').isVisible()); is('bez celej obrazovky', await p.locator('.topbar .full').isVisible(), false); await p.screenshot({ path: path.join(__dirname, 'lg-1.png') });
  await press('ArrowDown'); is('šípka vráti výber', [await keys(), await p.evaluate(() => document.activeElement !== document.body)], [true, true]);
  // Hľadanie: klik kurzorom píše, zavretie klávesnice ani Späť pri nej zo stránky neodíde.
  await p.evaluate(() => [...document.querySelectorAll('.topbar .round')].find(b => /Hľada/.test(b.ariaLabel ?? b.title)).click()); await p.waitForTimeout(400); is('píše hneď', await input(), ['INPUT', false]);
  await p.evaluate(() => document.dispatchEvent(new CustomEvent('keyboardStateChange', { detail: { visibility: false } }))); await code(461); is('zavretá klávesnica', [await input(), await name()], [['INPUT', true], 'search']);
  await p.waitForTimeout(450); await p.locator('.screen:not([inert]) input').click(); is('klik znova píše', await input(), ['INPUT', false]); await code(461); is('Späť len dopíše', [await input(), await name()], [['INPUT', true], 'search']); await code(461); await p.waitForTimeout(300); is('ďalšie Späť odíde', await name(), 'home');
  // Film: schovanie kurzora ponuku neukáže, tlačidlá prehrávania idú.
  await p.locator('.row:not([inert]) .card button').nth(1).click(); await until('detail', async () => await name() === 'detail'); await until('zdroje', async () => await p.locator('.detail .btn.main').isEnabled()); await p.waitForTimeout(800); await p.locator('.detail .btn.main').first().click();
  await until('hrá', () => p.evaluate(() => { const v = document.querySelector('video'); return v && !v.paused && v.currentTime > 0.2; })); await until('ponuka sa schová', () => p.evaluate(() => document.querySelector('.player').classList.contains('idle')));
  await code(1537); await code(1536); is('kurzor ponuku neukáže', await p.evaluate(() => document.querySelector('.player').classList.contains('idle'))); await code(19); is('pauza', await p.evaluate(() => document.querySelector('video').paused)); await code(415); is('hrá ďalej', await p.evaluate(() => document.querySelector('video').paused), false); await p.screenshot({ path: path.join(__dirname, 'lg-2.png') });
  for (let i = 0; i < 5 && await name() !== 'home'; i++) { await code(461); await p.waitForTimeout(300); } is('späť na Domov', await name(), 'home');
  // Späť na Domove sa opýta a skončí.
  await code(461); await until('otázka', () => p.locator('.ask').isVisible()); await code(461); is('Späť otázku zruší', await p.locator('.ask').count(), 0); await code(461); await p.waitForTimeout(200); await press('Enter'); await until('skončí', () => p.evaluate(() => window.skoncilo === true));
  // Texty hovoria o televízore.
  is('nie projektor', await p.evaluate(() => /projektor/i.test(document.body.innerText)), false); await p.evaluate(() => [...document.querySelectorAll('.topbar .round')].find(b => /Nastav/.test(b.ariaLabel ?? b.title)).click()); await p.waitForTimeout(300); await p.locator('.btn:has-text("Preniesť z iPhonu")').first().click(); await p.waitForTimeout(300); is('v prenose', (await p.locator('.screen:not([inert])').innerText()).includes('iPhone aj televízor'));
  // Nová verzia sa stiahne sama.
  site = { n: base.n + 10, js: js + '\n;window.nova = 1;', css }; await p.reload(); await until('stiahnutá', () => p.evaluate(n => JSON.parse(localStorage['kino-verzia'] ?? 'null')?.n === n, base.n + 10)); await p.reload(); await p.waitForTimeout(800); is('nová verzia', [await version(), await p.evaluate(() => window.nova)], [base.n + 10, 1]);
  is('chyby', errors, []); await ctx.close(); fs.rmSync(dir, { recursive: true }); clearTimeout(limit);
  console.log(`lg 1920x1080: ${n} kontrol, ${bad} chýb, ${((Date.now() - begin) / 1000).toFixed(1)} s`); process.exit(bad ? 1 : 0);
})().catch(e => { console.log('✗ lg:', e.message); process.exit(1); });
