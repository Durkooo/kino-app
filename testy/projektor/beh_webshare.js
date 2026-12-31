// Webshare zabudovaný v Kine: účet v Nastaveniach, zdvojené súbory, údaje zo samotného videa, odkaz pri prehrávaní, chyby účtu a súboru.
const { run, M } = require('./zaklad.js'), part = process.argv[2] ?? 'hrac';
const playing = t => t.until('hrá', () => t.video(() => { const v = document.querySelector('video'); return v && !v.paused && v.currentTime > 0 && v.readyState > 2; }), 12000);
const signedIn = { before: async t => { await t.p.addInitScript(k => { if (!localStorage['kino.ucet']) { localStorage['kino.ucet'] = '1'; localStorage['kino.webshare'] = JSON.stringify({ login: 'skuska', key: k }); } }, M.KEY); } };
const toSources = async (t, what = 'Stratený vlak') => { await t.click('.topbar .round', 0); await t.p.keyboard.type('vlak'); await t.until('výsledky', async () => (await t.count('.grid .poster')) > 5); await t.p.locator('.screen:not([inert]) .grid > div').filter({ hasText: what }).first().locator('button').first().click(); await t.until('zdroj', async () => /dabing|zvuk|zdroj/.test(await t.text('.sound') ?? '')); await t.click('.actions .btn:has-text("Zdroje")'); await t.until('hotovo', async () => (await t.count('.btn:has-text("Hľadať znova")')) === 1, 9000); };
const lines = async (t, i = 0) => (await t.p.locator('.screen:not([inert]) .lines').nth(i).locator('.line').allInnerTexts()).map(x => x.replaceAll('\n', ' | '));
const start = t => t.until('riadok', async () => (await t.count('.row:not([inert]) .card')) >= 1);
const asked = f => M.wsLog.filter(x => x.startsWith(f));
const casti = {
  hrac: async t => {
    const { p } = t; await start(t); await toSources(t); const l = await lines(t); await t.shot('1');
    t.is('zoznam', l.map(x => x.split(' | ')).map(x => [x[0], x[1], x.at(-1)]), [['SK', 'Full HD · 6,2 GB', 'Webshare'], ['SK', 'Full HD · 3,3 GB', 'Webshare'], ['CZ', 'Full HD · 4,1 GB', 'Webshare'], ['CZ', 'Full HD', 'SosacTV2'], ['EN', 'HD · 2,0 GB', 'Webshare']]);
    const all = await t.text('.page'); t.has('DTS podľa videa osobitne', all, 'Tieto projektor asi neprehrá'); const no = (await lines(t, 1)).join(); t.has('DTS', no, '8,0 GB'); t.has('AVI', no, '1,5 GB'); t.is('krátky súbor ani zamknutý sa neukážu', [all.includes('2,2 GB'), all.includes('3,0 GB')], [false, false]);
    t.is('jedno prihlásenie', asked('login').length, 1); t.is('odkaz sa pýta až pri prehrávaní', asked('file_link').length, 0);
    // Relácia prestala platiť: server dá pomalý odkaz, Kino sa prihlási znova a pomalý nepustí.
    M.ws.from = 2; await t.wait(5000); await p.locator('.screen:not([inert]) .line').filter({ hasText: '3,3 GB' }).click(); await playing(t); t.has('zdroj', await t.text('.ptop'), 'SK · Full HD · 3,3 GB'); t.is('nové prihlásenie a dva odkazy', [asked('login').length, asked('file_link').length], [2, 2]); t.has('video', await t.video(() => document.querySelector('video').src), '/skuska/film.mkv?a=1&b=2'); await t.wait(500); await t.shot('2');
    // Výpadok uprostred: nový odkaz na ten istý súbor.
    await p.evaluate(() => { document.querySelector('video').playbackRate = 4; }); await t.wait(6200); const n = asked('file_link').length; await p.evaluate(() => { const v = document.querySelector('video'); v.playbackRate = 1; v.dispatchEvent(new Event('error')); }); await t.wait(200); await playing(t); t.is('nový odkaz', asked('file_link').length, n + 1); t.has('ten istý', await t.text('.ptop'), '3,3 GB');
    await t.back(); await t.wait(300); const s = Object.values(await t.store('progress')).find(x => x.metaId === M.imdb(2)); t.is('zapamätaný zdroj', [s.source.addon, s.source.lang], ['Webshare', 0]);
    t.is('v histórii nie je adresa videa ani relácia', await p.evaluate(() => /skuska\/film|"T\d"/.test(JSON.stringify(localStorage))), false);
  },
  chyby: async t => {
    const { p } = t; await start(t);
    // Zmazaný súbor: dôvod a hneď náhradný.
    M.ws.gone.add('f2x1'); await toSources(t); await p.locator('.screen:not([inert]) .line').filter({ hasText: '3,3 GB' }).click(); await t.until('dôvod', async () => (await p.locator('.toast').innerText()).includes('Webshare: súbor už na serveri nie je. Náhradný zdroj: SK')); await playing(t); t.has('náhradný', await t.text('.ptop'), '6,2 GB'); await t.back();
    // VIP medzitým skončilo: ďalšie súbory z Webshare sa už neskúšajú, addon áno.
    M.ws.vip = 0; M.ws.days = 0; M.ws.gone.clear(); await p.evaluate(() => { const d = Date.now; Date.now = () => d() + 3700_000; }); await p.locator('.screen:not([inert]) .line').filter({ hasText: '4,1 GB' }).click(); await t.until('bez VIP', async () => (await p.locator('.toast').innerText()).includes('nemá VIP')); await playing(t); t.is('jeden pokus', asked('file_link').length, 1); await t.back();
    await t.click('.btn:has-text("Hľadať znova")'); await t.until('hotovo', async () => (await t.count('.btn:has-text("Hľadať znova")')) === 1, 9000); t.has('poznámka', await t.text('.page'), 'Webshare: účet nemá VIP'); t.is('addon ostal', (await lines(t)).length >= 3);
    await t.back(); await t.back(); await t.back();
    await t.click('.topbar .round', 3); await t.until('stav bez VIP', async () => (await t.text('.page')).includes('Účet nemá VIP')); await t.shot('1');
    // Zmenené heslo.
    M.ws.refused = true; await t.back(); await t.click('.topbar .round', 3); await t.until('zmenené heslo', async () => (await t.text('.page')).includes('Prihlásenie už neplatí, preneste ho z iPhonu znova.'));
    M.ws.refused = false; M.ws.vip = 1; M.ws.days = 3; await t.back(); await t.click('.topbar .round', 3); await t.until('VIP', async () => (await t.text('.page')).includes('VIP ešte 3 dni')); await p.locator('h2:has-text("Webshare")').scrollIntoViewIfNeeded(); await t.shot('2');
    await p.locator('.screen:not([inert]) .line').filter({ hasText: 'skuska' }).locator('.btn').click(); await p.locator('.ask .btn').first().click(); await t.until('odhlásené', async () => (await t.text('.page')).includes('Prihláste sa v Kine na iPhone')); t.is('účet zmizol', await t.store('webshare'), null);
    M.wsLog.length = 0; await t.back(); await toSources(t, 'Druhý vlak'); t.is('odhlásený sa nehľadá', M.wsLog.length, 0);
  },
  sam: async t => {
    // Bez jediného addonu so zdrojmi: hľadanie, časť seriálu, výpadok a meranie rýchlosti.
    const { p } = t; await p.evaluate(() => { localStorage['kino.addons'] = JSON.stringify(JSON.parse(localStorage['kino.addons']).filter(a => a.manifest.id.includes('cinemeta'))); localStorage['kino.progress'] = '{}'; }); await p.reload(); await t.until('Domov', async () => (await t.name()) === 'home');
    await toSources(t); t.is('zoznam', (await lines(t)).map(x => x.split(' | ')[0]), ['SK', 'CZ']); await t.back(); await t.back(); await t.back();
    M.ws.down = true; await toSources(t, 'Druhý vlak'); t.has('výpadok', await t.text('.page'), 'Webshare: neodpovedal pri hľadaní'); M.ws.down = false; await t.click('.btn:has-text("Hľadať znova")'); await t.until('po výpadku', async () => (await t.count('.lines .line')) >= 2, 9000); await t.back(); await t.back(); await t.back();
    await t.click('.topbar .round', 3); await t.click('.btn:has-text("Zmerať rýchlosť")'); await t.click('.btn:has-text("Zmerať")'); await t.until('zmerané', async () => (await t.count('.btn:has-text("Zmerať znova")')) === 1, 25000); t.is('rýchlosť Webshare', (await t.store('speed'))?.sources.Webshare > 1e6); await t.shot('1');
  },
};
run('webshare-' + part, '1280x720', casti[part], { ...signedIn, expected: /ERR_FAILED|CORS|webshare\.cz/, progress: undefined });
