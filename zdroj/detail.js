// Detail filmu alebo seriálu a zoznam zdrojov. Prenesené z DetailView.swift a StreamsView.swift.
import { timed } from './calm.js';
import { h, btn, round, icon, shelf, shelfOf, fillSlots, stage as makeStage, scroller, posterCard, personCard, videoCard, define, go, back, replace, spinner, toast, ask, nameSize, facts } from './ui.js';
import * as store from './store.js';
import * as addons from './addons.js';
import * as tmdb from './tmdb.js';
import * as sources from './sources.js';
import { open } from './home.js';
import { LANG, langBadge } from './rules.js';
import { MATCH } from './match.js';
import { endText, report, reasonLabel, REASONS } from './care.js';

const pause = ms => new Promise(r => setTimeout(r, ms));
export const resumeText = s => { const m = Math.max(1, Math.floor(s / 60)); return m >= 60 ? `Pokračovať od ${Math.floor(m / 60)}:${String(m % 60).padStart(2, '0')}` : `Pokračovať od ${m}. minúty`; };
export const fullTitle = t => [t.localName ?? addons.namesOf(t.metaId, t.name).titles[0], t.season != null && t.episode != null && `S${t.season}E${t.episode}`].filter(Boolean).join(' · ');

define('detail', (el, { title, season, episode }, screen) => {
  let T = title, id = tmdb.imdbOf(title), meta = null, info = tmdb.knownInfo(title), link = null, isLinking = true, seasonShown = season ?? null, waitingPlay = null;
  let best = null, state = 'unknown', stopWatch = null, searched = null, isGone = false;
  screen.cleanup(() => { isGone = true; stopWatch?.(); });

  const pic = makeStage(el), hero = h('div.hero'), parts = h('div.parts');
  scroller(el, hero, parts);
  el.append(round('back', 'Späť', back, 'back'));

  const name = h('div'), second = h('div.second'), factsBox = h('div'), about = h('div.about'), sound = h('div.sound'), ends = h('span.ends'), actions = h('div.actions');
  hero.append(h('div', {}, name, second), factsBox, about, sound, actions);
  const episodesBox = h('div.part'), more = h('div');
  parts.append(episodesBox, more);

  const videos = () => meta?.videos ?? [], isSeries = () => T.type === 'series' && videos().length > 0;
  const today = tmdb.today();

  // MARK: Čo sa pustí

  function resumeEpisode() {
    const p = store.lastOf(id), last = p && videos().find(v => v.id === p.videoId);
    if (!last || !store.isDone(p)) return last;
    const n = sources.nextEpisode(last.season, last.episode, videos());
    return n ? videos().find(v => v.id === n.videoId) ?? last : last;
  }
  const at = (s, e) => videos().find(v => v.season === s && v.episode === e);
  const askedEpisode = () => season != null ? at(season, episode) : link?.episode != null ? at(link.season, link.episode) : null;
  const mainEpisode = () => (season != null ? askedEpisode() : null) ?? resumeEpisode() ?? askedEpisode()
    ?? videos().filter(v => v.season > 0).sort((a, b) => a.season - b.season || a.episode - b.episode)[0];
  const waits = v => sources.upcoming(videos().filter(x => x.season === v.season), today).has(v.id);

  function target(v) {
    // Položka z katalógu epizód, ktorú sa nepodarilo prepojiť so seriálom, je sama jednou časťou.
    const raw = meta?.name || T.raw || T.original || T.name, part = v ? null : addons.episodeIn(raw), year = parseInt(meta?.releaseInfo ?? '') || info?.year || T.year || null;
    return { metaId: id, type: T.type, name: raw, poster: meta?.poster ?? T.poster ?? info?.poster ?? null, videoId: v?.id ?? id, season: v?.season ?? part?.season ?? null,
             episode: v?.episode ?? part?.episode ?? null, year, localName: info?.name ?? (T.tmdb ? T.name : null), next: v ? sources.nextEpisode(v.season, v.episode, videos()) : null };
  }
  const main = () => { if (!id) return null; if (T.type === 'series') { const v = mainEpisode(); return v ? target(v) : isSeries() ? null : target(null); } return target(null); };

  function play({ fromStart = false, list = false, video } = {}) {
    if (isLinking) { waitingPlay = { fromStart, list }; draw(); return; }
    waitingPlay = null;
    if (!id) { toast('Titul sa nepodarilo prepojiť (chýba IMDb ID).'); return; }
    const v = video ?? (isSeries() ? mainEpisode() : null);
    if (T.type === 'series' && !v && !addons.episodeIn(meta?.name ?? T.raw ?? '')) { toast('Zoznam častí sa nepodarilo načítať.'); return; }
    go(list ? 'sources' : 'player', { target: target(v), fromStart });
  }

  // MARK: Kreslenie

  function draw() {
    const isIMDb = (meta?.id ?? id)?.startsWith('tt');
    const shown = tmdb.filled({ ...T, runtime: T.runtime ?? tmdb.minutes(meta?.runtime), overview: T.overview ?? meta?.description, year: T.year ?? (parseInt(meta?.releaseInfo ?? '') || null),
                                rating: T.rating ?? (isIMDb ? null : tmdb.ratingValue(meta?.imdbRating, true)), imdbRating: T.imdbRating ?? (isIMDb ? tmdb.ratingValue(meta?.imdbRating) : null), addonGenres: T.addonGenres ?? meta?.genres }, info);
    name.replaceChildren(h('div.name', { style: `font-size:${nameSize(shown.name, 1.26)}` }, shown.name));
    const other = [info?.names?.at(-1), T.original, meta?.name].filter(Boolean).find(n => addons.plain(n) !== addons.plain(shown.name) && !addons.parseName(n).titles.some(x => addons.plain(x) === addons.plain(shown.name)));
    second.textContent = other ? addons.namesOf(id, other).titles.at(-1) : '';
    second.hidden = !second.textContent;
    factsBox.replaceChildren(facts(shown, { limit: 3, years: T.type === 'series' ? meta?.releaseInfo : null }));
    about.textContent = shown.overview ?? '';
    drawActions();
  }
  /** Kedy by sa skončilo to, čo pustí hlavné tlačidlo. Addon pri seriáli uvádza dĺžku jednej časti. */
  function drawEnd() {
    const m = main(), p = m && store.resumeAt(m.videoId) > 0 && store.progressOf(m.videoId), minutes = isSeries() ? tmdb.minutes(meta?.runtime) : T.type === 'movie' ? info?.runtime ?? T.runtime ?? tmdb.minutes(meta?.runtime) : null;
    ends.textContent = endText(p ? p.duration - p.position : minutes * 60) ?? '';
  }
  const clock = setInterval(drawEnd, 20_000);
  screen.cleanup(() => clearInterval(clock));
  const soundText = () => ({ unknown: '', searching: 'Hľadám zdroje…', found: best && sources.headline(best, info?.language), others: 'Nájdené zdroje nie sú isté, vyberte zo zoznamu',
                             none: sources.searched().length ? 'Zatiaľ bez zdrojov' : 'Chýba addon so zdrojmi, pridajte ho v nastaveniach' }[state]);
  function drawActions() {
    const m = main(), position = m ? store.resumeAt(m.videoId) : 0, saved = store.isSaved(id);
    const label = isSeries() ? resumeEpisode() && season == null ? `Pokračovať S${m.season}E${m.episode}` : m?.episode != null && (season != null || link?.episode != null) ? `Prehrať S${m.season}E${m.episode}` : 'Prehrať' : position > 0 ? resumeText(position) : 'Prehrať';
    const text = soundText();
    sound.replaceChildren(ends, ...(text ? [icon('sound'), text] : []));
    drawEnd();
    actions.replaceChildren(waitingPlay ? h('button.btn.main', { disabled: true }, h('div.spin'), 'Pripravujem…') : btn(label, 'play', () => play(), 'main'));
    if (position > 0) actions.append(btn('Od začiatku', 'again', () => play({ fromStart: true })));
    actions.append(btn('Zdroje', 'lines', () => play({ list: true })));
    if (id) actions.append(btn(saved ? 'V zozname' : 'Do zoznamu', saved ? 'check' : 'plus', () => {
      store.toggleSaved({ id, type: T.type, name: info?.name ?? T.name, poster: T.poster ?? info?.poster ?? meta?.poster ?? null, year: info?.year ?? T.year ?? null });
      drawActions();
    }));
  }
  function drawEpisodes() {
    episodesBox.hidden = !isSeries();
    if (!isSeries()) return;
    const seasons = [...new Set(videos().map(v => v.season))].sort((a, b) => a - b), m = mainEpisode();
    seasonShown ??= m?.season ?? seasons.find(s => s > 0) ?? seasons[0];
    const eps = videos().filter(v => v.season === seasonShown).sort((a, b) => a.episode - b.episode), soon = sources.upcoming(eps, today);
    const chips = seasons.length > 1 && shelf(seasons.map(s => h('button.chip', { class: s === seasonShown ? 'on' : '', onclick: () => { seasonShown = s; drawEpisodes(); } }, s === 0 ? 'Špeciály' : `Séria ${s}`)), { cls: 'chipshelf' });
    const place = eps.map(() => h('div.episode')), fill = (slot, k) => {
      const v = eps[k], p = store.progressOf(v.id), wait = soon.has(v.id), airs = soon.get(v.id);
      const start = async () => {
        if (wait && !await ask('Táto časť ešte nevyšla', airs ? `Vysiela sa ${airs}.` : 'Dátum vysielania zatiaľ nie je známy.', [[false, 'Zavrieť'], [true, 'Hľadať aj tak']])) return;
        play({ video: v });
      };
      const c = videoCard(v.thumbnail, `${v.episode}`, start, p ? store.fraction(p) : 0, store.isWatched(v.id));
      c.append(h('div.tools', {}, p && !store.isDone(p) && round('again', 'Od začiatku', () => play({ video: v, fromStart: true })), round('lines', 'Vybrať zdroj', () => play({ video: v, list: true }))));
      slot.classList.toggle('waits', wait);
      slot.append(c, h('div.under', {}, h('b', {}, `${v.episode}. ${v.title ?? `Časť ${v.episode}`}`), wait ? h('p', {}, airs ? `Vysiela sa ${airs}` : 'Dátum zatiaľ nie je známy') : v.overview && h('p', {}, v.overview)));
    };
    const row = shelf(place), oldChips = episodesBox.querySelector('.chipshelf .track')?.scrollLeft;
    episodesBox.replaceChildren(...[h('h2', {}, 'Časti'), chips, row].filter(Boolean));
    if (chips) { const on = chips.querySelector('.on'); chips.track.scrollLeft = oldChips ?? Math.max(0, on.offsetLeft - chips.track.clientWidth / 2); }
    const i = m?.season === seasonShown ? eps.findIndex(v => v.id === m.id) : 0;
    timed('časti seriálu', () => fillSlots(place, fill, Math.max(0, i)));
    if (i > 0) row.track.scrollLeft = place[i].offsetLeft - place[0].offsetLeft;
  }

  // MARK: Načítanie

  async function load() {
    if (T.tmdb && !id) id = await tmdb.resolveIMDb(T);
    if (isGone) return;
    if (id?.startsWith('tt')) {
      meta = await addons.meta(T.type, id);
    } else if (id) {
      // Titul zo Sosáča: s IMDb ID má detail všetko ako ostatné filmy, bez neho aspoň to, čo vie Sosáč.
      const own = addons.meta(T.type, id), found = await addons.within(8, tmdb.link(T));
      const full = found && await addons.meta(T.type, found.imdb);
      if (found && (T.type === 'movie' || full)) {
        store.adopt(id, found, T.original && T.original !== T.name ? [T.name, T.original] : [T.name]);
        link = found; id = found.imdb; meta = full;
      } else meta = await own;
    }
    if (isGone) return;
    isLinking = false;
    draw();
    await new Promise(r => setTimeout(r));
    if (isGone) return;
    drawEpisodes();
    if (waitingPlay) play(waitingPlay);
  }
  async function loadInfo() {
    const known = info;
    info = await tmdb.info(title) ?? known;
    if (isGone) return;
    if (info !== known) { if (!tmdb.filled(T, known).wide || tmdb.filled(T, known).wide !== info.wide) pic.show(tmdb.filled(T, info)); draw(); }
    tmdb.loadRating(info).then(isNew => { if (isNew && !isGone) draw(); });
    const f = info?.tmdb ? { tmdb: info.tmdb, isMovie: info.type === 'movie' } : null;
    if (!f) return;
    const a = await tmdb.around(f.tmdb, f.isMovie).catch(() => null);
    if (!a || isGone) return;
    const row = (head, items, make) => items.length && h('div.part', {}, h('h2', {}, head), shelfOf(items, make));
    const poster = t => posterCard(t, { onopen: () => open(t) });
    more.replaceChildren(...[a.series && row(a.series.name ?? 'Zo série', a.series.items, poster), row('Podobné filmy', a.similar, poster),
      row('Herci a tvorcovia', a.people, p => personCard(p, () => go('person', { person: p })))].filter(Boolean));
  }

  /** Zdroje sa hľadajú vopred, aby ich „Prehrať“ už malo pripravené. */
  async function findSources() {
    if (isGone || isLinking) return;
    const m = main(), key = m && m.videoId + m.localName + m.year;
    if (!m || isSeries() && waits(mainEpisode())) return;
    if (searched === key) return;
    searched = key; best = null; state = 'searching'; drawActions();
    await pause(400);
    if (isGone || searched !== key) return;
    const hint = store.hintFor(m);
    stopWatch?.();
    stopWatch = sources.searchFor(m).watch(s => {
      const b = sources.pick(s.streams, hint);
      // Po prvej odpovedi sa ešte môže nájsť lepší. Lepší než slovenský nie.
      if (b && (s.isDone || s.isLate || b.lang === LANG.sk)) { best = b; state = 'found'; } else if (s.isDone && !b) {
        const r = s.streams;
        state = r.items.length || r.unsure.length || r.others.length || r.cannot.length || r.reported.length ? 'others' : 'none';
      } else return;
      drawActions();
    });
  }

  pic.show(tmdb.filled(T, info));
  draw();
  more.replaceChildren(h('div.part', {}, h('div', { style: 'padding:0 var(--edge)' }, spinner('Načítavam…'))));
  const ready = load(), known = loadInfo().catch(() => {});
  // Zdroje sa hľadajú, až keď sú známe všetky názvy, na podobné filmy nečakajú.
  Promise.all([ready, addons.within(8, tmdb.info(title))]).then(findSources);
  Promise.all([ready, known]).then(() => { if (!isGone && !more.querySelector('.shelf')) more.replaceChildren(); });

  let first = true;
  screen.onshow = () => { if (first) { first = false; return; } if (!isLinking) { season = episode = undefined; drawActions(); drawEpisodes(); findSources(); } };
});

// MARK: Zoznam zdrojov

define('sources', (el, { target, fromStart, note }, screen) => {
  const box = h('div.page'), head = h('div'), listBox = h('div');
  let showsOthers = false, showsSD = false, showsReported = false, search = null, stop = null;
  box.append(head, listBox);
  scroller(el, box);
  el.append(round('back', 'Späť', back, 'back'));
  screen.cleanup(() => stop?.());
  const isSeries = target.type === 'series', kind = isSeries ? 'časti a seriály' : 'filmy';
  async function change(s, reason) { report(target.videoId, s.identity, reason); search.rerank(); if (!search.streams.reported.length) showsReported = false; draw(search); }
  async function choose(s) {
    const r = await ask('Čo je na súbore zlé?', `${sources.summary(s)}. Kino ho pri tomto titule už neponúkne, v zozname zdrojov sa bude dať vrátiť.`, [...REASONS.map(r => [r, reasonLabel(r, isSeries)]), [null, 'Zrušiť']]);
    if (r) change(s, r);
  }
  const line = s => h('div.pair', {}, source(s), s.reason ? round('again', 'Vrátiť medzi zdroje', () => change(s, null)) : round('flag', 'Nahlásiť zlý súbor', () => choose(s)));
  const source = s => h('button.line', { onclick: () => go('player', { target, fromStart, source: s }) },
    h('div.badge', { class: s.lang === LANG.unknown ? 'none' : '' }, langBadge(s.lang) ?? '?'),
    h('div', {}, h('b', { class: s.cinema || s.risk || s.isHeavy || s.reason ? 'orange' : '' }, (s.reason ? reasonLabel(s.reason, isSeries) + ' · ' : '') + sources.summary(s) + (s.risk === 1 ? ' · možno bez zvuku' : s.risk === 2 ? ' · projektor ho asi neprehrá' : '') + (s.isHeavy ? ' · môže sa sekať' : '')), h('span.sub', {}, s.text)), h('span.dim.tiny', {}, s.addon));
  const group = (title, items, text) => items.length ? [h('h2', {}, title), text && h('p.dim', {}, text), h('div.lines', {}, items.map(line))] : [];

  function draw(s) {
    const r = s.streams, nothing = !r.items.length && !r.unsure.length;
    const empty = r.reported.length ? 'Ostali len súbory, ktoré ste nahlásili.' : r.tooBig ? 'Našli sa len zdroje v 4K alebo súbory od 20 GB, tie sa nezobrazujú.' : r.others.length
      ? isSeries ? 'Túto časť zatiaľ addony nemajú. Našli sa len iné s podobným názvom.' : 'Tento film zatiaľ addony nemajú. Našli sa len iné s podobným názvom.'
      : sources.searched().length ? 'Žiadne zdroje v slovenčine, češtine ani angličtine.' : 'Chýba addon so zdrojmi. Preneste addony z iPhonu v nastaveniach.';
    listBox.replaceChildren(...[
      !s.isDone && spinner(r.items.length ? 'Hľadám ďalšie zdroje…' : 'Hľadám zdroje…'),
      ...(r.items.length ? [h('div.lines', {}, r.items.map(line))] : []),
      s.isDone && nothing && h('p', {}, empty),
      ...group(isSeries ? 'Možno iný seriál' : 'Možno iný film', r.unsure, 'Z názvu súboru sa nedá určiť, či ide o tento titul.'),
      ...(s.isDone ? group('Tieto projektor asi neprehrá', r.cannot, 'Majú zvuk DTS alebo starší formát. Vyskúšať ich môžete.') : []),
      r.hiddenSD.length && h('p', { style: 'margin-top:.4rem' }, btn(showsSD ? 'Skryť zdroje v SD' : `Zobraziť zdroje v SD (${r.hiddenSD.length})`, 'lines', () => { showsSD = !showsSD; draw(s); })),
      ...(showsSD ? group('Nižšia kvalita', r.hiddenSD) : []),
      r.others.length && h('p', { style: 'margin-top:.3rem' }, btn(showsOthers ? `Skryť iné ${kind}` : `Zobraziť iné ${kind} (${r.others.length})`, 'lines', () => { showsOthers = !showsOthers; draw(s); })),
      ...(showsOthers ? group(`Iné ${kind}`, r.others) : []),
      s.isDone && r.reported.length && h('p', { style: 'margin-top:.3rem' }, btn(showsReported ? 'Skryť nahlásené súbory' : `Nahlásené súbory (${r.reported.length})`, 'flag', () => { showsReported = !showsReported; draw(s); })),
      ...(showsReported ? group('Nahlásené súbory', r.reported) : []),
      s.isDone && sources.hiddenNote(r) && h('p.dim.tiny', { style: 'margin-top:.4rem' }, sources.hiddenNote(r)),
      s.isDone && s.notes.length > 0 && h('p.dim.tiny', {}, s.notes.join(' · ')),
      s.isDone && h('p', { style: 'margin-top:.3rem' }, btn('Hľadať znova', 'again', () => run(true))),
    ].filter(x => x instanceof Element));
  }
  function run(fresh) { stop?.(); search = sources.searchFor(target, fresh); stop = search.watch(draw); }
  head.replaceChildren(h('h1', {}, fullTitle(target)), ...(note ? [h('p.error', { style: 'margin-bottom:.3rem' }, note)] : []));
  run(false);
});
