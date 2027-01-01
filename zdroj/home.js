// Domov: film na celej obrazovke, hore platformy a žánre, dole riadky. Prenesené z TVHome.swift.
import { h, btn, round, icon, shelf, shelfOf, feeder, stage as makeStage, wideCard, posterCard, define, go, spinner, toast, nameSize, facts, enterFull, leaveFull, isFull, move, focus, pushSub, isSub, back, ask, isLight, calm } from './ui.js';
import * as store from './store.js';
import * as addons from './addons.js';
import * as tmdb from './tmdb.js';
import * as builtin from './builtin.js';
import { newEpisodes } from './sources.js';
import { planNotices, markRead, timeChoices, hourText, isOver, finishable, endText } from './care.js';
import * as themes from './themes.js';
import * as topics from './topics.js';

/** Zvolená platforma, žáner a poradie; pamätá sa, kým je stránka otvorená. */
const chosen = { isMovie: true, provider: null, genre: null, sort: 'popular', byLanguage: false, until: null };
const lists = new Map();
export function discover(o) {
  const key = JSON.stringify([o.isMovie, o.provider, o.genre, o.sort, o.byLanguage, o.until, o.topic?.id]), old = lists.get(key);
  // Zoznam s chybou sa pri ďalšom otvorení načíta znova. Čo sa do zvoleného času stihlo pred chvíľou, už nemusí.
  if (!old || old.error && !old.items.length || o.until && Date.now() - old.made > 15 * 60_000) lists.set(key, new tmdb.Discover(o));
  if (lists.size > 12) lists.delete(lists.keys().next().value);
  return lists.get(key);
}
store.onChange(what => { if (what === 'tmdb' || what === 'all') lists.clear(); });

export const errorText = e => e?.status === 401 ? 'TMDB kľúč neprijalo. Skontrolujte ho v nastaveniach.' : 'Nepodarilo sa načítať. Skontrolujte internet.';
export const open = (title, more = {}) => go('detail', { title, ...more });
/** Zoradenie slovenských a českých filmov si Kino pamätá. */
export const localSort = () => { const s = store.read('localSort', 'popular'); return tmdb.SORTS.some(([id]) => id === s) ? s : 'popular'; };

const minutesLeft = s => s == null ? null : s < 60 ? 'ostáva menej než minúta' : `ostáva ${tmdb.timeText(Math.round(s / 60))}`;
const partOf = t => t.season != null && t.episode != null ? `S${t.season}E${t.episode}` : null;

/** Karty do pásu, ktoré pribúdajú pri posúvaní. Pozreté filmy sa podľa nastavenia vynechajú; before = karty pred nimi. */
function growingShelf(list, card, { before = [], empty }) {
  let used = 0, count = before.length;
  // Zoznam už môže byť načítaný, kto pás vytvára, ho ešte nemá v ruke.
  const more = () => feed.isBusy() || list.more().then(fill), none = e => queueMicrotask(() => empty(e)), el = shelf(before, { more }), feed = feeder(el.track, card, { done: el.update });
  function fill() {
    if (list.items.length > used) {
      const fresh = tmdb.wanted(list.items.slice(used));
      used = list.items.length; count += fresh.length;
      feed(fresh);
    }
    if (list.error) { if (!count) none(list.error); return; }
    if (count < 12 && list.hasMore) more(); else if (!count) none(null);
  }
  fill();
  if (used && !feed.isBusy()) el.update();
  return el;
}

define('home', (el, _, screen) => {
  const pic = makeStage(el), text = h('div.herotext'), rowsBox = h('div'), clip = h('div.rows', {}, rowsBox), listBox = h('div.listrow');
  const platforms = h('nav'), genres = h('div.genres'), pager = h('div.pager');
  const up = round('up', 'Predchádzajúci riadok', () => select(at - 1)), down = round('down', 'Ďalší riadok', () => select(at + 1));
  pager.append(up, down);
  const plan = h('div.plan');
  // Kurzorom sa dá otvoriť, šípkami nie, aby pri nich nezavadzalo.
  const drawPlan = () => plan.replaceChildren(...planNotices().map(n => h('button', { tabIndex: -1, onclick: async () => { if (await ask(n.title, n.text, [[true, 'Rozumiem'], [false, 'Pripomenúť neskôr']])) markRead(n); } }, icon('info'), `${n.title}. ${n.text.split('. ').at(-1)}`)));
  const full = round('full', 'Celá obrazovka', () => isFull() ? leaveFull() : enterFull(), 'full');
  el.append(text, clip, listBox, genres, plan,
    h('div.topbar', {}, platforms, h('nav', {}, round('search', 'Hľadať', () => go('search')), round('list', 'Môj zoznam', () => go('saved')),
      round('sparkle', 'Pretože ste pozerali', () => go('suggestions')), round('gear', 'Nastavenia', () => go('settings')), full)), pager);

  let rows = [], at = 0, kept = null, drawn = null, wantsCatalogs = false, news = [], shown = null, dirty = false;
  const hasKey = () => !!store.tmdbKey(), isList = () => hasKey() && (chosen.provider != null || chosen.genre != null || chosen.until != null);

  // MARK: Veľký obrázok

  let turn = 0;
  async function show(t, row) {
    // Výber alebo téma: karta má obrázok jedného filmu, text je o celom zozname.
    const list = t.theme ? { line: [t.theme.note, t.note].filter(Boolean).join('  ·  '), text: themes.names(t.theme) } : t.topic ? { line: 'Obľúbené, najlepšie hodnotené aj najnovšie filmy', text: t.topic.text } : null;
    const key = tmdb.keyOf(t) + (row?.id ?? '') + (t.theme?.id ?? t.topic?.id ?? '');
    rows.forEach(r => { if (r.noteEl) r.noteEl.textContent = r === row && !list ? t.note ?? '' : ''; });
    if (shown === key) return;
    shown = key;
    const mine = ++turn, name = s => h('div.name', { style: `font-size:${nameSize(s, 1.05)}` }, s), about = s => s ? h('div.about', {}, s) : '';
    const draw = f => {
      if (list) { text.replaceChildren(name(t.name), h('div.facts', {}, list.line), about(list.text)); return; }
      const ends = isList() && chosen.until ? endText(t.remaining ?? f.runtime * 60) : null;
      text.replaceChildren(name(f.name), facts(f, { chosen: isList() ? chosen.genre : null }), ends ? h('div.until', {}, icon('clock'), ends) : '', about(f.overview));
    };
    const known = tmdb.knownInfo(t);
    let f = tmdb.filled(t, known);
    draw(f);
    // Kým sa šípkou prechádza cez viac filmov, mení sa len text. Veľký obrázok a údaje prídu, keď výber zastane.
    if (isLight()) { pic.stop(); await calm(); if (mine !== turn) return; }
    pic.show(f);
    const i = await tmdb.info(t);
    if (mine !== turn || !i) return;
    if (i !== known) {
      const wide = f.wide;
      f = tmdb.filled(t, i);
      draw(f);
      if (f.wide !== wide) pic.show(f);
    }
    if (!list && await tmdb.loadRating(i) && mine === turn) draw(tmdb.filled(t, i));
  }
  function welcome() {
    shown = 'welcome'; turn++;
    text.replaceChildren(h('div.name', { style: 'font-size:1.05rem' }, 'Kino'), h('div.about', {}, 'Addony, TMDB kľúč aj rozpozerané filmy sa sem prenesú z Kina na iPhone. Stačí to raz.'));
  }

  // MARK: Platformy, žánre a poradie

  const chip = (name, on, f) => h('button.chip', { class: on ? 'on' : '', onclick: f }, name);
  function change(patch) {
    const was = isList(), will = { ...chosen, ...patch }, isPlain = will.provider == null && will.genre == null && will.until == null;
    // Zrušenie platformy, žánru alebo času je krok späť, aby ho tlačidlo Späť nemuselo robiť druhý raz.
    if (was && isPlain && isSub()) { chosen.isMovie = will.isMovie; back(); return; }
    Object.assign(chosen, patch);
    if (!was && isList()) pushSub();
    shown = null;
    draw();
  }
  screen.onstate = s => { if (!s?.sub && isList()) { Object.assign(chosen, { provider: null, genre: null, until: null }); shown = null; draw(); } };
  function bars() {
    pager.hidden = isList();
    platforms.hidden = genres.hidden = !hasKey();
    if (!hasKey()) return;
    // Druhé kliknutie na zvolenú platformu alebo žáner ju zruší.
    const pick = (k, id) => () => change({ [k]: id === chosen[k] ? null : id });
    platforms.replaceChildren(chip('Všetky', chosen.provider == null, pick('provider', null)), ...tmdb.PLATFORMS.map(([id, name]) => chip(name, chosen.provider === id, pick('provider', id))));
    const old = genres.querySelector('.track')?.scrollLeft ?? 0;
    const s = shelf([chip('Všetky žánre', chosen.genre == null, pick('genre', null)), ...tmdb.genres(chosen.isMovie).map(([id, name]) => chip(name, chosen.genre === id, pick('genre', id)))], { cls: 'chipshelf' });
    genres.replaceChildren(s);
    s.track.scrollLeft = old;
  }
  async function pickTime() {
    const t = await ask('Dokedy má film skončiť?', null, [...timeChoices().map(d => [d, `Do ${hourText(d)}`]), ...(chosen.until ? [['all', 'Bez obmedzenia']] : []), [null, 'Zrušiť']]);
    if (t === 'all') change({ until: null });
    // Seriály sa podľa času hľadať nedajú.
    else if (t) change({ until: t, isMovie: true, genre: chosen.genre && tmdb.counterpart(chosen.genre, true) });
  }
  const sorts = () => h('div.chips', {},
    chip('Filmy', chosen.isMovie, () => chosen.isMovie || change({ isMovie: true, genre: chosen.genre && tmdb.counterpart(chosen.genre, true) })),
    chip('Seriály', !chosen.isMovie, () => chosen.isMovie && change({ isMovie: false, until: null, genre: chosen.genre && tmdb.counterpart(chosen.genre, false) })), h('div.gap'),
    tmdb.SORTS.map(([id, name]) => chip(name, chosen.sort === id, () => change({ sort: id }))), h('div.gap'),
    chip('SK › CZ › EN', chosen.byLanguage, () => change({ byLanguage: !chosen.byLanguage })), h('div.gap'),
    chip(chosen.until ? 'Do ' + hourText(chosen.until) : 'Stihnem do…', !!chosen.until, pickTime));

  // MARK: Riadky

  const resumed = r => ({ ...tmdb.fromTarget(r.target), note: [partOf(r.target), r.fraction == null ? 'ďalšia časť' : minutesLeft(r.remaining)].filter(Boolean).join(' · '), progress: r.fraction, target: r.target, remaining: r.remaining });
  const resume = t => go('player', { target: { ...t.target, localName: t.target.localName ?? tmdb.knownInfo(t)?.name ?? null } });
  function makeRows() {
    const out = [], started = store.resumeItems().slice(0, 20);
    if (started.length) out.push({ id: 'resume', title: 'Pokračovať v pozeraní', items: started.map(resumed) });
    if (news.length) out.push({ id: 'episodes', title: 'Nové časti', items: news.map(n => ({ ...n.title, note: n.note, part: n })) });
    if (hasKey()) out.push({ id: 'discover', kind: 'discover' }, { id: 'local', kind: 'discover', title: topics.LOCAL.title }, { id: 'topics', title: 'Filmy podľa témy', items: topics.CARDS });
    else out.push({ id: 'key', kind: 'note', title: 'Na objavovanie treba TMDB kľúč.', note: 'Prenesie sa z iPhonu spolu s addonmi, alebo ho zadajte v nastaveniach.' });
    out.push({ id: 'themes', title: 'Výbery', items: themes.cards() });
    if (!wantsCatalogs && hasKey()) return out;
    const found = addons.homeCatalogs().filter(c => pages.get(c.id)?.empty !== true);
    return [...out, ...found.map(c => ({ id: c.id, title: c.title, catalog: c }))];
  }
  function card(t, row) {
    const onover = () => show(t, row);
    if (t.target) return wideCard(t, { onover, progress: t.progress, onopen: () => resume(t),
      tools: [['info', 'Otvoriť detail', () => open(t)], ['close', 'Odstrániť z rozpozeraných', () => { store.dismiss(t.target.metaId); toast('Odstránené. Miesto, kde sa pozeranie skončilo, si Kino pamätá.'); }]] });
    if (t.part) return wideCard(t, { onover, onopen: () => open(t, { season: t.part.season, episode: t.part.episode }),
      tools: [['close', 'Skryť', () => { store.write('hiddenNews', [...store.read('hiddenNews', []), ...t.part.videoIds].slice(-400)); news = news.filter(n => n !== t.part); draw(); }]] });
    if (t.theme) return wideCard(t, { onover, label: t.name, onopen: () => go('theme', { id: t.theme.id }) });
    if (t.topic) return wideCard(t, { onover, label: t.name, onopen: () => go('topic', { id: t.topic.id }) });
    return wideCard(t, { onover, onopen: () => open(t) });
  }
  /** Čo z riadka naozaj vidno: pozreté filmy sa dajú skryť, v rozpozeraných a vo výberoch ostávajú. */
  const itemsOf = row => !row?.items ? [] : row.catalog || row.kind === 'discover' ? tmdb.wanted(row.items) : row.items;
  function fillRow(row) {
    const el = row.el, first = () => { const t = itemsOf(row)[0]; if (rows[at] === row && t) show(t, row); };
    if (row.kind === 'discover') {
      const isLocal = row.id === 'local', list = discover(isLocal ? { isMovie: true, sort: localSort(), topic: topics.LOCAL } : chosen);
      row.items = list.items; row.sort = list.sort;
      const body = growingShelf(list, t => card(t, row), { empty: e => body.replaceWith(retry(e)) });
      Promise.resolve(list.loading).then(first);
      el.replaceChildren(isLocal ? localSorts(row) : sorts(), body);
      return;
    }
    el.append(row.head = h('h2', {}, row.title, row.noteEl = h('small')));
    if (row.kind === 'note') { el.append(h('div.note', {}, h('p', {}, row.note), h('p', {}, btn('Otvoriť nastavenia', 'gear', () => go('settings'))))); return; }
    if (row.items) { el.append(shelfOf(row.items, t => card(t, row))); return; }
    load(row, first);
  }
  const localSorts = row => h('div.chips', {}, h('h2', {}, row.title), tmdb.SORTS.map(([id, name]) => chip(name, localSort() === id, () => {
    store.write('localSort', id); row.last = null; shown = null; fillRow(row); focus([...row.el.querySelectorAll('.chip')].find(b => b.classList.contains('on')));
  })), h('div.gap'), chip('Celý zoznam', false, () => go('topic', { id: topics.LOCAL.id })));
  function load(row, first) {
    // Aj na načítavanom riadku musí byť výber, inak by šípky nemali odkiaľ pokračovať.
    const wait = h('div.note', { tabIndex: 0 }, spinner('Načítavam…'));
    row.el.append(wait);
    catalog(row.catalog).then(items => {
      if (!rows.includes(row)) return;
      if (!items) { wait.replaceWith(h('div.note', {}, h('p', {}, 'Katalóg neodpovedal.'), h('p', {}, btn('Skúsiť znova', 'again', e => { e.target.closest('.note').remove(); load(row, first); })))); return; }
      if (!items.length) { pages.set(row.id, { empty: true }); refresh(); return; }
      row.items = items.map(tmdb.fromMeta);
      wait.replaceWith(shelfOf([...itemsOf(row), null], t => t ? card(t, row) : h('div.card.wide', {}, h('button', { onclick: () => go('catalog', { id: row.id, title: row.title }) }, h('div.none', {}, 'Celý zoznam')))));
      first();
    });
  }
  // Šípkami: hore a dole sa prechádza po riadkoch, z prvého na žánre.
  const focusRow = () => { const r = rows[at], b = r?.last?.isConnected && r.last || r?.el.querySelector('.card button') || r?.el.querySelector('button, .note[tabindex]'); if (b) focus(b); else document.activeElement?.blur(); };
  screen.first = () => isList() ? listBox.querySelector('.card button') : rows[at]?.el.querySelector('.card button, .btn, .note[tabindex]');
  screen.onmove = ([dx, dy]) => {
    const row = rows[at], a = document.activeElement;
    if (isList() || !dy || !row) return false;
    if (!row.el.contains(a)) { if (dy > 0 && genres.contains(a) || dy > 0 && !genres.offsetParent) { focusRow(); return true; } return false; }
    if (a.closest('.card')) row.last = a;
    if (move([dx, dy], row.el)) return true;
    if (dy > 0) { if (at < rows.length - 1) { select(at + 1); focusRow(); } } else if (at) { select(at - 1); focusRow(); } else { const g = genres.querySelector('.on') ?? el.querySelector('.topbar button'); if (g) focus(g); }
    return true;
  };
  const retry = e => h('div.note', {}, h('p', {}, e ? errorText(e) : 'Nič sa nenašlo. Skúste zmeniť filtre.'), e && h('p', {}, btn('Skúsiť znova', 'again', () => { lists.clear(); shown = null; draw(); })));

  function select(i) {
    at = Math.max(0, Math.min(i, rows.length - 1));
    up.disabled = at === 0;
    rowsBox.style.transform = `translateY(${-3.06 * at}rem)`;
    rows.forEach((r, k) => {
      // Vzdialené riadky sú len prázdne miesto.
      const fill = () => { if (!r.isFilled && Math.abs(rows.indexOf(r) - at) <= 1) { r.isFilled = true; fillRow(r); } };
      // Susedný riadok sa chystá, až keď sa výber nehýbe, aby nebrzdil posun.
      if (k === at || Math.abs(k - at) === 1 && !isLight()) fill(); else if (Math.abs(k - at) === 1) calm().then(() => rows.includes(r) && fill());
      r.el.classList.toggle('far', Math.abs(k - at) > 1);
      r.el.inert = k !== at;
    });
    const row = rows[at], t = itemsOf(row)[0];
    if (t) show(t, row);
    if (!wantsCatalogs && (row?.id === 'discover' || !hasKey())) { wantsCatalogs = true; refresh(); }
    down.disabled = at >= rows.length - 1;
  }
  /** Riadky, ktoré ostali rovnaké, sa neprekresľujú a zvolený ostane na mieste. */
  function refresh() {
    // Katalóg sa kreslí znova len vtedy, keď sa v ňom zmenilo, čo je skryté.
    const now = rows[at]?.id, sign = r => r.id + '|' + (r.catalog ? store.settings().hideWatched && (pages.get(r.id)?.items ?? []).filter(m => tmdb.isSeen(tmdb.fromMeta(m))).map(m => m.id).join() : r.items ? r.items.map(t => [t.id, t.note, t.progress]).join() : '');
    const old = new Map(rows.map(r => [r.sign, r]));
    rows = makeRows().map(r => {
      r.sign = sign(r);
      const same = old.get(r.sign);
      if (same) return same;
      r.el = h('div.row');
      return r;
    });
    // Klik na kúsok ďalšieho riadka naň prejde.
    rowsBox.replaceChildren(...rows.map((r, i) => h('div', { onclick: () => i !== at && select(i) }, r.el)));
    rowsBox.style.transition = 'none';
    select(Math.max(0, now ? rows.findIndex(r => r.id === now) : 0));
    requestAnimationFrame(() => requestAnimationFrame(() => { rowsBox.style.transition = ''; }));
  }

  function draw() {
    dirty = false;
    bars();
    el.classList.toggle('list', isList());
    clip.hidden = isList(); listBox.hidden = !isList();
    if (isList()) {
      kept ??= rows[at]?.id;
      rows = []; rowsBox.replaceChildren();
      const list = drawn = discover(chosen);
      const unfinished = chosen.until ? finishable(store.resumeItems(), chosen.until).map(resumed) : [];
      const body = growingShelf(list, t => posterCard(t, { under: false, onover: () => show(t), onopen: () => open(t) }), { empty: e => body.replaceWith(retry(e)),
        before: unfinished.map(t => posterCard(t, { under: false, progress: t.progress, onover: () => show(t), onopen: () => resume(t) })) });
      listBox.replaceChildren(sorts(), body);
      const first = () => { const t = unfinished[0] ?? tmdb.wanted(list.items)[0]; if (isList() && discover(chosen) === list && t) show(t); };
      if (list.items.length || unfinished.length) first(); else { text.replaceChildren(); list.more().then(first); }
      return;
    }
    listBox.replaceChildren();
    // Ostatné riadky ostanú, objavovanie sa zmenilo.
    const keep = kept ?? rows[at]?.id;
    kept = null;
    rows = rows.filter(r => r.kind !== 'discover');
    refresh();
    const i = rows.findIndex(r => r.id === keep);
    if (i >= 0) select(i);
    if (!hasKey() && !store.addons().length && !builtin.ready().length) start();
    else if (!shown) { const r = rows.find(x => itemsOf(x).length); if (r) show(itemsOf(r)[0], r); else if (!hasKey()) welcome(); }
  }
  function start() {
    welcome();
    // Pripravené riadky tu nie sú na obrazovke, výber na nich nesmie skončiť.
    rows = [];
    at = 0;
    rowsBox.replaceChildren(h('div.row', {}, h('h2', {}, 'Začnite prenosom z iPhonu'), h('div.track', {}, btn('Preniesť z iPhonu', 'phone', () => go('transfer'), 'main'), btn('Zadať ručne', 'gear', () => go('settings')))));
    pager.hidden = true;
  }

  screen.cleanup(store.onChange(what => {
    if (what === 'plans' || what === 'all') drawPlan();
    if (['settings', 'speed', 'plans', 'reports'].includes(what)) return;
    if (what === 'addons') pages.clear();
    dirty = true;
    if (!el.inert) setTimeout(() => dirty && draw());
  }));
  const loadNews = () => {
    newEpisodes().then(n => { if (JSON.stringify(n) !== JSON.stringify(news)) { news = n; if (!isList()) refresh(); } });
    // Kreslí sa znova len vtedy, keď má z obrazovky niečo zmiznúť.
    tmdb.identify().then(isNew => {
      if (!isNew || !store.settings().hideWatched || !(isList() ? drawn.items : rows.flatMap(r => r.catalog || r.kind === 'discover' ? r.items ?? [] : [])).some(tmdb.isSeen)) return;
      dirty = true;
      if (!el.inert) draw();
    });
  };
  screen.onshow = () => {
    full.hidden = !document.documentElement.requestFullscreen && !document.documentElement.webkitRequestFullscreen;
    // Čas beží: čo sa pred filmom ešte stihlo, po ňom už nemusí.
    if (chosen.until && isOver(chosen.until)) { change({ until: null }); loadNews(); return; }
    if (dirty || isList() && discover(chosen) !== drawn) { draw(); loadNews(); return; }
    // Poradie sa dá zmeniť aj v celom zozname.
    const local = rows.find(r => r.id === 'local');
    if (local?.isFilled && local.sort !== localSort()) { shown = null; fillRow(local); }
  };
  draw();
  drawPlan();
  loadNews();
  el.addEventListener('wheel', e => { if (!isList() && Math.abs(e.deltaY) > 20 && Date.now() - wheeled > 350) { wheeled = Date.now(); select(at + Math.sign(e.deltaY)); } }, { passive: true });
  let wheeled = 0;
});

// MARK: Katalógy addonov

const pages = new Map();
/** Prvá strana katalógu; null, keď addon neodpovedal. */
async function catalog(c) {
  const known = pages.get(c.id);
  if (known?.items && Date.now() - known.t < 30 * 60_000) return known.items;
  const r = await addons.catalogPage(c.addon, c.cat).catch(() => null);
  if (!r) return null;
  const items = r.items.slice(0, 30);
  if (items.length) pages.set(c.id, { t: Date.now(), items });
  return items;
}
