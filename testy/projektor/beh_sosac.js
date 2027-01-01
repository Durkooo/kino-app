// Sosáč zabudovaný v Kine: zdvojené zdroje, odkaz pri prehrávaní, titulky od videa, chyby účtu, zoznamy bez addonu, seriál, rýchlosť.
const { run, M } = require('./zaklad.js'), part = process.argv[2] ?? 'hrac';
const playing = t => t.until('hrá', () => t.video(() => { const v = document.querySelector('video'); return v && !v.paused && v.currentTime > 0 && v.readyState > 2; }), 12000);
const signedIn = { before: async t => { await t.p.addInitScript(k => { if (!localStorage['kino.ucet']) { localStorage['kino.ucet'] = '1'; localStorage['kino.sosac'] = JSON.stringify({ login: 'skuska2', key: k }); } }, M.SOKEY); } };
const sourcesOf = async t => { await t.until('zdroj', async () => /dabing|zvuk|zdroj/.test(await t.text('.sound') ?? '')); await t.click('.actions .btn:has-text("Zdroje")'); await t.until('hotovo', async () => (await t.count('.btn:has-text("Hľadať znova")')) === 1, 9000); };
const find = async (t, what) => { await t.click('.topbar .round', 0); await t.p.keyboard.type('vlak'); await t.until('výsledky', async () => (await t.count('.grid .poster')) > 5); await t.p.locator('.screen:not([inert]) .grid > div').filter({ hasText: what }).first().locator('button').first().click(); };
const toSources = async (t, what = 'Stratený vlak') => { await find(t, what); await sourcesOf(t); };
const lines = async (t, i = 0) => (await t.p.locator('.screen:not([inert]) .lines').nth(i).locator('.line').allInnerTexts()).map(x => x.replaceAll('\n', ' | '));
const line = (t, what) => t.p.locator('.screen:not([inert]) .line').filter({ hasText: what });
const start = t => t.until('riadok', async () => (await t.count('.row:not([inert]) .card')) >= 1);
const asked = f => M.soLog.filter(x => x.startsWith(f)), clean = () => { M.soLog.length = 0; };
const casti = {
  hrac: async t => {
    const { p } = t; M.state.sosacTitle = 'CZ - FHD'; await start(t); await toSources(t); const l = (await lines(t)).map(x => x.split(' | ')).map(x => [x[0], x[1], x.at(-1)]); await t.shot('1');
    t.is('zdroj aj z addonu je v zozname raz', l, [['SK', 'Full HD · 6,2 GB', 'Webshare'], ['CZ', 'Full HD · 4,1 GB', 'Webshare'], ['CZ', 'Full HD', 'Sosáč'], ['CZ', 'HD', 'Sosáč'], ['EN', 'HD · 2,0 GB', 'Webshare'], ['EN', 'HD · titulky CZ', 'Sosáč']]);
    t.is('hľadá sa anonymne, prihlási raz', [asked('get-video-links'), asked('check-user')], [['get-video-links film2 1 bez mena'], ['check-user skuska2']]); t.is('film sa nepýta dvakrát', asked('movies/2').length, 0);
    clean(); await line(t, 'Sosáč').first().click(); await playing(t); t.has('zdroj', await t.text('.ptop'), 'CZ · Full HD · Sosáč'); t.is('odkaz až pri prehrávaní', M.soLog, ['get-video-links film2 1 skuska2', 'adresa film2/CZ/FHD 1']); t.has('video', await t.video(() => document.querySelector('video').src), '/skuska/film.mp4?a=1&b=2'); await t.wait(400); await t.shot('2');
    // Výpadok uprostred: nový odkaz na to isté video, tentoraz z druhej skupiny serverov.
    await p.evaluate(() => { document.querySelector('video').playbackRate = 4; }); await t.wait(6200); clean(); M.so.gone.add('1'); await p.evaluate(() => { const v = document.querySelector('video'); v.playbackRate = 1; v.dispatchEvent(new Event('error')); }); await t.wait(200); await playing(t); t.is('nový odkaz', asked('adresa'), ['adresa film2/CZ/FHD 1', 'adresa film2/CZ/FHD 2']); M.so.gone.clear();
    await t.back(); await t.wait(300); const s = Object.values(await t.store('progress')).find(x => x.metaId === M.imdb(2)); t.is('zapamätaný zdroj', [s.source.addon, s.source.lang, s.source.label], ['Sosáč', 1, 'CZ - FHD']);
    // Anglický zvuk: slovenské titulky z internetu idú samy, medzi českými sú prvé tie od videa.
    await line(t, 'Sosáč').last().click(); await playing(t); await t.until('titulky', async () => (await p.locator('.toast').innerText()).includes('slovenské')); await p.mouse.move(300, 300); await t.click('.pbtns .btn:has-text("Titulky")'); await t.until('ponuka', async () => (await p.locator('.panel .opt').count()) > 4); await p.locator('.panel .opt').filter({ hasText: 'České 1' }).click(); await t.until('titulok od videa', async () => (await p.locator('.subs').innerText()).includes('Titulok od videa')); t.is('vybrané', (await p.locator('.panel .opt').filter({ has: p.locator('svg') }).allInnerTexts()).map(x => x.trim()), ['České 1']); await t.shot('3'); await t.back(); await t.back();
    t.is('v zariadení nie je adresa videa', await p.evaluate(() => /skuska\/film\.mp4|pass=|:::/.test(JSON.stringify({ ...localStorage, 'kino.addons': '' }))), false);
  },
  chyby: async t => {
    const { p } = t; await start(t); await toSources(t);
    // Video nie je ani na jednej skupine serverov: dôvod a náhradný zdroj.
    M.so.gone.add('1').add('2'); await line(t, 'Sosáč').filter({ hasText: 'Full HD' }).click(); await t.until('dôvod', async () => (await p.locator('.toast').innerText()).includes('Sosáč: video tam teraz nie je. Náhradný zdroj: CZ')); await playing(t); await t.back(); M.so.gone.clear();
    // Premium medzitým skončilo.
    M.so.level = 1; clean(); await p.evaluate(() => { const d = Date.now; Date.now = () => d() + 3700_000; }); await line(t, 'Sosáč').filter({ hasText: 'Full HD' }).click(); await t.until('bez premium', async () => (await p.locator('.toast').innerText()).includes('nemá premium')); await playing(t); t.is('video sa nepýta', asked('adresa').length, 0); await t.back();
    await t.click('.btn:has-text("Hľadať znova")'); await t.until('hotovo', async () => (await t.count('.btn:has-text("Hľadať znova")')) === 1, 9000); t.has('poznámka', await t.text('.page'), 'Sosáč: účet na Streamuj.tv nemá premium'); t.is('ostatné zdroje ostali', (await lines(t)).length >= 3);
    await t.back(); await t.back(); await t.back(); await t.click('.topbar .round', 3); await t.until('stav bez premium', async () => (await t.text('.page')).includes('Účet na Streamuj.tv nemá premium')); await p.locator('h2:has-text("Sosáč")').scrollIntoViewIfNeeded(); await t.shot('1');
    M.so.refused = true; await t.back(); await t.click('.topbar .round', 3); await t.until('zmenené heslo', async () => (await t.text('.page')).includes('Prihlásenie už neplatí, preneste ho z iPhonu znova.'));
    M.so.refused = false; M.so.level = 2; M.so.days = 3; await t.back(); await t.click('.topbar .round', 3); await t.until('premium', async () => (await t.text('.page')).includes('Premium ešte 3 dni')); await p.locator('h2:has-text("Sosáč")').scrollIntoViewIfNeeded(); await t.shot('2');
    await line(t, 'skuska2').locator('.btn').click(); await p.locator('.ask .btn').first().click(); await t.until('odhlásené', async () => (await t.text('.page')).includes('(Nastavenia → Sosáč)')); t.is('účet zmizol', await t.store('sosac'), null);
    clean(); await t.back(); await toSources(t, 'Druhý vlak'); t.is('odhlásený sa nehľadá', M.soLog.length, 0);
  },
  sam: async t => {
    // Bez jediného addonu, aj bez Cinemety: zoznamy na Domove, film zo zoznamu, časť seriálu, výpadok, história po addone, meranie.
    const { p } = t; await start(t); t.is('s addonom sa zoznamy nezdvoja', await p.evaluate(() => document.body.innerText.includes('Sosáč: ')), false);
    await p.evaluate(() => { localStorage['kino.addons'] = '[]'; localStorage['kino.progress'] = '{}'; localStorage['kino.list'] = JSON.stringify([{ id: 'sosac2_250:movies', type: 'movie', name: 'Po addone - CZ - (1950)', added: 1 }]); }); await p.reload(); await t.until('Domov', async () => (await t.name()) === 'home');
    for (let i = 0; i < 25 && !await p.getByText('Sosáč: nové s dabingom').count(); i++) { await p.mouse.move(600, 400); await p.mouse.wheel(0, 700); await t.wait(150); }
    for (let i = 0; i < 4 && !(await t.text('.row:not([inert])') ?? '').includes('nové s dabingom'); i++) { await p.mouse.wheel(0, 700); await t.wait(700); } await t.until('zoznam', async () => (await t.text('.row:not([inert])') ?? '').includes('Posledný vlak')); await t.wait(300); t.is('zoznam Cinemety', await p.getByText('Populárne · Filmy').count(), 1); t.is('pýta sa zoznam', asked('movies/lists/news-with-dubbing').length >= 1); await t.shot('1');
    await p.evaluate(() => scrollTo(0, 0)); await p.reload(); await t.until('Domov', async () => (await t.name()) === 'home'); await toSources(t); t.is('zdroje len zo Sosáča', (await lines(t)).map(x => x.split(' | ')).map(x => [x[0], x.at(-1)]), [['CZ', 'Sosáč'], ['CZ', 'Sosáč'], ['EN', 'Sosáč']]); await t.back(); await t.back(); await t.back();
    clean(); await t.p.evaluate(() => { location.hash = ''; }); await t.click('.topbar .round', 0); await p.keyboard.type('vlak'); await t.until('výsledky', async () => (await t.count('.grid .poster')) > 5); await p.locator('.screen:not([inert]) .grid > div').filter({ hasText: 'Posledný vlak' }).nth(1).locator('button').first().click(); await t.until('časti', async () => (await t.count('.episode')) >= 8); await sourcesOf(t); t.is('časť seriálu', [(await lines(t)).length, asked('serials/simple-search').length, asked('get-video-links').at(-1)?.startsWith('get-video-links cast')], [3, 2, true]); await t.back(); await t.back(); await t.back();
    M.so.down = true; await toSources(t, 'Druhý vlak'); t.has('výpadok', await t.text('.page'), 'Sosáč: neodpovedal pri hľadaní'); M.so.down = false; await t.click('.btn:has-text("Hľadať znova")'); await t.until('po výpadku', async () => (await t.count('.lines .line')) >= 2, 9000); await t.back(); await t.back(); await t.back();
    await t.click('.topbar .round', 3); t.has('nastavenia', await t.text('.page'), 'Cinemeta (zoznamy a časti seriálov) a titulky sú zabudované'); await t.click('.btn:has-text("Zmerať rýchlosť")'); await t.click('.btn:has-text("Zmerať")'); await t.until('zmerané', async () => (await t.count('.btn:has-text("Zmerať znova")')) === 1, 25000); await t.shot('2');
    // Bez addonov aj bez TMDB kľúča, len s účtom: Domov ukáže zoznamy, nie úvodnú obrazovku.
    await t.back(); await t.back(); await p.evaluate(() => { localStorage['kino.tmdb'] = '""'; }); await p.reload(); await t.until('Domov bez kľúča', async () => (await t.name()) === 'home' && await p.getByText('Populárne · Filmy').count() === 1); t.is('bez úvodnej obrazovky', await p.getByText('Začnite prenosom z iPhonu').count(), 0); await t.wait(500); await t.shot('3');
  },
};
run('sosac-' + part, '1280x720', casti[part], { ...signedIn, expected: /ERR_FAILED|CORS|kodi-api|streamuj/, progress: undefined });
