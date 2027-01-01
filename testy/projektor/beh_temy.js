// Filmy podľa témy, slovenské a české filmy, od koľkých rokov a hodnotenie z IMDb.
const { run, M } = require('./zaklad.js');
const part = process.argv[2] ?? 'kurzor';
const SIGN = '.row:not([inert])';
const casti = {
  kurzor: ['1920x1080', async t => {
    const { p } = t, title = () => t.text(SIGN + ' h2'), down = () => t.click('.pager button', 1), facts = () => t.text('.herotext .facts');
    await t.until('riadok', async () => (await t.count(SIGN + ' .card')) >= 1);
    // Rozpozeraný film (2): TMDB, IMDb aj vek.
    await t.until('hodnotenie z IMDb', async () => (await facts())?.includes('IMDb')); const line = (await facts()).replace(/\s+/g, ' '); t.has('obe hodnotenia', line, 'IMDb 7,4'); t.has('pre všetkých', line, 'pre všetkých'); t.is('hviezda', await t.count('.herotext .facts svg'), 1); await t.wait(500); await t.shot('1');
    const n = M.ratings.length; t.is('pýta sa raz', new Set(M.ratings).size, n);
    while ((await t.count(SIGN + ' .chip:has-text("Stihnem do…")')) === 0) { await down(); await t.wait(350); } await down(); await t.until('slovenské', async () => (await title()) === 'Slovenské a české filmy' && (await t.count(SIGN + ' .card')) >= 15);
    t.is('otázka', M.asked[0], '1 popularity.desc - sk|cs - 99 3 60'); t.is('tlačidlá', await p.locator('.screen:not([inert]) ' + SIGN + ' .chip').allInnerTexts(), ['Populárne', 'Najlepšie hodnotené', 'Najnovšie', 'Celý zoznam']); t.is('zvolené', await t.text(SIGN + ' .chip.on'), 'Populárne');
    await t.until('obrázok k filmu', async () => (await t.text('.herotext .name')) === M.film(251).title); await t.wait(600); await t.shot('2');
    await t.click(SIGN + ' .chip', 2); await t.until('najnovšie', async () => M.asked.at(-1).startsWith('1 primary_release_date.desc - sk|cs - 99 1 60')); await t.until('iný film', async () => (await t.text('.herotext .name')) === M.film(254).title); t.is('zvolené najnovšie', await t.text(SIGN + ' .chip.on'), 'Najnovšie'); t.is('pamätá si', await t.store('localSort'), 'newest'); t.is('riadok je jeden', await t.count(SIGN + ' .shelf'), 1);
    await t.click(SIGN + ' .card button'); await t.until('detail', async () => (await t.name()) === 'detail'); await t.until('údaje v detaile', async () => { const x = (await t.text('.hero .facts'))?.replace(/\s+/g, ' '); return x?.includes('IMDb 7,4') && /12\+|pre všetkých/.test(x); }); await t.wait(400); await t.shot('3'); await t.back();
    // Celý zoznam.
    await t.click(SIGN + ' .chip', 3); await t.until('celý zoznam', async () => (await t.name()) === 'topic' && (await t.count('.grid .poster')) >= 20); t.is('nadpis', await t.text('h1'), 'Slovenské a české filmy'); t.is('rovnaké poradie', await p.locator('.screen:not([inert]) .chip.on').allInnerTexts(), ['Najnovšie']); await t.wait(300); await t.shot('4');
    M.asked.length = 0; await t.click('.chip:has-text("Najprv slovenské")'); await t.until('slovenské a potom české', async () => M.asked.some(x => x.includes(' sk - ')) && M.asked.some(x => x.includes(' cs - ')) && (await t.count('.grid .poster')) >= 20); t.is('prvý je slovenský', await t.text('.grid .under b'), M.film(321).title); t.is('obe zvolené', await p.locator('.screen:not([inert]) .chip.on').allInnerTexts(), ['Najnovšie', 'Najprv slovenské']);
    await p.evaluate(() => { const s = document.querySelector('.screen:not([inert]) .scroll'); s.scrollTop = s.scrollHeight; }); await t.until('pribúdajú', async () => (await t.count('.grid .poster')) >= 40); const names = await p.locator('.screen:not([inert]) .grid .card button').evaluateAll(l => l.map(b => b.querySelector('img')?.src)); t.is('nič dvakrát', new Set(names).size, names.length);
    await t.click('.chip:has-text("Populárne")'); await t.until('iné poradie', async () => (await t.store('localSort')) === 'popular'); await t.back(); await t.until('riadok na Domove má rovnaké', async () => (await t.text(SIGN + ' .chip.on')) === 'Populárne');
    // Témy.
    await down(); await t.until('témy', async () => (await title())?.startsWith('Filmy podľa témy') && (await t.count(SIGN + ' .card')) === 24); await t.until('text témy', async () => (await t.text('.herotext .name')) === 'Lúpeže'); t.has('opis', await t.text('.herotext .about'), 'Dokonalý plán'); t.is('karta nehovorí o filme', (await facts()).includes('IMDb'), false); await t.wait(600); await t.shot('5');
    const c = p.locator('.screen:not([inert]) ' + SIGN + ' .card').filter({ hasText: 'Katastrofy' }); await c.scrollIntoViewIfNeeded(); await c.hover(); await t.until('Katastrofy', async () => (await t.text('.herotext .name')) === 'Katastrofy'); M.asked.length = 0; await c.locator('button').click(); await t.until('filmy', async () => (await t.name()) === 'topic' && (await t.count('.grid .poster')) >= 20);
    t.is('otázka na tému', M.asked[0], '1 popularity.desc 5096|189411 - 28|12|53|18 35 50 -'); t.is('len tri tlačidlá', await p.locator('.screen:not([inert]) .chip').allInnerTexts(), ['Populárne', 'Najlepšie hodnotené', 'Najnovšie']); await t.wait(300); await t.shot('6');
    await t.click('.chip:has-text("Najlepšie")'); await t.until('najlepšie', async () => M.asked.at(-1).includes('vote_average.desc 5096|189411 - 28|12|53|18 35 300')); t.is('poradie slovenských sa nezmenilo', await t.store('localSort'), 'popular'); await t.back();
    // Bez odpovede.
    M.state.noTopics = true; const d = p.locator('.screen:not([inert]) ' + SIGN + ' .card').filter({ hasText: 'Piráti' }); await d.scrollIntoViewIfNeeded(); await d.locator('button').click(); await t.until('chyba', async () => (await t.text('.page'))?.includes('Nepodarilo sa načítať')); M.state.noTopics = false; await t.click('.btn:has-text("Skúsiť znova")'); await t.until('znova', async () => (await t.count('.grid .poster')) >= 20); await t.back(); t.is('späť na Domove', await t.name(), 'home');
  }],
  sipky: ['1280x720', async t => {
    const { p } = t; await t.until('riadok', async () => (await t.count(SIGN + ' .card')) >= 1); await t.key('ArrowDown'); for (let i = 0; i < 6 && (await t.text(SIGN + ' h2')) !== 'Slovenské a české filmy'; i++) { await t.key('ArrowDown'); await t.wait(450); }
    await t.until('na karte', () => p.evaluate(() => !!document.activeElement.closest('.card'))); await t.key('ArrowUp'); t.is('hore sú tlačidlá', await p.evaluate(() => document.activeElement.className.includes('chip'))); await t.go('ArrowRight', 'Najnovšie'); await t.key('Enter'); await t.wait(400); t.is('výber ostal na tlačidle', await t.active(), 'Najnovšie'); await t.key('ArrowDown'); t.is('a dole na filmy', await p.evaluate(() => !!document.activeElement.closest('.card'))); await t.wait(300); await t.shot('1');
    await t.key('ArrowDown'); await t.wait(500); t.is('ďalší riadok sú témy', (await t.text(SIGN + ' h2'))?.startsWith('Filmy podľa témy')); await t.key('ArrowRight'); const name = await t.active(); await t.key('Enter'); await t.until('téma', async () => (await t.name()) === 'topic' && (await t.count('.grid .poster')) >= 20); t.is('nadpis', await t.text('h1'), name); await t.wait(200);
    for (let i = 0; i < 4 && !(await p.evaluate(() => !!document.activeElement.closest('.grid'))); i++) await t.key('ArrowDown'); t.is('na filmoch', await p.evaluate(() => !!document.activeElement.closest('.grid'))); await t.shot('2'); await t.key('ArrowUp'); await t.go('ArrowRight', 'Najlepšie hodnotené'); await t.key('Enter'); await t.wait(400); t.is('ostal na tlačidle', await t.active(), 'Najlepšie hodnotené'); await t.tvBack(); t.is('späť na karte', await t.active(), name);
  }],
};
const [size, f] = casti[part];
run('temy-' + part, size, f, { expected: /503/ });
