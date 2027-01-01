// Hľadanie, Môj zoznam, návrhy, ľudia, celé katalógy, nastavenia a prenos z iPhonu.
import { h, btn, round, icon, shelf, scroller, posterCard, personCard, define, go, back, spinner, toast, ask, once, home, isApp, field, write, focus, pace, stalls, feeder, shelfOf } from './ui.js';
import * as store from './store.js';
import * as addons from './addons.js';
import * as tmdb from './tmdb.js';
import * as transfer from './transfer.js';
import * as update from './update.js';
import * as speed from './speed.js';
import * as builtin from './builtin.js';
import * as sources from './sources.js';
import * as spelling from './spelling.js';
import * as themes from './themes.js';
import * as topics from './topics.js';
import { plural } from './rules.js';
import { log, clean, planNotices, markRead } from './care.js';
import { open, errorText, discover, localSort } from './home.js';

/** Obrazovka s nadpisom, posúvaním a šípkou späť. */
function page(el, title) {
  const body = h('div'), box = h('div.page', {}, title && h('h1', {}, title), body), scroll = scroller(el, box);
  el.append(round('back', 'Späť', back, 'back'));
  return { body, scroll };
}
const poster = t => posterCard(t, { onopen: () => open(t), note: t.note });
const heading = (text, ...more) => h('h2', {}, text, ...more);

// MARK: Hľadanie

define('search', (el, _, screen) => {
  const { body } = page(el, 'Hľadať');
  const input = field({ type: 'search', placeholder: 'Filmy, seriály a herci', enterKeyHint: 'search' });
  const out = h('div');
  let asked = null, timer;
  body.append(input, out);
  const recent = () => {
    const list = store.searches();
    out.replaceChildren(...(list.length ? [heading('Naposledy hľadané'), h('div.inline', {}, list.map(q => h('button.chip', { onclick: () => { input.value = q; run(q); } }, q)),
      round('close', 'Vymazať naposledy hľadané', () => { store.write('searches', []); recent(); }))] : []));
  };
  async function run(q) {
    q = q.trim();
    clearTimeout(timer);
    if (q === asked) return;
    asked = q;
    if (!q) { recent(); return; }
    out.replaceChildren(spinner('Hľadám…'));
    let failed = null, isOver = false, isGuess = false, metas = [], found = { titles: [], people: [], peopleFirst: false }, drawn = '', films = null;
    const cats = addons.searchCatalogs(), draw = () => {
      if (asked !== q) return;
      const titles = tmdb.mergeSearch(found.titles, metas).slice(0, 60), list = titles.map(t => t.id ?? `${t.type}${t.tmdb}`).join(), people = found.people.length > 0 && [heading('Herci a tvorcovia'), shelf(found.people.map(p => personCard(p, () => { store.rememberSearch(q); go('person', { person: p }); })))];
      const wait = !isOver;
      // Kým sa hľadá, čo mal znamenať preklep, náhodné výsledky by len zavádzali.
      if (wait && !failed && mayBeWrong()) { out.replaceChildren(...[...(people || []), spinner('Hľadám…')]); return; }
      // Ďalší katalóg často nepridá nič nové, vtedy plagáty ostanú, ako sú.
      if (list !== drawn) {
        const grid = h('div.grid');
        drawn = list;
        films = titles.length > 0 && [heading('Filmy a seriály'), grid];
        feeder(grid, t => posterCard(t, { onopen: () => { store.rememberSearch(q); open(t); } }), { first: 14 })(titles);
      }
      const chosen = document.activeElement;
      out.replaceChildren(...[isGuess && films && h('p.dim', { style: 'margin-top:.4rem' }, 'Presne taký názov sa nenašiel. Toto sú najpodobnejšie.'), found.peopleFirst ? people : films, found.peopleFirst ? films : people, wait && spinner('Hľadám…'),
        !wait && !films && !people && h('p', { style: 'margin-top:.4rem' }, failed ? errorText(failed) : 'Nič sa nenašlo.')].flat().filter(Boolean));
      if (out.contains(chosen)) chosen.focus({ preventScroll: true });
    };
    // Meno človeka nie je preklep v názve filmu.
    const mayBeWrong = () => !!store.tmdbKey() && !found.peopleFirst && spelling.isNeeded(q, found.titles);
    await Promise.all([tmdb.search(q).then(r => { found = r; }, e => { failed = e; }), ...cats.map(({ addon, cat }) => addons.within(20, addons.catalogPage(addon, cat, { search: q })).then(r => { if (r) metas = [...metas, ...r.items]; }))].map(p => p.then(draw)));
    if (asked !== q) return;
    const better = !failed && mayBeWrong() ? await spelling.repair(q, found.titles, metas) : null;
    if (better) { found = { ...found, titles: better }; isGuess = !spelling.fits(q, spelling.namesOf(better[0])); }
    isOver = true;
    draw();
  }
  input.addEventListener('input', () => { clearTimeout(timer); timer = setTimeout(() => run(input.value), 700); });
  input.addEventListener('keydown', e => { if (e.key === 'Enter') { run(input.value); input.blur(); } });
  screen.cleanup(() => clearTimeout(timer));
  let first = true;
  screen.onshow = () => { if (first) { first = false; if (isApp()) write(input); else input.focus(); } else if (!input.value.trim()) recent(); };
  recent();
});

// MARK: Môj zoznam

define('saved', (el, _, screen) => {
  const { body } = page(el, 'Môj zoznam');
  const draw = () => {
    const list = store.list();
    body.replaceChildren(list.length ? h('div.grid', {}, list.map(m => {
      const t = tmdb.fromSaved(m);
      return posterCard(t, { onopen: () => open(t), tools: [['close', 'Odstrániť zo zoznamu', () => { store.toggleSaved(m); toast('Odstránené zo zoznamu.'); }]] });
    })) : h('p', {}, 'Zoznam je prázdny. Film alebo seriál doň pridáte v detaile.'));
  };
  screen.cleanup(store.onChange(w => ['list', 'all', 'progress'].includes(w) && draw()));
  draw();
});

// MARK: Pretože ste pozerali

define('suggestions', el => {
  const { body } = page(el, 'Pretože ste pozerali');
  if (!store.tmdbKey()) { body.append(h('p', {}, 'Na návrhy treba TMDB kľúč. Zadajte ho v nastaveniach.')); return; }
  const draw = () => {
    const hidden = new Set(store.read('hiddenSeeds', [])), seen = new Set();
    const seeds = Object.values(store.progress()).sort((a, b) => b.updated - a.updated).filter(p => (p.position > 300 || store.isDone(p)) && !p.dismissed && !hidden.has(p.metaId) && !seen.has(p.metaId) && seen.add(p.metaId)).slice(0, 10);
    // Titul navrhnutý vyššie ani ten, ktorý je už pozretý, sa neopakuje.
    const used = new Set();
    let before = Promise.resolve();
    body.replaceChildren(...(seeds.length ? seeds.map(p => {
      const t = tmdb.fromTarget(store.targetOf(p)), box = h('div', {}, spinner('Hľadám podobné…'));
      const row = h('div', {}, h('div.seed', {}, h('b', {}, t.name), btn('Detail', 'info', () => open(t)), round('close', `Odstrániť ${t.name} z návrhov`, () => { store.write('hiddenSeeds', [...hidden, p.metaId]); row.remove(); })), box);
      const mine = before;
      before = new Promise(done => once(row, async () => {
        const list = await tmdb.suggestions(t).catch(() => null);
        done();
        await mine;
        const items = (list ?? []).filter(s => !used.has(tmdb.keyOf(s)) && !store.isWatched(tmdb.imdbOf(s) ?? '')).slice(0, 15);
        items.forEach(s => used.add(tmdb.keyOf(s)));
        box.replaceChildren(items.length ? shelfOf(items, poster) : h('p.dim', {}, list ? 'K tomuto titulu zatiaľ nie je čo navrhnúť.' : 'Návrhy sa nepodarilo načítať.'));
      }));
      // Riadok nižšie, ktorý ešte nikto nevidel, nesmie zdržať ten, ktorý už na obrazovke je.
      before = Promise.race([before, new Promise(r => setTimeout(r, 4000))]);
      return row;
    }) : [h('p', {}, 'Zatiaľ tu nič nie je. Pustite si film a nájdete tu podobné.')]));
    if (hidden.size) body.append(h('p', { style: 'margin-top:.5rem' }, btn(`Vrátiť odstránené (${hidden.size})`, 'again', () => { store.write('hiddenSeeds', []); draw(); })));
  };
  draw();
});

// MARK: Ľudia a celé katalógy

define('person', (el, { person }) => {
  const { body } = page(el, person.name);
  body.append(spinner('Načítavam filmy…'));
  tmdb.person(person.id).then(list => { const grid = h('div.grid'); body.replaceChildren(list.length ? grid : h('p', {}, 'TMDB nemá k tomuto menu žiadne filmy.')); feeder(grid, poster, { first: 14 })(list.slice(0, 90)); },
    e => body.replaceChildren(h('p', {}, errorText(e))));
});

define('catalog', (el, { id, title }) => {
  const { body, scroll } = page(el, title), c = addons.homeCatalogs().find(x => x.id === id);
  if (!c) { body.append(h('p', {}, 'Tento katalóg už nie je medzi addonmi.')); return; }
  const grid = h('div.grid'), end = h('div', {}, spinner('Načítavam…')), seen = new Set(), feed = feeder(grid, poster, { first: 14, done: () => over || check() });
  let skip = 0, busy = false, over = false, empty = 0;
  body.append(grid, end);
  const canPage = (c.cat.extra ?? []).some(e => e.name === 'skip') || (c.cat.extraSupported ?? []).includes('skip');
  async function more() {
    if (busy || over || feed.isBusy()) return;
    busy = true;
    const r = await addons.catalogPage(c.addon, c.cat, { skip }).catch(() => null);
    busy = false;
    if (!r) { end.replaceChildren(h('p', {}, 'Nepodarilo sa načítať. '), btn('Skúsiť znova', 'again', () => { end.replaceChildren(spinner('Načítavam…')); more(); })); return; }
    const fresh = r.items.filter(m => !seen.has(m.id) && seen.add(m.id));
    empty = fresh.length ? 0 : empty + 1;
    skip = addons.nextSkip(skip, r.count);
    over = !canPage || !r.count || empty > 1;
    if (over) end.replaceChildren(seen.size ? '' : h('p', {}, 'Tu teraz nič nie je.'));
    feed(tmdb.wanted(fresh.map(tmdb.fromMeta)));
  }
  const check = () => { if (scroll.scrollTop + scroll.clientHeight * 2.2 > scroll.scrollHeight) more(); };
  scroll.addEventListener('scroll', check, { passive: true });
  more();
});

// MARK: Tematický výber

define('theme', (el, { id }, screen) => {
  const t = themes.byId(id), { body } = page(el, t ? themes.fullTitle(t) : 'Výbery');
  if (!t) { body.append(h('p', {}, 'Tento výber už v Kine nie je.')); return; }
  const count = h('p.dim', { style: 'margin-bottom:.3rem' }), grid = h('div.grid');
  body.append(count, grid);
  const draw = () => { count.textContent = themes.caption(t); grid.replaceChildren(); feeder(grid, ([f, i]) => posterCard(f, { fromTMDB: true, onopen: () => open(f), note: t.isOrdered ? `${i + 1}. film · ${f.year}` : String(f.year) }), { first: 14 })(t.films.map((f, i) => [f, i])); };
  screen.cleanup(store.onChange(w => ['progress', 'list', 'all'].includes(w) && draw()));
  draw();
});

// MARK: Filmy podľa témy, slovenské a české filmy

define('topic', (el, { id }) => {
  const t = topics.byId(id), { body, scroll } = page(el, t?.title ?? 'Filmy podľa témy');
  if (!t) { body.append(h('p', {}, 'Táto téma už v Kine nie je.')); return; }
  const isLocal = t === topics.LOCAL, chips = h('div.chips'), grid = h('div.grid'), end = h('div');
  let list, used = 0, byLanguage = false, sort = isLocal ? localSort() : 'popular';
  body.append(h('p.dim', { style: 'margin-bottom:.3rem' }, t.text), chips, grid, end);
  const chip = (name, on, f) => h('button.chip', { class: on ? 'on' : '', onclick: f }, name);
  function choose(patch) {
    ({ sort = sort, byLanguage = byLanguage } = patch);
    if (isLocal) store.write('localSort', sort);
    // Výber ostane na tlačidle, ktoré sa práve stlačilo.
    const i = [...chips.children].indexOf(document.activeElement);
    run();
    if (i >= 0) focus(chips.children[i]);
  }
  async function more() {
    const mine = list;
    if (!mine.hasMore) return;
    end.replaceChildren(spinner('Načítavam…'));
    await mine.more();
    if (mine === list) fill();
  }
  function fill() {
    grid.append(...tmdb.wanted(list.items.slice(used)).map(poster));
    used = list.items.length;
    if (list.error) end.replaceChildren(h('p', {}, errorText(list.error) + ' '), btn('Skúsiť znova', 'again', more));
    else if (!list.hasMore) end.replaceChildren(grid.children.length ? '' : h('p', {}, 'Nič sa nenašlo.'));
    else check();
  }
  const check = () => { if (!list.loading && !list.error && list.hasMore && scroll.scrollTop + scroll.clientHeight * 2.2 > scroll.scrollHeight) more(); };
  function run() {
    chips.replaceChildren(...tmdb.SORTS.map(([s, name]) => chip(name, sort === s, () => choose({ sort: s }))),
      ...(isLocal ? [h('div.gap'), chip('Najprv slovenské', byLanguage, () => choose({ byLanguage: !byLanguage }))] : []));
    list = discover({ isMovie: true, sort, byLanguage, topic: t });
    used = 0;
    grid.replaceChildren(); end.replaceChildren();
    scroll.scrollTop = 0;
    if (list.items.length) fill(); else more();
  }
  scroll.addEventListener('scroll', check, { passive: true });
  run();
});

// MARK: Nastavenia

/** Hodnota je v nastaveniach, prvá je celkom dole. */
export const PLACES = [[-1, 'Celkom dole'], [0, 'Normálne'], [1, 'Vyššie'], [2, 'Oveľa vyššie']];
export const SIZES = [['Malé', 0.42], ['Stredné', 0.52], ['Veľké', 0.62], ['Veľmi veľké', 0.74]];

define('settings', (el, _, screen) => {
  const { body } = page(el, 'Nastavenia');
  const url = field({ type: 'url', placeholder: 'Adresa addonu (https://…/manifest.json)', autocapitalize: 'off' });
  const key = field({ type: 'password', placeholder: 'TMDB kľúč' });
  const problem = h('p.error');
  const add = async () => {
    if (!url.value.trim()) return;
    problem.textContent = 'Pridávam…';
    try { const a = await addons.install(url.value); url.value = ''; problem.textContent = ''; toast(`${a.manifest.name} je pridaný.`); } catch (e) { problem.textContent = e.message; }
  };
  // Stav účtu sa zisťuje raz pri otvorení a po prenose, nie pri každom prekreslení.
  const states = new Map();
  // Nová verzia nainštalovaného Kina: jedno tlačidlo ju nájde, stiahne aj zapne.
  const news = h('span.dim', {}), setNews = (text, isBad) => { news.textContent = text; news.className = isBad ? 'error' : 'dim'; };
  let isBusy = false;
  const renew = async () => {
    if (isBusy) return;
    isBusy = true;
    try { if (await update.fetchNew(setNews)) { setNews('Otváram novú verziu…'); update.apply(); return; } setNews(`Máte najnovšiu verziu (${update.label()}).`); } catch (e) { setNews(e.message, true); }
    isBusy = false;
  };
  setNews(update.waiting() ? 'Nová verzia je stiahnutá, stačí ju zapnúť.' : `Máte verziu ${update.label()}. Nové sa sťahujú aj samy.`);
  const check = async source => {
    const mine = { account: source.account.stored(), state: null };
    states.set(source, mine);
    if (!mine.account) return;
    const r = await source.account.status();
    if (states.get(source) !== mine) return;
    mine.state = r;
    draw();
  };
  const accountPart = source => {
    const name = builtin.nameOf(source), { account, state } = states.get(source);
    return [heading(name), account ? h('div.lines', {}, h('div.line', {}, icon(state?.ok === false ? 'close' : 'check'), h('div', {}, h('b', {}, account.login), h('span.sub', {}, state?.text ?? 'Overujem účet…')),
      btn('Odhlásiť', 'close', async () => { if (await ask(`Odhlásiť ${name}?`, 'Odhlási sa len v tomto zariadení.', [[true, 'Odhlásiť'], [false, 'Nechať']])) store.signOut(source.KEY); }, 'danger')))
      : h('p.dim', {}, `Prihláste sa v Kine na iPhone (Nastavenia → ${name}) a potom tu zvoľte Preniesť z iPhonu.`)];
  };
  const draw = () => {
    const s = store.settings();
    for (const s of builtin.ALL) if (s.account.stored() !== states.get(s)?.account) check(s);
    body.replaceChildren(...[
      btn('Preniesť z iPhonu', 'phone', () => go('transfer'), 'main'),
      isApp() && h('div.inline', { style: 'margin-top:.25rem' }, btn('Aktualizovať Kino', 'again', renew), news),
      // Ovládačom sa upozornenie na Domove nedá označiť, odloží sa tu.
      ...planNotices().map(n => h('div.line', { style: 'margin-top:.3rem; max-width:15.6rem' }, icon('info'), h('div', {}, h('b', {}, n.title), h('span.sub', {}, n.text)), btn('Rozumiem', 'check', () => markRead(n)))),
      heading('Addony'),
      h('div.lines', {}, store.addons().map(a => h('div.line', {}, icon('check'), h('div', {}, h('b', {}, a.manifest.name), h('span.sub', {}, [a.manifest.version && `verzia ${a.manifest.version}`,
        addons.has(a.manifest, 'stream') && 'zdroje', addons.has(a.manifest, 'catalog') && 'katalógy', addons.has(a.manifest, 'subtitles') && 'titulky'].filter(Boolean).join(' · '))),
        btn('Odstrániť', 'close', async () => { if (await ask(`Odstrániť ${a.manifest.name}?`, null, [[true, 'Odstrániť'], [false, 'Nechať']])) store.setAddons(store.addons().filter(x => x.url !== a.url)); }, 'danger')))),
      !store.addons().length ? h('p.dim', {}, 'Žiadne. Cinemeta (zoznamy a časti seriálov) a titulky sú zabudované.') : '',
      h('div.inline', { style: 'margin-top:.2rem' }, url, btn('Pridať addon', 'plus', add)), problem,
      ...builtin.ALL.flatMap(accountPart),
      heading('TMDB (objavovanie, hľadanie a slovenské popisy)'),
      store.tmdbKey() ? h('div.inline', {}, icon('check'), 'Kľúč je uložený v tomto zariadení.', btn('Odstrániť kľúč', 'close', () => store.setTmdbKey(''), 'danger'))
        : h('div.inline', {}, key, btn('Uložiť kľúč', 'check', () => { if (key.value.trim()) { store.setTmdbKey(key.value); key.value = ''; } })),
      heading('Rýchlosť pripojenia'),
      h('div.inline', {}, btn('Zmerať rýchlosť', 'bolt', () => go('speed')), h('span.dim', {}, store.speed() ? speed.isOld(store.speed()) ? 'Meranie je staršie ako mesiac, treba ho zopakovať.' : 'Filmy sa vyberajú podľa merania.' : 'Kino potom vyberie súbory, ktoré sa nebudú sekať.')),
      heading('Domov'),
      h('div.inline', {}, btn('Zoznamy na Domove', 'lines', () => go('lists')), h('span.dim', {}, 'Zmeňte ich poradie alebo skryte tie, ktoré nepotrebujete.')),
      h('div.inline', { style: 'margin-top:.2rem' }, [[false, 'Ukazovať pozreté filmy'], [true, 'Skryť pozreté filmy']].map(([v, name]) => h('button.chip', { class: s.hideWatched === v ? 'on' : '', onclick: () => store.setSetting('hideWatched', v) }, name)), h('span.dim', {}, 'V hľadaní, v Mojom zozname a vo výberoch ostanú.')),
      heading('Keď niečo nejde'),
      h('div.inline', {}, btn('Správa o chybe', 'info', () => go('report')), h('span.dim', {}, 'Čo sa dialo pri posledných filmoch. Stačí ju odfotiť.')),
      heading('Veľkosť titulkov'),
      h('div.inline', {}, SIZES.map(([name], i) => h('button.chip', { class: s.subtitles === i ? 'on' : '', onclick: () => store.setSetting('subtitles', i) }, name))),
      heading('Poloha titulkov'),
      h('div.inline', {}, PLACES.map(([v, name]) => h('button.chip', { class: s.place === v ? 'on' : '', onclick: () => store.setSetting('place', v) }, name))),
      !isApp() && heading('Prehrávanie na celej obrazovke'),
      !isApp() && h('div.inline', {}, [[true, 'Zapnuté'], [false, 'Vypnuté']].map(([v, name]) => h('button.chip', { class: s.fullscreen === v ? 'on' : '', onclick: () => store.setSetting('fullscreen', v) }, name))),
      heading('Údaje v tomto zariadení'),
      btn('Vymazať všetko', 'close', async () => { if (await ask('Vymazať všetko?', 'Zmiznú addony, kľúč, prihlásenie, zoznam aj rozpozerané filmy uložené v tomto zariadení. V iPhone a Apple TV ostanú.', [[false, 'Nechať'], [true, 'Vymazať']])) { store.eraseAll(); toast('Vymazané.'); } }, 'danger'),
      h('p.dim.tiny', { style: 'margin-top:.5rem' }, 'FastShare funguje len v Kine na iPhone a Apple TV. Údaje poskytuje TMDB. Kino používa TMDB API, ale nie je ním podporované ani certifikované.')].filter(Boolean));
  };
  url.addEventListener('keydown', e => e.key === 'Enter' && add());
  screen.cleanup(store.onChange(w => w !== 'progress' && draw()));
  draw();
});

// MARK: Zoznamy na Domove

define('lists', (el, _, screen) => {
  const { body } = page(el, 'Zoznamy na Domove'), rows = h('div.lines'), reset = h('p', { style: 'margin-top:.3rem' });
  body.append(h('p.dim', { style: 'margin-bottom:.3rem' }, 'Ako prvé ostáva pokračovanie v pozeraní, nové časti a objavovanie.'), rows, reset);
  const change = patch => store.setLayout({ ...store.layout(), ...patch });
  function shift(id, by) {
    const ids = addons.allCatalogs().map(c => c.id), i = ids.indexOf(id);
    ids.splice(i, 1);
    ids.splice(i + by, 0, id);
    // Zoznamy, ktoré tu práve nie sú (napr. po odhlásení zo Sosáča), si miesto pamätajú ďalej.
    change({ order: [...ids, ...store.layout().order.filter(x => !ids.includes(x))] });
  }
  function draw() {
    const all = addons.allCatalogs(), { order, hidden } = store.layout();
    // Po posunutí ostáva výber na tom istom zozname, nie na tom istom mieste.
    const a = document.activeElement?.closest('.shiftable'), id = a?.dataset.id, label = document.activeElement?.ariaLabel ?? document.activeElement?.textContent;
    rows.replaceChildren(...all.map((c, i) => {
      const isHidden = hidden.includes(c.id);
      return h('div.line.shiftable', { 'data-id': c.id, class: isHidden ? 'off' : '' }, h('span.dim', {}, `${i + 1}.`), h('div', {}, h('b', {}, c.title), h('span.sub', {}, isHidden ? 'Skrytý' : c.addon.manifest.name)),
        h('div.inline', {}, round('up', 'Vyššie', () => i && shift(c.id, -1)), round('down', 'Nižšie', () => i < all.length - 1 && shift(c.id, 1)),
          btn(isHidden ? 'Zobraziť' : 'Skryť', null, () => change({ hidden: isHidden ? hidden.filter(x => x !== c.id) : [...hidden, c.id] }))));
    }));
    reset.replaceChildren(...(order.length || hidden.length ? [btn('Obnoviť pôvodné poradie', 'again', () => store.setLayout({}))] : []));
    const row = id && [...rows.children].find(r => r.dataset.id === id), b = row && ([...row.querySelectorAll('button')].find(x => (x.ariaLabel ?? x.textContent) === label) ?? row.querySelector('.btn'));
    if (b) focus(b);
  }
  screen.cleanup(store.onChange(w => ['lists', 'addons', 'all'].includes(w) && draw()));
  draw();
});

// MARK: Správa o chybe

const SCREENS = { home: 'Domov', detail: 'film', theme: 'výber', topic: 'téma', catalog: 'zoznam', search: 'hľadanie', saved: 'Môj zoznam', suggestions: 'návrhy', settings: 'nastavenia', player: 'prehrávač', person: 'osoba' };
define('report', el => {
  const { body } = page(el, 'Správa o chybe'), two = n => String(n).padStart(2, '0');
  const day = t => { const d = new Date(t); return `${d.getDate()}. ${d.getMonth() + 1}. ${d.getHours()}:${two(d.getMinutes())}`; }, time = t => { const d = new Date(t); return `${d.getHours()}:${two(d.getMinutes())}:${two(d.getSeconds())}`; };
  const version = document.documentElement.dataset.verzia ?? /\?v=(\w+)/.exec(document.querySelector('script[src*="kino.js"]')?.src)?.[1] ?? '?', tizen = /Tizen [\d.]+/.exec(navigator.userAgent)?.[0], chrome = /Chrome\/\d+/.exec(navigator.userAgent)?.[0];
  const speeds = Object.entries(store.speed()?.sources ?? {}).map(([n, v]) => `${n} ${speed.format(v)}`);
  const facts = [[`Kino ${version}`, isApp() ? 'appka' : 'prehliadač', tizen, chrome, `${screen.width}×${screen.height}`], [day(Date.now()), ...speeds],
    ['Účty: ' + builtin.ALL.map(s => `${builtin.nameOf(s)} ${!s.account.isReady ? 'neprihlásený' : store.plans()[s.KEY]?.isPaid === false ? 'bez predplatného' : 'prihlásený'}`).join(', ')],
    ['Addony: ' + (store.addons().map(a => `${a.manifest.name} ${a.manifest.version ?? ''}`.trim()).join(', ') || 'žiadne')], [`TMDB kľúč: ${store.tmdbKey() ? 'áno' : 'nie'}`], [isApp() && `Verzia ${update.label()}`, isApp() && update.waiting() && 'novšia čaká', isApp() && update.lastState()], [stalls.size && 'Najdlhšie práce: ' + [...stalls].sort((a, b) => b[1][1] - a[1][1]).slice(0, 6).map(([name, [n, worst]]) => { const [on, what] = name.split('|'); return `${SCREENS[on] ?? on} ${what} ${worst} ms${n > 1 ? ` (${n}×)` : ''}`; }).join(', ')], [pace.size && 'Plynulosť: ' + [...pace].map(([name, [n, all, slow, worst]]) => `${SCREENS[name] ?? name} ${n}× ${Math.round(slow / Math.max(all, 1) * 100)} % pomalých, najdlhšia ${worst} ms`).join(', ')]].map(x => clean(x.filter(Boolean).join(' · ')));
  // Každý film sa dá označiť, aby sa šípkami dalo prejsť až na koniec.
  const block = (title, rows) => h('div.block', { tabIndex: 0 }, title && h('b', {}, title), rows.map(r => h('p', {}, r)));
  const films = log.films().slice().reverse();
  body.append(h('p.dim', { style: 'margin-bottom:.3rem' }, 'Odfoťte túto obrazovku a fotku pošlite. Sú v nej názvy filmov a súborov, nie však heslá, mená účtov ani adresy.'),
    h('div.report', {}, block(null, facts), films.map(f => block(f.title + (f.lines.length ? ' · ' + day(f.lines[0][0]) : ''), f.lines.map(([t, x]) => `${time(t)} ${x}`))), !films.length && block(null, ['Zatiaľ sa nič neprehrávalo.'])));
});

// MARK: Skúška rýchlosti

define('speed', (el, _, screen) => {
  const { body } = page(el, 'Rýchlosť pripojenia');
  let job = null, isGone = false;
  screen.cleanup(() => { isGone = true; job?.abort(); });
  const date = t => { const d = new Date(t); return `Zmerané ${d.getDate()}. ${d.getMonth() + 1}.`; };
  const line = r => h('div.line', {}, icon(r.speed ? 'check' : 'close'), h('div', {}, h('b', {}, r.name), h('span.sub', {}, r.note ?? speed.meaning(r.speed))), r.speed && h('b', {}, speed.format(r.speed)));
  function draw(step, rows) {
    const s = store.speed(), shown = rows ?? Object.entries(s?.sources ?? {}).map(([name, v]) => ({ name, speed: v }));
    body.replaceChildren(...[
      step ? h('div.inline', {}, spinner(step), btn('Zastaviť', 'close', () => job.abort())) : btn(shown.length ? 'Zmerať znova' : 'Zmerať', 'bolt', start, 'main'),
      !step && !shown.length && h('p.dim', {}, 'Kino stiahne z každého zdroja kúsok skúšobného filmu, najviac 60 MB. Potom vyberá také veľké súbory, aby sa film nesekal.'),
      shown.length > 0 && !step && !!s && heading(date(s.date)),
      shown.length > 0 && h('div.lines', { style: step ? 'margin-top:.3rem' : '' }, shown.map(line)),
      !step && !!s && h('p.dim.tiny', { style: 'margin-top:.3rem' }, speed.isOld(s) ? 'Meranie je staršie ako mesiac a už sa nepoužíva.' : 'Priveľké súbory ostávajú v zozname zdrojov, len sa nepúšťajú samy. Na inom internete zmerajte rýchlosť znova.'),
      !step && !!s && h('p', { style: 'margin-top:.2rem' }, btn('Vymazať meranie', 'close', () => { store.setSpeed(null); draw(); }, 'danger')),
    ].filter(x => x instanceof Element));
  }
  async function start() {
    if (!sources.searched().length) { toast('Najprv pridajte addon so zdrojmi.'); return; }
    job = new AbortController();
    const rows = await speed.run((step, r) => { if (!isGone) draw(step, r); }, job.signal);
    if (!isGone) draw(null, rows);
  }
  draw();
});

// MARK: Prenos z iPhonu

/** Rozšifruje a uloží, čo poslal iPhone, a otvorí Domov. */
export async function receive(sent) {
  try {
    toast('Preberám údaje z iPhonu…', 20);
    const data = await transfer.open(sent), { films, seen, accounts } = store.importData(data), r = await addons.installAll(Array.isArray(data.addons) ? data.addons.filter(u => typeof u === 'string') : []);
    home();
    toast(['Prenesené', r.ok && plural(r.ok, 'addon', 'addony', 'addonov'), ...builtin.ALL.filter(s => accounts.includes(s.KEY)).map(builtin.nameOf), films && `${plural(films, 'titul', 'tituly', 'titulov')} do zoznamu`, seen && plural(seen, 'rozpozeraný', 'rozpozerané', 'rozpozeraných')]
      .filter(Boolean).join(' · ') + (r.missing ? '. Niektorý addon neodpovedal, skúsim ho pri ďalšom otvorení.' : ''), 7);
  } catch (e) { toast(e.message?.startsWith('Prenos') ? e.message : 'Prenos sa nepodaril, skúste ho znova.', 7); home(); }
}

define('transfer', (el, _, screen) => {
  const { body } = page(el, 'Prenos z iPhonu');
  let code = '';
  const shown = h('div.code', { ariaLive: 'polite' }), problem = h('p.error');
  const type = d => { code = d == null ? code.slice(0, -1) : (code + d).slice(0, 9); shown.textContent = code.replace(/\B(?=(\d{3})+$)/g, ' '); problem.textContent = ''; next.disabled = !code; };
  const next = btn('Pokračovať', 'next', async () => {
    const url = await transfer.request(code);
    if (!url) { problem.textContent = 'Toto číslo nesedí. Opíšte ho z iPhonu ešte raz.'; return; }
    // Stránka na internete sa iPhonu v domácej sieti opýtať nesmie, musí naňho prejsť. Appka môže.
    if (!isApp()) { location.assign(url); return; }
    wait(url);
  }, 'main');
  let isGone = false;
  screen.cleanup(() => { isGone = true; });
  async function wait(url) {
    const check = await transfer.checkFor(url), text = h('p', {}, 'Na iPhone povoľte prenos pre číslo'), stop = btn('Zrušiť', 'close', () => { over = true; draw(); });
    let over = false, bad = 0;
    body.replaceChildren(text, h('div.code', {}, check), h('p', {}, stop));
    while (!over && !isGone) {
      const r = await transfer.ask(url).catch(() => null);
      if (over || isGone) return;
      bad = r ? 0 : bad + 1;
      if (r?.state === 'ok') { text.textContent = 'Preberám údaje…'; await receive(r.data); return; }
      if (r?.state === 'no') { draw(); problem.textContent = 'Prenos bol na iPhone zamietnutý.'; return; }
      if (bad >= 3) { draw(); problem.textContent = 'iPhone neodpovedá. Skontrolujte číslo a nechajte na ňom Kino otvorené.'; return; }
      await new Promise(f => setTimeout(f, 1000));
    }
  }
  next.disabled = true;
  const keys = [1, 2, 3, 4, 5, 6, 7, 8, 9].map(d => h('button.btn', { onclick: () => type(d) }, String(d)));
  const draw = () => body.replaceChildren(h('div.two', {},
    h('ol.steps', {}, h('li', {}, h('span', {}, 'iPhone aj projektor musia byť v tej istej Wi-Fi.')), h('li', {}, h('span', {}, 'V Kine na iPhone otvorte Nastavenia → Kino na televízore.')),
      h('li', {}, h('span', {}, 'Číslo, ktoré sa tam ukáže, naklikajte sem a zvoľte Pokračovať.')), h('li', {}, h('span', {}, 'Na iPhone potom prenos povoľte.'))),
    h('div', {}, shown, h('div.pad', { style: 'margin:.16rem 0 .3rem' }, keys, h('button.btn', { onclick: () => type(null), ariaLabel: 'Zmazať poslednú číslicu' }, icon('erase')), h('button.btn', { onclick: () => type(0) }, '0')), next, problem)));
  draw();
  const onKey = e => { if (el.inert) return; if (/^\d$/.test(e.key)) type(e.key); else if (e.key === 'Backspace') type(null); };
  addEventListener('keydown', onKey);
  screen.cleanup(() => removeEventListener('keydown', onKey));
});
