// Prehrávač kurzorom: spustenie, pokračovanie, titulky, náhradný zdroj, ďalšia časť, celá obrazovka.
const { run, M } = require('./zaklad.js');
const part = process.argv[2] ?? 'film';
const playing = t => t.until('hrá', () => t.video(() => { const v = document.querySelector('video'); return v && !v.paused && v.currentTime > 0 && v.readyState > 2; }), 12000);
const at = () => document.querySelector('video').currentTime;
const casti = {
  film: ['1920x1080', async t => {
    const { p } = t; await t.until('riadok', async () => (await t.count('.row:not([inert]) .card')) >= 1);
    await t.click('.row .card button'); await playing(t); t.is('pokračuje', await t.video(() => { const v = document.querySelector('video'); return v.currentTime > 39 && v.currentTime < 46; }));
    t.is('celá obrazovka', await p.evaluate(() => !!document.fullscreenElement)); t.has('zdroj', await t.text('.ptop'), 'SK · Full HD · 6,2 GB'); await p.mouse.move(700, 300); await t.wait(200); await t.shot('1');
    await t.wait(3800); t.is('skryté', await p.evaluate(() => document.querySelector('.player').classList.contains('idle')));
    await p.evaluate(() => document.querySelector('.player').click()); await t.wait(100); t.is('klik ukáže ponuku', await p.evaluate(() => !document.querySelector('.player').classList.contains('idle'))); t.is('nezastavil', await t.video(() => !document.querySelector('video').paused));
    const r = await p.locator('.seek').boundingBox(); await p.mouse.click(r.x + r.width / 2, r.y + r.height / 2); await t.wait(400); t.is('klik na pás', await t.video(() => Math.abs(document.querySelector('video').currentTime - 45) < 2));
    await t.click('.pmid button', 2); await t.click('.pmid button', 2); await t.wait(300); t.is('dvakrát +10', await t.video(() => Math.abs(document.querySelector('video').currentTime - 65) < 2.5));
    await t.click('.pbtns .btn:has-text("Od začiatku")'); await t.wait(400); t.is('od začiatku', await t.video(() => document.querySelector('video').currentTime < 2));
    await t.click('.pmid button', 1); t.is('pauza', await t.video(() => document.querySelector('video').paused)); await t.wait(4000); t.is('pri pauze ovládanie ostáva', await p.evaluate(() => !document.querySelector('.player').classList.contains('idle')));
    await t.click('.pbtns .btn:has-text("Iný zdroj")'); await t.wait(300); t.is('zdroje namiesto prehrávača', [await t.name(), await t.screens()], ['sources', 2]); t.is('okno', await p.evaluate(() => !!document.fullscreenElement), false);
    await t.click('.line', 1); await playing(t); t.has('druhý zdroj', await t.text('.ptop'), 'CZ · Full HD · 4,1 GB'); await t.wait(500); await t.back(); await t.back(); t.is('na Domove', await t.name(), 'home');
    const s = Object.values(await t.store('progress')).find(x => x.metaId === M.imdb(2)); t.is('zapamätaný zdroj', [s.source.addon, s.source.lang, Math.round(s.duration)], ['Webshare', 1, 90]);
    // Tlačidlo Späť v celej obrazovke prehliadač použije na jej zavretie.
    await p.reload(); await t.until('riadok', async () => (await t.count('.row .card')) >= 1); await t.click('.row .card'); await playing(t); t.is('celá', await p.evaluate(() => !!document.fullscreenElement)); await p.evaluate(() => document.exitFullscreen()); await t.wait(600); t.is('jeden krok späť', [await t.name(), await t.screens()], ['home', 1]);
  }],
  nahrada: ['1280x610', async t => {
    const { p } = t; M.state.broken = true; await t.until('riadok', async () => (await t.count('.row:not([inert]) .card')) >= 1);
    await t.click('.row .card button'); await playing(t); t.has('náhradný', await t.text('.ptop'), 'CZ · Full HD · 4,1 GB'); t.has('oznam', await p.locator('.toast').innerText(), 'Náhradný zdroj: CZ'); t.is('miesto ostalo', await t.video(() => document.querySelector('video').currentTime > 39)); await t.shot('1');
    // Výpadok uprostred: ten istý zdroj znova.
    await p.evaluate(() => { const v = document.querySelector('video'); v.playbackRate = 4; }); await t.wait(6000); await p.evaluate(() => { const v = document.querySelector('video'); window.pred = v.currentTime; v.playbackRate = 1; v.dispatchEvent(new Event('error')); }); await t.wait(200); t.has('pokračujem', await p.locator('.toast').innerText(), 'Spojenie vypadlo'); await playing(t); t.is('na tom istom mieste', await t.video(() => Math.abs(document.querySelector('video').currentTime - window.pred) < 3)); t.has('ten istý', await t.text('.ptop'), '4,1 GB');
    await t.back(); await t.click('.topbar .round', 0); await p.keyboard.type('vlak'); await t.until('výsledky', async () => (await t.count('.grid .poster')) > 5);
    // Film 7 nemá v addone nič okrem Sosáča; film 6 len anglický zvuk a DTS.
    await p.locator('.screen:not([inert]) .grid > div').filter({ hasText: 'Ľadový vlak' }).first().locator('button').first().click(); await t.until('anglický zdroj', async () => /zvuk|dabing/.test(await t.text('.sound') ?? '')); await t.click('.actions .btn', 1); await t.wait(400); t.is('DTS osobitne', (await p.locator('.screen:not([inert]) h2').allInnerTexts()).includes('Tieto projektor asi neprehrá')); await t.shot('2');
    await p.locator('.screen:not([inert]) .line').filter({ hasText: 'EN' }).first().click(); await playing(t); await t.until('titulky samy', async () => (await p.locator('.toast').innerText().catch(() => '')).includes('Titulky: slovenské'));
    await p.evaluate(() => { document.querySelector('video').currentTime = 1; }); await t.until('titulok', async () => (await p.locator('.subs').innerText()) === 'Prvý titulok\ndruhý riadok'); await t.wait(200); await t.shot('3');
    await p.evaluate(() => { document.querySelector('video').currentTime = 5; }); await t.until('diakritika', async () => (await p.locator('.subs').innerText()) === 'Žltý kôň, čučoriedky');
    await t.click('.pbtns .btn:has-text("Titulky")'); await t.until('ponuka titulkov', async () => (await p.locator('.panel .opt').count()) >= 9); await t.click('.panel .opt:has-text("Neskôr")'); t.has('posun', (await p.locator('.panel h3').allInnerTexts()).join(), '+0,5 s'); await t.click('.panel .opt:has-text("Vypnuté")'); await t.wait(200); t.is('vypnuté', await p.locator('.subs').innerText(), ''); await t.shot('4');
    await p.mouse.click(300, 250); t.is('klik vedľa zavrie panel', await p.locator('.panel').count(), 0);
  }],
  serial: ['1280x720', async t => {
    const { p } = t; await t.until('riadok', async () => (await t.count('.row:not([inert]) .card')) >= 1);
    await t.click('.row .card >> nth=1'); await playing(t); t.has('ďalšia časť z riadka', await t.text('.ptop'), 'S1E4'); await t.until('tlačidlo ďalšej', () => p.locator('.pbtns .btn:has-text("Ďalšia časť")').isVisible());
    await p.evaluate(() => { document.querySelector('video').currentTime = 55; }); await t.until('karta', async () => (await p.locator('.nextcard').count()) === 1); t.has('text', await p.locator('.nextcard').innerText(), 'Ďalšia časť S1E5'); await t.wait(300); await t.shot('1');
    await p.evaluate(() => { document.querySelector('video').currentTime = 89; }); await t.until('sama ďalšia', async () => (await t.text('.ptop'))?.includes('S1E5')); await playing(t); t.is('od začiatku', await t.video(() => document.querySelector('video').currentTime < 5)); t.is('jeden prehrávač', await t.screens(), 2); t.is('celá obrazovka ostala', await p.evaluate(() => !!document.fullscreenElement));
    const w = Object.values(await t.store('progress')).filter(x => x.metaId === M.imdb(5, true)).map(x => [x.episode, x.position]); t.is('dopozeraná', w.some(([e, s]) => e === 4 && Math.round(s) === 90));
    for (const n of [6, 7]) { await p.evaluate(() => { const v = document.querySelector('video'); v.currentTime = 89; }); await t.until('S1E' + n, async () => (await t.text('.ptop'))?.includes('S1E' + n)); await playing(t); }
    await p.evaluate(() => { document.querySelector('video').currentTime = 89; }); await t.until('Stále pozeráte?', async () => (await t.text('.pwait'))?.includes('Stále pozeráte?')); await t.shot('2'); await t.click('.pwait .btn', 0); await t.until('S1E8', async () => (await t.text('.ptop'))?.includes('S1E8')); await playing(t); await t.wait(300);
    // Posledná časť série: ďalej ide druhá séria, prvá odvysielaná.
    await t.until('S2E1 ponúknutá', () => p.locator('.pbtns .btn:has-text("Ďalšia časť")').isVisible()); await t.click('.pbtns .btn:has-text("Ďalšia časť")'); await t.until('S2E1', async () => (await t.text('.ptop'))?.includes('S2E1')); await playing(t);
    await t.back(); t.is('jeden krok na Domov', [await t.name(), await t.screens()], ['home', 1]); await t.wait(200); t.has('Domov ukazuje, kde sa pokračuje', await t.text('.row h2'), 'S1E8');
  }],
};
const film = { metaId: M.imdb(2), type: 'movie', name: 'Lost Train', videoId: M.imdb(2), position: 40, duration: 90, updated: Date.now() }, serial = { metaId: M.imdb(5, true), type: 'series', name: 'Second Train', videoId: M.imdb(5, true) + ':1:3', season: 1, episode: 3, position: 89, duration: 90, updated: Date.now() - 5, next: { videoId: M.imdb(5, true) + ':1:4', season: 1, episode: 4 } };
run('hrac-' + part, casti[part][0], casti[part][1], { progress: [film, serial] });
