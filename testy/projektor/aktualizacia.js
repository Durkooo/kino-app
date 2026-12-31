// Balík nainštalovaný skôr (priečinok stary/) sa má sám aktualizovať zo skutočnej stránky, tak ako v projektore: zo súborov a s náhradou rozhrania televízora.
const { chromium } = require('playwright'), fs = require('fs'), path = require('path'), os = require('os');
const limit = setTimeout(() => { console.log('čas vypršal'); process.exit(1); }, 75_000);
(async () => {
  const ctx = await chromium.launchPersistentContext(fs.mkdtempSync(path.join(os.tmpdir(), 'akt-')), { viewport: { width: 1920, height: 1080 } }), p = ctx.pages()[0], errors = [];
  await ctx.addInitScript(() => { window.webapis = { appcommon: { AppCommonScreenSaverState: { SCREEN_SAVER_ON: 1, SCREEN_SAVER_OFF: 0 }, setScreenSaver() {} } }; window.tizen = { application: { getCurrentApplication: () => ({ exit() {} }) }, tvinputdevice: { registerKey() {} } }; });
  p.on('pageerror', e => errors.push(e.message)); p.on('console', m => m.type() === 'error' && errors.push('konzola ' + m.text().slice(0, 160)));
  for (let i = 1; i <= 2; i++) {
    const t0 = Date.now(); await p.goto('file://' + path.join(__dirname, 'stary/index.html')); await p.waitForTimeout(2500);
    console.log(`${i}. otvorenie:`, await p.evaluate(() => ({ verzia: document.documentElement.dataset.verzia, appka: document.body.classList.contains('app'), obrazovka: document.querySelector('.screen')?.className, text: document.querySelector('#app').innerText.slice(0, 90).replaceAll('\n', ' | '), skuska: localStorage['kino-skuska'] ?? null, rychlost: document.querySelector('#app').innerText.includes('Rýchlosť pripojenia') })));
    const gear = p.locator('.btn:has-text("Zadať ručne")'); if (await gear.count()) { await gear.click(); await p.waitForTimeout(600); console.log('   Rýchlosť pripojenia v Nastaveniach:', (await p.locator('.screen:not([inert])').innerText()).includes('Rýchlosť pripojenia')); if (i > 1) await p.screenshot({ path: 'akt.png' }); }
    await p.waitForFunction(() => localStorage['kino-verzia'], null, { timeout: 15000 }).catch(() => {}); console.log('   stiahnutá verzia', await p.evaluate(() => JSON.parse(localStorage['kino-verzia'] ?? 'null')?.n));
  }
  // Vymyslený účet: odpoveď musí prísť zo skutočného Webshare priamo do appky spustenej zo súborov.
  await p.evaluate(() => { localStorage['kino.webshare'] = JSON.stringify({ login: 'vymysleny' + Date.now(), key: '0'.repeat(40) }); }); await p.goto('file://' + path.join(__dirname, 'stary/index.html')); await p.waitForTimeout(1500);
  const manual = p.locator('.btn:has-text("Zadať ručne")'); if (await manual.count()) await manual.click(); await p.waitForTimeout(4000); const text = await p.locator('.screen:not([inert])').innerText(); console.log('Webshare v Nastaveniach:', /Webshare/.test(text), '| skutočná odpoveď:', /Prihlásenie už neplatí/.test(text));
  console.log('chyby', errors); await ctx.close(); clearTimeout(limit);
})();
