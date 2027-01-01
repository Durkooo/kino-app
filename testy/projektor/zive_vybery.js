// Skutočná stránka bez TMDB kľúča: výbery majú obrázky a otvorí sa film z výberu.
const { chromium } = require('playwright');
const end = setTimeout(() => { console.log('čas vypršal'); process.exit(1); }, 70_000);
(async () => {
  const b = await chromium.launch(), p = await (await b.newContext({ viewport: { width: 1920, height: 1080 }, serviceWorkers: 'block' })).newPage(), errors = [];
  p.on('pageerror', e => errors.push(e.message));
  const cinemeta = { url: 'https://v3-cinemeta.strem.io/manifest.json', manifest: await (await fetch('https://v3-cinemeta.strem.io/manifest.json')).json() };
  await p.addInitScript(a => { localStorage['kino.addons'] = JSON.stringify([a]); }, cinemeta);
  await p.goto('https://durkooo.github.io/kino-app/'); await p.waitForTimeout(2500); console.log('verzia', await p.evaluate(() => document.documentElement.dataset.verzia));
  await p.locator('.pager button').nth(1).click(); await p.waitForTimeout(2500); await p.screenshot({ path: 's-zive-vybery-1.png' });
  console.log('riadok', (await p.locator('.row:not([inert]) h2').innerText()).split('\n')[0], 'obrázky', await p.evaluate(() => [...document.querySelectorAll('.row:not([inert]) img')].filter(i => i.naturalWidth > 100).length));
  await p.locator('.row:not([inert]) .card button').nth(1).click(); await p.waitForTimeout(3000); await p.screenshot({ path: 's-zive-vybery-2.png' });
  console.log('výber', await p.locator('.theme h1').innerText().catch(() => '?'), 'plagáty', await p.evaluate(() => [...document.querySelectorAll('.theme img')].filter(i => i.naturalWidth > 50).length));
  await p.locator('.theme .card button').first().click(); await p.waitForTimeout(3000); console.log('detail', (await p.locator('.screen:not([inert])').innerText()).slice(0, 120).replaceAll('\n', ' | ')); await p.screenshot({ path: 's-zive-vybery-3.png' });
  console.log('chyby', errors); clearTimeout(end); await b.close();
})();
