// Prechod obrazovkami kurzorom.
const { run, M } = require('./zaklad.js'), size = process.argv[2] ?? '1920x1080', tag = 'kurzor' + size.split('x')[0];
run(tag, size, async t => {
  const { p } = t;
  await t.until('prvý riadok', async () => (await t.count('.row:not([inert]) .card')) === 3);
  t.is('riadok', await t.text('.row h2'), 'Pokračovať v pozeraníostáva 1 h 7 min');
  await t.until('názov filmu', async () => (await t.text('.herotext .name')) === 'Stratený vlak');
  await t.until('slovenský názov na karte', async () => (await t.text('.row .card .label')) === 'Stratený vlak');
  await t.shot('1');
  await t.click('.pager button', 1); await t.wait(400);
  t.has('nové časti', await t.text('.row:not([inert]) h2'), 'Nové časti');
  await t.click('.pager button', 1); await t.until('objavovanie', async () => (await t.count('.row:not([inert]) .card')) >= 20);
  // Šípka na okraji posunie karty a na konci sa načíta ďalšia strana.
  await t.click('.row:not([inert]) .arrow.next'); await t.wait(700); await t.click('.row:not([inert]) .arrow.next');
  await t.until('ďalšia strana', async () => (await t.count('.row:not([inert]) .card')) >= 40);
  await t.down('Slovenské a české'); await t.down('Filmy podľa témy'); await t.down('Výbery'); await t.until('výbery', async () => (await t.text('.row:not([inert]) h2'))?.startsWith('Výbery') && (await t.count('.row:not([inert]) .card')) === 48);
  await t.click('.pager button', 1);
  await t.until('katalóg', async () => (await t.count('.row:not([inert]) .card')) === 25);
  await t.click('.pager button', 1); await t.until('Sosáč', async () => (await t.text('.row:not([inert]) h2')) === 'Nové filmy · Filmy' && (await t.count('.row:not([inert]) .card')) === 31);
  t.is('ďalej už nič', await p.locator('.pager button').nth(1).isDisabled());
  // Žáner a krok späť.
  await t.click('.genres .chip', 2); await t.until('žáner', async () => (await t.count('.listrow .poster')) >= 20);
  await t.click('.genres .chip', 5); await t.wait(300);
  await t.back(); t.is('späť zruší žáner', await t.count('.listrow .poster'), 0); t.is('stále Domov', await t.name(), 'home');
  t.has('riadok ostal', await t.text('.row:not([inert]) h2'), 'Nové filmy');
  await t.click('.topbar .chip', 1); await t.until('platforma', async () => (await t.count('.listrow .poster')) >= 20);
  await t.click('.genres .chip', 19); await t.until('prázdny zoznam', async () => (await t.text('.listrow .note') ?? '').includes('Nič sa nenašlo'));
  await t.click('.topbar .chip', 0); await t.click('.genres .chip', 0); await t.wait(200);
  t.is('zrušené ručne', [await t.count('.listrow .poster'), await p.evaluate(() => !!history.state.sub)], [0, false]);
  await t.click('.genres .chip', 2); await t.until('žáner znova', async () => (await t.count('.listrow .poster')) >= 20);
  // Detail.
  await t.click('.listrow .poster button', 2); await t.until('zdroj v detaile', async () => (await t.text('.sound') ?? '').includes('Slovenský dabing · Full HD · 6,2 GB'));
  t.is('názov', await t.text('.hero .name'), 'Tichý ostrov'); t.is('druhý názov', await t.text('.hero .second'), 'Quiet Island');
  t.has('údaje', await t.text('.hero .facts'), '1 h 58 min'); await t.shot('2');
  await t.click('.actions .btn', 2); t.is('do zoznamu', await t.text('.actions .btn:nth-child(3)'), 'V zozname');
  await t.click('.vert button', 1); await t.wait(700); await t.shot('3');
  await t.click('.part .poster button', 1); await t.wait(300); t.is('ďalší detail', [await t.name(), await t.screens()], ['detail', 3]);
  await t.back(); await t.back(); t.is('späť do žánru', [await t.name(), await t.count('.listrow .poster') >= 20], ['home', true]);
  await t.back();
  // Seriál.
  await t.click('.topbar .round', 0); await p.keyboard.type('nočný'); await t.until('hľadanie', async () => (await t.count('.grid .poster')) > 5);
  t.is('herci v hľadaní', await t.count('.human'), 1); await t.wait(300); await t.shot('4');
  await p.locator('.screen:not([inert]) .grid > div').filter({ hasText: /Posledný vlak/ }).nth(1).locator('button').first().click(); await t.until('časti', async () => (await t.count('.episode')) === 8);
  t.is('série', await t.count('.part .chip'), 3); await t.until('zdroj seriálu', async () => (await t.text('.sound') ?? '').includes('Slovenský'));
  await t.click('.part .chip', 2); await t.wait(200); t.is('neodvysielané', await t.count('.episode.waits'), 2); await t.shot('5');
  await p.locator('.episode.waits button').first().click(); t.has('otázka', await p.locator('.ask').innerText(), 'ešte nevyšla'); await p.locator('.ask .btn').first().click();
  await t.back(); t.is('hľadanie ostalo', await p.locator('.screen:not([inert]) input').inputValue(), 'nočný'); await p.locator('.screen:not([inert]) input').fill('');
  await t.until('naposledy hľadané', async () => (await t.text('.inline .chip')) === 'nočný'); await t.back();
  // Môj zoznam, návrhy, celý katalóg, nastavenia.
  await t.click('.topbar .round', 1); t.is('v zozname', await t.count('.grid .poster'), 1); await p.hover('.saved .poster'); await t.click('.tools button'); t.is('odstránené', await t.count('.grid .poster'), 0); await t.back();
  await t.click('.topbar .round', 2); await t.until('návrhy', async () => (await t.count('.shelf .poster')) > 10); await t.wait(400); await t.shot('6'); await t.back();
  await t.click('.topbar .round', 3); t.is('addony', await t.count('.lines .line'), 3); await t.shot('7'); await t.click('.chip:has-text("Malé")'); t.is('veľkosť', (await t.store('settings')).subtitles, 0);
  await p.locator('.screen:not([inert]) input[type=url]').fill('https://nic.test/manifest.json'); await t.click('.btn:has-text("Pridať addon")'); await t.until('zlá adresa', async () => (await t.text('.error')) === 'Addon neodpovedal. Skontrolujte adresu.'); M.log.length = 0; await t.back();
  for (let i = 0; i < 8 && !(await p.locator('.pager button').nth(1).isDisabled()); i++) { await t.click('.pager button', 1); await t.wait(150); }
  await t.until('Sosáč', async () => (await t.count('.row:not([inert]) .card')) === 31); await p.evaluate(() => { document.querySelector('.row:not([inert]) .track').scrollLeft = 1e5; }); await t.wait(400); await t.click('.row:not([inert]) .card >> nth=-1');
  await t.until('celý katalóg', async () => (await t.count('.grid .poster')) >= 100); await p.evaluate(() => { const s = document.querySelector('.screen:not([inert]) .scroll'); s.scrollTop = s.scrollHeight; }); await t.until('druhá strana', async () => (await t.count('.grid .poster')) >= 200);
  await t.click('.grid .poster button', 0); await t.until('titul zo Sosáča', async () => (await t.text('.sound') ?? '').includes('Slovenský'));
  await t.back(); await t.back(); t.is('na Domove', [await t.name(), await t.screens()], ['home', 1]);
  // Odstránenie z rozpozeraných.
  for (let i = 0; i < 12; i++) { if (await p.locator('.pager button').first().isDisabled()) break; await t.click('.pager button', 0); await t.wait(100); }
  await t.wait(400); await p.hover('.row:not([inert]) .card'); await t.click('.row:not([inert]) .tools button', 1); await t.until('odstránený', async () => (await t.count('.row:not([inert]) .card')) === 2);
});
