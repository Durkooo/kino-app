// Prenos z iPhonu od čísla po hotový Domov, na stránke aj v nainštalovanej appke. iPhone hrá Python a stránka, ktorú vyrobil Swift.
const { run, M } = require('./zaklad.js'), fs = require('fs'), path = require('path'), { execFileSync } = require('child_process'), crypto = require('crypto');
const isApp = process.argv[2] === 'appka', SITE = 'https://durkooo.github.io/kino-app/', ROOT = path.join(__dirname, '../web');
const types = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.css': 'text/css', '.svg': 'image/svg+xml' };
const phone = { polls: 0, approved: false, refused: false, off: false, checks: new Set() };
run(isApp ? 'prenos-appka' : 'prenos-stranka', '1920x1080', async t => {
  const { p } = t; await t.until('uvítanie', async () => (await t.text('.herotext .name')) === 'Kino'); await t.wait(200); await t.shot('1');
  const type = async d => { for (const c of d) if (isApp) await p.keyboard.press(c); else await t.click(`.pad .btn:has-text("${c}")`); };
  if (isApp) { t.is('výber', await t.active(), 'Preniesť z iPhonu'); await t.key('Enter'); } else await t.click('.btn.main');
  await t.wait(200); t.is('bez čísla sa nedá ďalej', await p.locator('.screen:not([inert]) .btn.main').isDisabled());
  await type('99999999'); await t.click('.btn.main'); await t.until('zlé číslo', async () => (await t.text('.error')).includes('nesedí')); for (let i = 0; i < 8; i++) await p.keyboard.press('Backspace');
  await type('306'); t.is('číslo', await t.text('.code'), '306'); await t.shot('2'); await t.click('.btn.main');
  if (!isApp) { await p.waitForURL(/192\.168\.1\.50:8099\/\?k=/); await t.until('číslo na stránke z iPhonu', async () => /^\d{4}$/.test(await p.locator('b').innerText())); await t.wait(1300); await t.shot('3'); }
  else { await t.until('číslo v appke', async () => /^\d{4}$/.test(await t.text('.code') ?? '')); t.is('rovnaké číslo ako na iPhone', phone.checks.has(await t.text('.code'))); await t.shot('3'); }
  t.is('bez povolenia nič', [phone.polls > 0, await p.evaluate(() => !localStorage['kino.addons'])], [true, true]);
  phone.approved = true;
  await t.until('Domov s údajmi', async () => (await t.count('.row:not([inert]) .card')) >= 1 && (await t.text('.row h2') ?? '').startsWith('Pokračovať'), 9000);
  t.has('oznam', await p.locator('.toast').innerText(), 'Prenesené · 2 addony · Webshare · Sosáč · 1 titul do zoznamu · 2 rozpozerané');
  t.is('adresa bez údajov', await p.evaluate(() => location.hash), ''); t.is('jedna obrazovka', [await t.screens(), await t.name()], [1, 'home']); t.is('tajný kľúč zmizol', await t.store('transferKey'), null);
  t.is('addony', (await t.store('addons')).map(a => a.manifest.id), ['web.share', 'sosac']); t.is('nastavenia addonu', (await t.store('addons'))[1].url.endsWith('?userId=x')); t.is('kľúč', await t.store('tmdb'), 'skusobny'); t.is('účet Webshare', await t.store('webshare'), { login: 'skuska', key: M.KEY }); t.is('účet Sosáča', await t.store('sosac'), { login: 'skuska2', key: M.SOKEY }); t.is('pozreté', (await t.store('watched')).length, 2);
  await t.until('film', async () => (await t.text('.herotext .name')) === 'Stratený vlak'); await t.shot('4');
  // Druhý prenos nič nezdvojí; zamietnutie a vypnutý iPhone sa ohlásia.
  if (isApp) {
    phone.approved = false; phone.refused = true; await p.evaluate(() => history.length); await t.click('.topbar .round', 3); await t.click('.btn.main'); await type('306'); await t.click('.btn.main'); await t.until('zamietnuté', async () => (await t.text('.error') ?? '').includes('zamietnutý'));
    phone.refused = false; phone.off = true; await t.click('.btn.main'); await t.until('neodpovedá', async () => (await t.text('.error') ?? '').includes('neodpovedá'), 9000);
    phone.off = false; phone.approved = true; await t.click('.btn.main'); await t.until('znova Domov', async () => (await t.name()) === 'home' && (await t.count('.row:not([inert]) .card')) >= 1, 9000); t.is('nezdvojené', [(await t.store('list')).length, Object.keys(await t.store('progress')).length], [1, 2]); await t.wait(500);
    await t.tvBack(); await t.until('otázka na skončenie', async () => (await p.locator('.ask').innerText()).includes('Skončiť s Kinom?')); t.is('neskončilo samo', await p.evaluate(() => window.skoncilo ?? false), false); await p.locator('.ask .btn').first().click(); await t.wait(100); t.is('skončilo', await p.evaluate(() => window.skoncilo)); t.is('tlačidlá ovládača', await p.evaluate(() => window.klavesy.length), 6);
  }
}, { empty: true, url: isApp ? undefined : SITE, before: async t => {
  if (isApp) await t.p.addInitScript(() => { window.klavesy = []; window.tizen = { application: { getCurrentApplication: () => ({ exit: () => { window.skoncilo = true; } }) }, tvinputdevice: { registerKey: k => window.klavesy.push(k) } }; });
  await t.ctx.route(u => u.hostname === 'durkooo.github.io', r => { const f = new URL(r.request().url()).pathname.replace('/kino-app/', '') || 'index.html'; r.fulfill({ contentType: types[path.extname(f)], body: fs.readFileSync(path.join(ROOT, f)) }); });
  await t.ctx.route(u => u.hostname === '192.168.1.50', r => {
    const u = new URL(r.request().url()), k = u.searchParams.get('k'), head = { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': '*', 'Access-Control-Allow-Private-Network': 'true' };
    if (phone.off || u.port !== '8099') return r.abort();
    if (r.request().method() === 'OPTIONS') return r.fulfill({ status: 204, headers: head });
    const d = crypto.createHash('sha256').update(Buffer.from(k, 'base64url')).digest(), check = String([...d.subarray(0, 4)].reduce((n, b) => (n * 256 + b) % 10000, 0)).padStart(4, '0'); phone.checks.add(check);
    if (u.pathname === '/') return r.fulfill({ contentType: 'text/html; charset=utf-8', body: fs.readFileSync(path.join(__dirname, 'prenos/stranka.html'), 'utf8').replace('0427', check) });
    phone.polls++;
    r.fulfill({ contentType: 'application/json', headers: head, body: JSON.stringify(phone.refused ? { state: 'no' } : phone.approved ? { state: 'ok', data: execFileSync('python3', [path.join(__dirname, 'zapecat.py'), k, path.join(__dirname, 'prenos/obsah.json')]).toString() } : { state: 'wait', check }) });
  });
} });
