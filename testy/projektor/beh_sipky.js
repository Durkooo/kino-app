// To isté šípkami na ovládači.
const { run, M } = require('./zaklad.js');
run('sipky', process.argv[2] ?? '1920x1080', async t => {
  const { p } = t;
  await t.until('prvý riadok', async () => (await t.count('.row:not([inert]) .card')) === 3); await t.wait(500);
  await t.key('ArrowDown'); t.is('prvé stlačenie ukáže výber', await t.active(), 'Lost Train');
  await t.key('ArrowRight', 'ArrowRight', 'ArrowRight'); t.is('tretia karta', await t.active(), 'Second Train');
  await t.key('ArrowUp'); t.is('na žánre', await t.active(), 'Všetky žánre'); await t.key('ArrowUp'); t.is('na platformy', await t.active(), 'Všetky');
  await t.key('ArrowRight', 'ArrowRight'); t.is('Disney', await t.active(), 'Disney+'); await t.key('ArrowDown'); t.has('späť na žánre', 'Animované Dobrodružné', await t.active());
  await t.key('ArrowDown'); t.is('karta z predtým', await t.active(), 'Second Train');
  await p.keyboard.down('Enter'); await t.wait(750); await p.keyboard.up('Enter'); await t.wait(150); t.is('podržanie', await p.locator('.ask .btn').allInnerTexts(), ['Otvoriť', 'Otvoriť detail', 'Odstrániť z rozpozeraných']); await t.key('Escape'); t.is('ostal Domov', await t.name(), 'home'); t.is('výber sa vrátil', await t.active(), 'Second Train');
  await t.key('ArrowDown'); await t.wait(300); t.has('nové časti', await t.text('.row:not([inert]) h2'), 'Nové časti');
  await t.key('ArrowDown'); await t.until('objavovanie', async () => (await t.count('.row:not([inert]) .card')) >= 20); await t.wait(200);
  t.is('na karte', await t.active(), 'Posledný vlak'); await t.key('ArrowUp'); t.has('poradie nad kartami', 'Filmy Seriály', await t.active());
  await t.go('ArrowRight', 'Najlepšie hodnotené'); await t.key('Enter'); await t.until('zmena poradia', async () => (await t.text('.row:not([inert]) .chip.on:nth-of-type(n+4)')) === 'Najlepšie hodnotené' || (await p.locator('.row:not([inert]) .chip.on').allInnerTexts()).includes('Najlepšie hodnotené'));
  await t.wait(300); t.is('výber ostal', await t.active(), 'Najlepšie hodnotené'); await t.key('ArrowDown'); await t.wait(300); await t.shot('1');
  for (let i = 0; i < 12; i++) await t.key('ArrowRight'); await t.wait(500);
  t.is('zvolená karta je na obrazovke', await p.evaluate(() => { const r = document.activeElement.getBoundingClientRect(); return r.left > 0 && r.right < innerWidth; }));
  t.is('výber vidno', await p.evaluate(() => getComputedStyle(document.activeElement.closest('.card')).boxShadow !== 'none')); await t.shot('2');
  await t.key('Enter'); await t.until('detail', async () => (await t.name()) === 'detail'); await t.until('zdroj', async () => (await t.text('.sound') ?? '').includes('Slovenský')); await t.wait(200);
  t.is('na Prehrať', await t.active(), 'Prehrať'); await t.key('ArrowRight', 'ArrowRight', 'Enter'); await t.wait(150); t.is('uložené', await t.active(), 'V zozname');
  await t.key('ArrowDown'); await t.wait(400); t.is('na podobných', await p.evaluate(() => !!document.activeElement.closest('.part'))); await t.shot('3');
  await t.key('ArrowDown'); await t.wait(400); await t.key('ArrowUp', 'ArrowUp'); await t.wait(500); t.is('hore je celý obrázok', await p.evaluate(() => document.querySelector('.detail:not([inert]) .scroll').scrollTop), 0);
  await t.key('Escape'); await t.wait(300); t.is('Späť', await t.name(), 'home'); t.is('výber na tej istej karte', await p.evaluate(() => !!document.activeElement.closest('.row:not([inert]) .card')));
  // Nastavenia: všetko dosiahnuteľné.
  await t.key('ArrowUp', 'ArrowUp', 'ArrowUp', 'ArrowUp', 'ArrowUp', 'ArrowUp'); for (let i = 0; i < 12; i++) await t.key('ArrowRight'); t.has('ikony hore', 'Celá obrazovka Nastavenia', await t.active());
  await t.go('ArrowLeft', 'Nastavenia'); await t.key('Enter'); await t.wait(300); t.is('nastavenia', [await t.name(), await t.active()], ['settings', 'Preniesť z iPhonu']);
  const seen = new Set(); for (let i = 0; i < 14; i++) { seen.add(await t.active()); await t.key('ArrowDown'); } await t.wait(400); t.has('až dole', [...seen].join('|'), 'Vymazať všetko'); t.is('titulky', ['Malé', 'Stredné', 'Veľké', 'Veľmi veľké'].some(x => seen.has(x))); await t.shot('4');
  await t.key('Enter'); await t.wait(200); t.is('otázka má výber', await t.active(), 'Nechať'); await t.key('Escape'); await t.wait(100); t.is('zavretá otázka', [await p.locator('.ask').count(), await t.name()], [0, 'settings']);
  await t.key('Escape'); await t.wait(200);
  // Zoznam zdrojov a prehrávač.
  for (let i = 0; i < 9 && !(await p.evaluate(() => !!document.activeElement.closest('.row')?.querySelector('.chip') && !!document.activeElement.closest('.card'))); i++) { await t.key('ArrowDown'); await t.wait(150); }
  await t.key('Enter'); await t.until('detail znova', async () => (await t.name()) === 'detail' && /Prehrať|Pokrač/.test(await t.active())); await t.shot('d'); await t.key('ArrowRight', 'Enter'); await t.until('zdroje', async () => (await t.name()) === 'sources' && (await t.count('.line')) >= 4); await t.wait(200);
  t.has('na prvom zdroji', await t.active(), 'SK'); await t.key('ArrowDown', 'Enter'); await t.until('hrá', () => t.video(() => document.querySelector('video')?.currentTime > 0.3));
  await t.wait(3800); t.is('ovládanie zmizlo', await p.evaluate(() => document.querySelector('.player').classList.contains('idle')));
  await t.key('ArrowRight', 'ArrowRight'); await t.wait(300); t.is('posun o 20 s', await t.video(() => document.querySelector('video').currentTime > 20)); await t.wait(3800); t.is('po posune ovládanie zmizlo', await p.evaluate(() => document.querySelector('.player').classList.contains('idle')));
  await t.key('Enter'); t.is('ponuka', [await p.evaluate(() => document.querySelector('.player').classList.contains('idle')), await t.active()], [false, 'Pozastaviť']); await t.key('Enter'); t.is('pauza', await t.video(() => document.querySelector('video').paused)); await t.shot('5');
  await t.key('ArrowDown', 'ArrowDown'); t.is('dolné tlačidlá', await p.evaluate(() => !!document.activeElement.closest('.pbtns'))); await t.go('ArrowLeft', 'Od začiatku'); await t.go('ArrowRight', 'Titulky'); await t.key('Enter'); await t.until('titulky', async () => (await p.locator('.panel .opt').count()) >= 8); await t.wait(200);
  await t.key('ArrowDown', 'ArrowDown', 'Enter'); await t.until('zapnuté', async () => (await p.locator('.panel h3').allInnerTexts()).some(x => /Posun/.test(x))); await t.shot('6');
  await t.tvBack(); t.is('zavrel sa len panel', [await p.locator('.panel').count(), await t.name()], [0, 'player']); await t.tvBack(); t.is('späť na zdroje', await t.name(), 'sources');
});
