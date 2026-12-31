// Skúška rýchlosti: meranie súborov aj cez prehrávač, výsledky, poradie zdrojov, zastavenie a vymazanie.
const { run, M } = require('./zaklad.js'), { spawn } = require('child_process'), path = require('path');
const P = 8131, B = `http://127.0.0.1:${P}/`, server = spawn('python3', [path.join(__dirname, 'srv_rychlost.py'), String(P)], { stdio: 'ignore' }); server.unref(); process.on('exit', () => server.kill());
const near = (a, b, part = 0.35) => Math.abs(a - b) < b * part;
const manifest = n => ({ id: 'x.' + n, name: n, version: '1', resources: ['stream'], types: ['movie', 'series'], idPrefixes: ['tt'], catalogs: [] });
const file = (t, size, k) => ({ name: t, title: t, url: `${B}${k}/film.mp4`, behaviorHints: { filename: t, videoSize: size } });
const matrix = { Rychly: [file('Matrix 1999 CZ 1080p.mkv', 8e9, 'cors/60')], Pomaly: [file('Matrix 1999 EN DTS.mkv', 8e9, 'cors/5')], Pokazeny: [file('Matrix 1999 CZ 1080p.mkv', 5e9, 'cors/chyba'), file('Matrix 1999 SK 720p.mkv', 5e9, 'cors/stranka'), file('Matrix 1999 CZ.mkv', 5e9, 'cors/20')],
  Zakazany: [file('Matrix 1999 CZ 1080p.mkv', 6e8, 'zakazane/20')], Mrtvy: [file('Matrix 1999 CZ 1080p.mkv', 5e9, 'zakazane/chyba')], Prazdny: [] };
run('rychlost', '1280x720', async t => {
  const { p } = t; await t.until('Domov', async () => (await t.name()) === 'home'); await p.evaluate(() => document.activeElement?.blur());
  await t.click('.topbar .round', 3); await t.click('.btn:has-text("Zmerať rýchlosť")'); t.is('obrazovka', await t.name(), 'speed'); t.has('vysvetlenie', await t.text('.page'), 'najviac 60 MB'); await t.shot('1');
  const start = Date.now(); await t.click('.btn:has-text("Zmerať")');
  await t.until('píše, čo robí', async () => (await t.text('.page')).includes('Meriam Pomaly…'), 12000); t.is('hotové sa ukáže hneď', await t.count('.lines .line'), 1); await t.shot('2');
  await t.until('hotovo', async () => (await t.count('.btn:has-text("Zmerať znova")')) === 1, 45000); console.log('  meranie', ((Date.now() - start) / 1000).toFixed(1), 's');
  const s = await t.store('speed'), rows = await p.locator('.screen:not([inert]) .lines .line').allInnerTexts(); console.log('  ', JSON.stringify(s.sources));
  t.is('poradie', rows.map(r => r.split('\n')[0]), ['Rychly', 'Pomaly', 'Pokazeny', 'Zakazany', 'Mrtvy', 'Prazdny']);
  t.is('rýchly', near(s.sources.Rychly, 60e6)); t.is('pomalý', near(s.sources.Pomaly, 5e6)); t.is('až tretí súbor', near(s.sources.Pokazeny, 20e6)); t.is('cez prehrávač (súbor je v skutočnosti menší)', near(s.sources.Zakazany, 20e6 * 6e8 / 74.21e6, 0.5)); t.is('uložené len zmerané', Object.keys(s.sources).length, 4);
  t.has('mŕtvy', rows[4], 'Rýchlosť tohto zdroja sa tu zistiť nedá.'); t.has('prázdny', rows[5], 'Skúšobný film v ňom teraz nie je.'); t.has('čo to znamená', rows[1], 'Plynulo pôjdu filmy asi do 3'); t.has('dátum', await t.text('.page h2'), `Zmerané ${new Date().getDate()}. ${new Date().getMonth() + 1}.`); await t.shot('3');
  t.is('po meraní neostalo video', await p.locator('video').count(), 0);
  // Zdroje: v češtine ide 4 GB z rýchleho pred 9 GB z pomalého, tá však v zozname ostane s upozornením.
  await t.back(); t.has('stav v Nastaveniach', await t.text('.page'), 'Filmy sa vyberajú podľa merania.'); await t.back(); await t.until('riadok', async () => (await t.count('.row:not([inert]) .card')) >= 1);
  await t.click('.topbar .round', 0); await p.keyboard.type('vlak'); await t.until('výsledky', async () => (await t.count('.grid .poster')) > 5); await t.click('.grid .poster'); await t.until('zdroj', async () => /dabing|zvuk/.test(await t.text('.sound') ?? '')); await t.click('.actions .btn', 1); await t.wait(500);
  const lines = await p.locator('.screen:not([inert]) .line b').allInnerTexts(); t.is('poradie zdrojov', lines, ['Full HD · 4,0 GB', 'HD · 2,0 GB', 'Full HD · 3,9 GB · môže sa sekať', 'Full HD · 9,0 GB · môže sa sekať']); await t.shot('4');
  // Zastavené meranie nechá predošlé; vymazanie ho zruší.
  await t.back(); await t.back(); await t.back(); await t.click('.topbar .round', 3); await t.click('.btn:has-text("Zmerať rýchlosť")'); t.is('výsledky ostali', await t.count('.lines .line'), 4); await t.click('.btn:has-text("Zmerať znova")'); await t.until('meria', async () => (await t.text('.page')).includes('Meriam')); await t.wait(600); await t.click('.btn:has-text("Zastaviť")');
  await t.until('zastavené', async () => (await t.count('.lines .line')) === 4); t.is('meranie ostalo', (await t.store('speed')).date, s.date);
  await t.click('.btn:has-text("Vymazať meranie")'); t.is('vymazané', [await t.store('speed'), await t.count('.lines .line')], [null, 0]);
  // Šípkami sa dá zmerať aj zastaviť.
  await t.key('ArrowDown'); t.is('výber', await t.active(), 'Zmerať'); await t.key('Enter'); await t.until('beží', async () => (await t.text('.page')).includes('Meriam')); t.is('výber na Zastaviť', await t.active(), 'Zastaviť'); await t.key('Enter'); await t.wait(300); t.is('stojí', await t.active(), 'Zmerať');
}, { expected: /zakazane.*CORS/, before: async t => {
  await t.ctx.route(u => u.hostname.endsWith('.meranie.test'), r => {
    const u = new URL(r.request().url()), n = u.hostname.split('.')[0], name = n[0].toUpperCase() + n.slice(1), m = /tt(\d+)/.exec(u.pathname);
    // Bežný film: z pomalého zdroja veľké súbory, z rýchleho menší.
    const f = m && M.film(+m[1].slice(1), false), x = f && `${f.title.replaceAll(' ', '.')}.${f.release_date.slice(0, 4)}`;
    const films = { Rychly: [file(`${x}.1080p.CZ.mkv`, 4e9, 'cors/60'), file(`${x}.720p.CZ.mkv`, 2e9, 'cors/60')], Pomaly: [file(`${x}.1080p.CZ.WEB.mkv`, 9e9, 'cors/5'), file(`${x}.1080p.CZ.x264.mkv`, 3.9e9, 'cors/5')] };
    const name0 = decodeURIComponent(u.pathname), list = m?.[1] === '0133093' ? matrix[name] : films[name] ?? [];
    r.fulfill({ contentType: 'application/json', headers: { 'Access-Control-Allow-Origin': '*' }, body: JSON.stringify(name0 === '/manifest.json' ? manifest(name) : { streams: list.map(s => ({ ...s })) }) });
  });
  const list = Object.keys(matrix).map(n => ({ url: `https://${n.toLowerCase()}.meranie.test/manifest.json`, manifest: manifest(n) }));
  await t.p.addInitScript(l => { if (!localStorage['kino.rychle']) { localStorage['kino.rychle'] = '1'; localStorage['kino.addons'] = JSON.stringify(l); } }, list);
} });
