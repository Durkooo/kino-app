// Skutočná stránka so skutočnými službami, bez TMDB kľúča a bez osobných adries. Adresy videí sa nevypisujú.
const { chromium } = require('playwright');
const end = setTimeout(() => { console.log('čas vypršal'); process.exit(1); }, 80_000);
(async () => {
  const b = await chromium.launch(), ctx = await b.newContext({ viewport: { width: 1920, height: 1080 }, serviceWorkers: 'block' }), p = await ctx.newPage(), bad = new Set();
  const safe = u => { try { const x = new URL(u); return x.hostname; } catch { return '?'; } };
  p.on('pageerror', e => bad.add('chyba: ' + e.message.replace(/https?:\S+/g, m => safe(m)))); p.on('requestfailed', r => bad.add(`nešlo: ${safe(r.url())} ${r.failure()?.errorText}`)); p.on('response', r => r.status() >= 400 && bad.add(`${r.status()} ${safe(r.url())}`));
  p.on('console', m => m.type() === 'error' && bad.add('konzola: ' + m.text().replace(/https?:\S+/g, u => safe(u)).slice(0, 200)));
  const t0 = Date.now(), say = (...a) => console.log(((Date.now() - t0) / 1000).toFixed(1), ...a);
  const fs = require('fs'), path = require('path');
  // Najnovšie súbory ešte pred nahratím; adresa a služby sú skutočné.
  if (process.argv[2] !== 'nahrate') await ctx.route(u => u.hostname === 'bimbodurko.github.io', r => { const f = new URL(r.request().url()).pathname.replace('/kino-app/', '') || 'index.html'; r.fulfill({ path: path.join(__dirname, '../web', f) }); });
  await p.goto('https://bimbodurko.github.io/kino-app/'); await p.locator('.herotext .name').waitFor(); say('otvorené');
  await p.locator('.btn:has-text("Zadať ručne")').click();
  for (const u of ['https://v3-cinemeta.strem.io/manifest.json', 'https://opensubtitles-v3.strem.io/manifest.json', 'https://stremio.sosac.tv/cs/manifest.json']) { await p.locator('input[type=url]').fill(u); await p.locator('.btn:has-text("Pridať addon")').click(); await p.waitForTimeout(2500); }
  say('addony', await p.locator('.line b').allInnerTexts()); await p.screenshot({ path: 'zive-1.png' });
  await p.goBack(); await p.waitForTimeout(6000); say('riadky', await p.locator('.row h2').allInnerTexts(), 'kariet', await p.locator('.card').count(), await p.locator('.herotext .name').innerText()); await p.screenshot({ path: 'zive-2.png' });
  // Šípkami na riadok Sosáča.
  for (let i = 0; i < 12 && !(await p.locator('.row:not([inert]) h2').innerText()).includes('Populární filmy'); i++) { await p.keyboard.press('ArrowDown'); await p.waitForTimeout(250); }
  await p.locator('.row:not([inert]) .card').first().waitFor({ timeout: 12000 }); await p.waitForTimeout(2500); say('Sosáč', await p.locator('.row:not([inert]) .card').count(), await p.locator('.herotext .name').innerText()); await p.screenshot({ path: 'zive-3.png' });
  await p.keyboard.press('Enter'); await p.waitForTimeout(400); say('po OK', await p.evaluate(() => [history.state.name, history.state.params?.t?.id ?? history.state.params?.id ?? null]));
  await p.waitForTimeout(9000); await p.screenshot({ path: 'zive-4.png' }); say('detail', (await p.locator('.screen:not([inert])').innerText()).replace(/https?:\S+/g, '…').slice(0, 700));
  say('problémy', [...bad]); await b.close(); clearTimeout(end);
})().catch(e => { console.log('✗', e.message.replace(/https?:\S+/g, '…')); process.exit(1); });
