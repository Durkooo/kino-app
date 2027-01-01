// Prehrávač: vlastné ovládanie cez kurzor, titulky, pokračovanie, náhradné zdroje a ďalšia časť. Podľa PlayerRouter.swift.
import { h, btn, round, icon, define, go, back, replace, toast, enterFull, leaveFull, isFull, setKeys, isApp, focus } from './ui.js';
import * as store from './store.js';
import * as addons from './addons.js';
import * as sources from './sources.js';
import * as builtin from './builtin.js';
import * as care from './care.js';
import { LANG, langBadge, wantsSubtitles } from './rules.js';
import { fullTitle } from './detail.js';
import { SIZES, PLACES } from './pages.js';
import { JumpBack } from './jump.js';
import * as night from './night.js';
import * as tmdb from './tmdb.js';

export const clock = s => { s = Math.max(0, Math.floor(s || 0)); const p = n => String(n).padStart(2, '0'), H = Math.floor(s / 3600), m = Math.floor(s / 60) % 60; return H ? `${H}:${p(m)}:${p(s % 60)}` : `${m}:${p(s % 60)}`; };
/** Zdroj, ktorý sa za tento čas nespustí, sa nahradí iným. */
const START_LIMIT = 25_000, STALL_LIMIT = 20_000;
/** Zvuk cez úpravu na tomto zariadení neprešiel, ďalšie filmy to už neskúšajú. */
let isNightBroken = false;

define('player', (el, { target, fromStart, source: asked, automatic = 0, sizeLimit = null }, screen) => {
  screen.leavesWithFull = true;
  const wantsFull = store.settings().fullscreen, enters = wantsFull && !isFull();
  if (enters) enterFull();

  const makeVideo = () => h('video', { playsInline: true, preload: 'auto', disablePictureInPicture: true }), subs = h('div.subs'), handlers = [];
  let video = makeVideo(), sound = null;
  /** Udalosti videa. Starý prvok sa po výmene už neozve. */
  const on = (name, f) => { const own = e => { if (e.target === video) f(e); }; handlers.push([name, own]); video.addEventListener(name, own); };
  /** Zvuk raz zapojený do úpravy sa od videa odpojiť nedá, iný súbor preto potrebuje nový prvok. */
  function renewVideo() {
    const old = video;
    video = makeVideo();
    for (const [name, f] of handlers) video.addEventListener(name, f);
    sound?.close(); sound = null;
    old.pause(); old.removeAttribute('src'); old.load();
    old.replaceWith(video);
  }
  let current = null, position = asked || !fromStart ? store.resumeAt(target.videoId) : 0, hasStarted = false, isGone = false, next = target.next ?? null, search = null, stop = null;
  if (fromStart) position = 0;
  const failover = new sources.Failover(), isSeries = target.type === 'series';
  /** Kam bolo video dopozerané pred otvorením, ak by sa v ňom ukázal iný film. */
  const before = store.progressOf(target.videoId) ? { ...store.progressOf(target.videoId) } : null;
  const describe = s => [langBadge(s.lang), sources.summary(s), s.addon].filter(Boolean).join(' · '), { log } = care;
  log.begin(fullTitle(target));
  el.append(video, subs);

  // MARK: Ovládanie na obrazovke

  const waitText = h('p'), wait = h('div.pwait');
  const spin = h('div.spin.big');
  const say = text => { wait.classList.remove('asks'); if (!spin.isConnected) wait.replaceChildren(spin, waitText); wait.hidden = text == null; waitText.textContent = text ?? ''; };
  const play = h('button.round.big', { onclick: () => toggle() });
  const now = h('span', {}, '0:00'), left = h('span', {}, ''), bar = h('i.now'), buffered = h('i'), tip = h('output');
  const seek = h('div.seek', { tabIndex: 0, role: 'slider', ariaLabel: 'Miesto vo filme' }, h('div.rail', {}, buffered, bar), tip);
  const about = h('span'), nextButton = btn('Ďalšia časť', 'skip', () => playNext(false)), subButton = btn('Titulky', 'text', () => panel ? closePanel() : openSubtitles()), ends = h('div.ends');
  const returnButton = h('button.btn', { hidden: true, onclick: () => { const t = jumps.offer(); jumps.clear(); if (t != null) seekTo(t, false); drawReturn(); } }), nightButton = btn('Pokojný zvuk', 'moon', toggleNight);
  const controls = h('div.controls', {},
    h('div.ptop', {}, round('back', 'Späť', back), h('div', {}, h('b', {}, fullTitle(target)), about), ends),
    h('div.pmid', {}, h('button.round', { onclick: () => jump(-10), title: 'O 10 sekúnd späť', ariaLabel: 'O 10 sekúnd späť' }, h('b', { style: 'font-size:.36rem' }, '−10')), play,
      h('button.round', { onclick: () => jump(10), title: 'O 10 sekúnd ďalej', ariaLabel: 'O 10 sekúnd ďalej' }, h('b', { style: 'font-size:.36rem' }, '+10'))),
    h('div.pbot', {}, h('div.time', {}, now, seek, left),
      h('div.pbtns', {}, returnButton, btn('Od začiatku', 'again', () => { seekTo(0); video.play().catch(() => {}); }), subButton, nightButton, btn('Iný zdroj', 'lines', () => { save(); replace('sources', { target }); }), btn('Problém', 'flag', () => panel ? closePanel() : openProblem()), nextButton)));
  el.append(wait, controls);
  nextButton.hidden = !next;

  let idleTimer, shownAt = 0;
  const isIdle = () => el.classList.contains('idle');
  function wake() {
    if (isIdle()) { shownAt = Date.now(); el.classList.remove('idle'); }
    clearTimeout(idleTimer);
    idleTimer = setTimeout(() => { if (!video.paused && !panel && hasStarted) sleep(); else wake(); }, 3500);
  }
  function sleep() { clearTimeout(idleTimer); el.classList.add('idle'); if (el.contains(document.activeElement)) document.activeElement.blur(); }
  el.addEventListener('mousemove', e => { if (e.movementX || e.movementY || !isIdle()) wake(); });
  el.addEventListener('click', e => {
    // Tlačidlo Späť mohlo celú obrazovku zavrieť spolu s ponukou titulkov.
    if (wantsFull && !e.target.closest('.back, .ptop')) enterFull();
    if (e.target.closest('button, .seek, .panel, .nextcard, .ask')) { wake(); return; }
    touched();
    if (panel) { closePanel(); return; }
    // Klik do obrazu ponuku ukáže, druhý ju skryje.
    if (isIdle()) wake(); else if (Date.now() - shownAt > 500 && !video.paused) sleep();
  });

  // MARK: Zdroj

  function choose() {
    say('Hľadám zdroje…');
    search = sources.searchFor(target);
    const hint = store.hintFor(target);
    stop?.();
    if (asked) { use(asked); return; }
    let chosen = false;
    stop = search.watch(s => {
      if (chosen || isGone) return;
      let best = sources.pick(s.streams, hint);
      // Predošlá časť sa sekala, na tomto pripojení treba menší súbor.
      if (best && sizeLimit && best.size > sizeLimit) best = care.smaller(sources.poolOf(s.streams, best.match), best) ?? best;
      if (best && (s.isDone || s.isLate || best.lang === LANG.sk || sources.isCloseMatch(s.streams, hint))) { chosen = true; use(best); return; }
      if (s.isDone && !best) { chosen = true; replace('sources', { target, fromStart, note: s.streams.unsure.length || s.streams.others.length || s.streams.cannot.length ? 'Zdroj sa nedal vybrať automaticky, vyberte ho zo zoznamu.' : null }); }
    });
  }
  let startTimer, stallTimer, retried = 0, playedFor = 0, reason = null, asking = null;
  async function use(s, isFresh = false) {
    current = s;
    hasStarted = false;
    about.textContent = describe(s);
    log.add(`${describe(s)} · ${s.filename ?? s.label}`);
    watch = new care.StutterWatch(); startedAt = Date.now(); isLogged = false;
    closeSmaller();
    say(`Spúšťam ${fullTitle(target)}…`);
    clearTimeout(startTimer);
    startTimer = setTimeout(() => failed('čas'), START_LIMIT);
    // Bez vlastného hľadania by pri ručne zvolenom zdroji nebola náhrada.
    search ??= sources.searchFor(target);
    let url = s.url;
    const owner = builtin.ownerOf(url);
    if (owner) {
      const mine = {};
      asking = mine;
      try { url = await owner.linkTo(url, isFresh); } catch (e) {
        if (asking !== mine || current !== s || isGone) return;
        reason = `${builtin.nameOf(owner)}: ${e.message}.`;
        log.add(reason);
        if (!e.isFile) failover.block(s);
        failed();
        return;
      }
      // Medzitým sa mohol zvoliť iný zdroj alebo vypršal čas.
      if (asking !== mine || current !== s || isGone) return;
    }
    let isOpen = false;
    if (store.settings().night && !isNightBroken && !plain.has(s.id)) {
      const mine = {};
      asking = mine;
      isOpen = await night.canRead(url);
      if (asking !== mine || current !== s || isGone) return;
      if (!isOpen) log.add('pokojný zvuk tento zdroj nedovolí');
    }
    asking = null;
    if (sound || video.crossOrigin) renewVideo();
    if (isOpen) { video.crossOrigin = 'anonymous'; try { sound = new night.NightSound(video); } catch { isNightBroken = true; renewVideo(); } }
    drawNight();
    video.src = url;
    video.load();
    video.play().catch(e => {
      // Bez kliknutia prehliadač zvuk nepustí; stačí stlačiť Prehrať.
      if (e.name === 'NotAllowedError' && current === s) { clearTimeout(startTimer); hasStarted = true; say(null); wake(); }
    });
    subtitlesFor(s);
  }
  function failed() {
    if (isGone || !current) return;
    clearTimeout(startTimer); clearTimeout(stallTimer);
    // Možno nejde len úprava zvuku, film bez nej áno.
    if (sound && !hasStarted) { plain.add(current.id); log.add('s pokojným zvukom sa nespustilo'); use(current, true); return; }
    log.add(`${hasStarted ? 'video vypadlo pri ' + clock(video.currentTime) : 'video sa nespustilo'}${video.error ? `, chyba ${video.error.code} ${video.error.message}` : ''}`);
    // Rozohraný zdroj dostane ešte jednu šancu: často vypadlo len spojenie.
    if (hasStarted && playedFor > 20 && retried < 2) { retried++; toast('Spojenie vypadlo, pokračujem.'); use(current, true); return; }
    failover.failed(current);
    const why = reason;
    reason = null;
    change('Zdroj nejde, hľadám náhradný…', 'Náhradný zdroj', why);
  }
  /** Nájde a pustí iný súbor, než je tento. */
  function change(text, label, why = null, title) {
    const lang = current.lang, match = current.match;
    let done = false;
    asking = null;
    video.removeAttribute('src');
    video.load();
    say(text);
    stop?.();
    stop = search.watch(s => {
      if (done || isGone) return;
      const other = failover.exhausted ? null : failover.next(sources.poolOf(s.streams, match), lang);
      if (other) { done = true; retried = 0; toast(`${why ? why + ' ' : ''}${label}: ${describe(other)}`); use(other); return; }
      if (s.isDone || failover.exhausted) { done = true; giveUp(why, title); }
    });
  }
  function giveUp(why, title = 'Skúšané zdroje sa nedajú prehrať.') {
    log.add('iný súbor sa nenašiel');
    current = null;
    wake();
    wait.hidden = false; wait.classList.add('asks');
    wait.replaceChildren(h('p', {}, title), h('p.dim', {}, why ?? 'Skontrolujte internet a skúste to znova, alebo vyberte iný zdroj zo zoznamu.'),
      h('div.inline', { style: 'pointer-events:auto' }, btn('Skúsiť znova', 'again', () => replace('player', { target })), btn('Zoznam zdrojov', 'lines', () => replace('sources', { target })), btn('Správa o chybe', 'info', () => replace('report'))));
  }

  // MARK: Pokojný zvuk v noci

  /** Súbory, pri ktorých sa zvuk upraviť nedal. */
  const plain = new Set();
  function drawNight() { nightButton.classList.toggle('on', !!sound?.isOn); nightButton.ariaPressed = String(!!sound?.isOn); }
  async function toggleNight() {
    const wants = !sound?.isOn;
    store.setSetting('night', wants);
    if (sound) { sound.set(wants); drawNight(); toast(wants ? 'Pokojný zvuk je zapnutý.' : 'Pokojný zvuk je vypnutý.'); return; }
    if (!current || !hasStarted || !video.currentSrc) return;
    const s = current;
    say('Upravujem zvuk…');
    plain.delete(s.id); isNightBroken = false;
    const isOpen = await night.canRead(video.currentSrc);
    if (isGone || current !== s) return;
    if (!isOpen) { say(null); toast('Pri tomto zdroji sa zvuk upraviť nedá. Skúste iný zdroj, nastavenie si Kino pamätá.', 6); return; }
    // Video sa musí načítať znova, pokračuje od toho istého miesta.
    save();
    use(s, true);
  }
  /** Niektoré zariadenia zvuk do úpravy nepustia a film by ostal nemý. */
  function listen() {
    if (!sound || sound.heard || store.read('nightWorks', false)) return;
    sound.listen(500);
    if (sound.heard) { store.write('nightWorks', true); return; }
    if (sound.silent < 12_000) return;
    isNightBroken = true;
    log.add('pokojný zvuk bol nemý, vypína sa');
    toast('Tento projektor zvuk filmu upraviť nedovolí.', 5);
    use(current, true);
  }

  // MARK: Zlý alebo priveľký súbor

  let watch = new care.StutterWatch(), startedAt = 0, isLogged = false, tickTime = null, smallCard = null;
  const offered = new Set();
  const pulse = setInterval(() => {
    ends.textContent = care.endText(length() - video.currentTime) ?? '';
    drawReturn();
    if (!current || !hasStarted) return;
    const t = video.currentTime, isMoving = t !== tickTime;
    tickTime = t;
    if (isMoving && !isLogged) { isLogged = true; log.add(`hrá po ${Math.round((Date.now() - startedAt) / 1000)} s: ${video.videoWidth}×${video.videoHeight}, dĺžka ${clock(length())}`); }
    if (video.paused || video.seeking || video.ended || document.visibilityState === 'hidden') { watch.interrupted(); return; }
    if (isMoving) listen();
    if (!current || !watch.tick(isMoving, video.readyState < 3) || offered.has(current.id)) return;
    offered.add(current.id);
    log.add(`seká sa pri ${clock(t)}: ${watch.summary}`);
    offerSmaller();
  }, 500);
  /** Menší súbor v rovnakom jazyku. Na pomalšie addony sa chvíľu počká. */
  async function findSmaller() {
    const s = current, pick = () => care.smaller(sources.poolOf(search.streams, s.match), s, x => x.identity !== s.identity && failover.isFresh(x));
    let found = pick();
    for (let i = 0; !found && !search.isDone && i < 20; i++) { await new Promise(r => setTimeout(r, 500)); found = pick(); }
    return isGone || current !== s ? null : found;
  }
  const closeSmaller = () => { smallCard?.remove(); smallCard = null; };
  async function offerSmaller() {
    const s = current, found = await findSmaller();
    if (isGone || current !== s || nextCard) return;
    if (!found) { toast('Film sa seká. Menší súbor v rovnakom jazyku sa nenašiel.', 5); return; }
    const mine = smallCard = h('div.nextcard', {}, h('b', {}, 'Film sa seká'), h('span.dim', {}, 'Menší súbor bude pokračovať od tohto miesta:', h('br'), describe(found)),
      h('div.inline', {}, btn('Prepnúť', 'down', () => takeSmaller(found), 'main'), btn('Nechať tento', 'close', closeSmaller)));
    el.append(mine);
    setTimeout(() => { if (smallCard === mine) closeSmaller(); }, 25_000);
  }
  function takeSmaller(s) {
    save();
    log.add(`prechod na menší súbor pri ${clock(position)}`);
    if (current.size) sizeLimit = current.size * 0.8;
    retried = 0;
    toast('Menší súbor: ' + describe(s));
    video.removeAttribute('src');
    video.load();
    use(s);
  }
  async function askSmaller() {
    say('Hľadám menší súbor…');
    const s = current, found = await findSmaller();
    if (isGone || current !== s) return;
    say(null);
    if (found) takeSmaller(found); else toast('Menší súbor v rovnakom jazyku sa nenašiel.');
  }
  /** Súbor sa pri tomto titule už neponúkne, hneď sa pustí iný. */
  async function report(why) {
    // Za titulky z internetu súbor nemôže, stačí skúsiť ďalšie.
    if (why === 'subtitles' && chosenSub) { nextSubtitles(); return; }
    if (!current) return;
    log.add(`nahlásené: ${care.reasonLabel(why, isSeries).toLowerCase()}, pri ${clock(video.currentTime)}`);
    failover.skip(current);
    if (why === 'title') {
      // Ak sa ten istý súbor pozeral už minule, aj uložená pozícia je z iného filmu.
      const old = before?.source?.label === current.label && before.source.addon === current.addon ? null : before;
      hasStarted = false;
      store.undo(target, old);
      position = store.resumeAt(target.videoId);
    } else save();
    care.report(target.videoId, current.identity, why);
    search.rerank();
    change('Súbor je nahlásený, hľadám iný…', 'Iný súbor', null, 'Iný vhodný súbor sa nenašiel.');
  }
  function openProblem() {
    if (!current) return;
    const option = (name, f) => h('button.opt', { onclick: () => { closePanel(); f(); } }, name);
    panel = h('div.panel', {}, h('h3', {}, 'Film sa seká'), option('Nájsť menší súbor', askSmaller),
      h('h3', {}, 'Nahlásiť súbor, Kino ho už neponúkne'), ...care.REASONS.map(r => option(care.reasonLabel(r, isSeries), () => report(r))));
    el.append(panel);
  }
  on('error', () => { if (current && video.getAttribute('src')) failed(); });
  on('loadedmetadata', () => { if (position > 1 && position < video.duration - 5) video.currentTime = position; });
  on('playing', () => {
    clearTimeout(startTimer); clearTimeout(stallTimer);
    say(null);
    if (!hasStarted) { hasStarted = true; wake(); }
  });
  on('waiting', () => {
    if (!hasStarted) return;
    say('');
    clearTimeout(stallTimer);
    stallTimer = setTimeout(failed, STALL_LIMIT);
  });
  on('canplay', () => { if (hasStarted) { say(null); clearTimeout(stallTimer); } });

  // MARK: Čas

  let lastSaved = 0, lastTime = null;
  const length = () => Number.isFinite(video.duration) ? video.duration : 0;
  function save() {
    if (!current || !hasStarted || !length()) return;
    lastSaved = Date.now();
    store.record(target, video.currentTime, length(), sources.hintOf(current), next);
  }
  on('timeupdate', () => {
    const t = video.currentTime, d = length();
    if (!hasStarted || !d) return;
    if (lastTime != null && t > lastTime && t - lastTime < 2) { playedFor += t - lastTime; if (playedFor > 20) { failover.played(); } }
    lastTime = t;
    position = t;
    if (!dragging) paint(t);
    if (Date.now() - lastSaved > 10_000) save();
    prepareNext(d - t);
    offerNext(d - t);
    if (d > 60 && t >= d * 0.9) prepareSequel();
    offerSequel(d - t);
  });
  function paint(t) {
    const d = length();
    now.textContent = clock(t); left.textContent = d ? '−' + clock(d - t) : '';
    bar.style.width = d ? t / d * 100 + '%' : 0;
    seek.ariaValueText = clock(t);
    const b = video.buffered, k = [...Array(b.length).keys()].find(i => b.start(i) <= t + 1 && b.end(i) >= t);
    buffered.style.width = d && k != null ? b.end(k) / d * 100 + '%' : 0;
  }
  const jumps = new JumpBack();
  function seekTo(t, isJump = true) {
    if (!length()) return;
    touched();
    watch.interrupted();
    const from = video.seeking ? position : video.currentTime;
    position = Math.max(0, Math.min(t, length() - 2));
    if (isJump) jumps.jumped(from, position);
    video.currentTime = position;
    lastTime = null;
    paint(position);
    drawSubtitle();
    drawReturn();
  }
  /** „Späť na 1:12:30“ po omylom preskočenom kuse filmu. */
  function drawReturn() {
    const t = jumps.offer(), text = t == null ? '' : `Späť na ${clock(t)}`;
    if (returnButton.dataset.text === text) return;
    returnButton.dataset.text = text;
    if (!text && document.activeElement === returnButton) focus(play);
    returnButton.hidden = !text;
    if (text) returnButton.replaceChildren(icon('again'), text);
  }
  // Viac stlačení za sebou sa sčíta, aj keď sa predošlé ešte nestihlo načítať.
  const jump = s => seekTo((video.seeking ? position : video.currentTime) + s);
  const toggle = () => { if (confirm) { confirm(); return; } touched(); if (video.paused) video.play().catch(() => {}); else video.pause(); };
  const pausedIcon = () => { play.replaceChildren(icon(video.paused ? 'play' : 'pause')); play.ariaLabel = video.paused ? 'Prehrať' : 'Pozastaviť'; if (video.paused) wake(); };
  on('play', pausedIcon);
  on('pause', () => { pausedIcon(); save(); });
  pausedIcon();
  let dragging = false;
  const timeAt = e => { const r = seek.getBoundingClientRect(); return Math.max(0, Math.min(1, (e.clientX - r.left) / r.width)) * length(); };
  seek.addEventListener('mousemove', e => { const r = seek.getBoundingClientRect(); tip.textContent = clock(timeAt(e)); tip.style.left = Math.max(0, Math.min(r.width, e.clientX - r.left)) + 'px'; if (dragging) paint(timeAt(e)); });
  seek.addEventListener('mousedown', () => { dragging = !!length(); });
  const drop = e => { if (dragging) { dragging = false; seekTo(timeAt(e)); } };
  addEventListener('mouseup', drop);

  // MARK: Ďalšia časť

  let nextCard = null, wantsNext = true, prepared = null, countdown;
  /** Čo spraví tlačidlo Prehrať na ovládači, kým je na obrazovke otázka alebo odpočet. */
  let confirm = null;
  /** Seriál, ktorý hrá sám, sa po troch častiach opýta, či ešte niekto pozerá. */
  let count = automatic;
  const touched = () => { count = 0; };
  if (target.type === 'series' && target.season != null) addons.meta('series', target.metaId).then(m => {
    if (isGone || !m?.videos) return;
    next = sources.nextEpisode(target.season, target.episode, m.videos);
    nextButton.hidden = !next;
  });
  const nextName = () => `S${next.season}E${next.episode}`;
  const nextTarget = () => ({ ...target, videoId: next.videoId, season: next.season, episode: next.episode, next: null });
  /** Posledné štyri minúty: nájdi zdroje ďalšej časti, aby na seba nadväzovali bez čakania. */
  function prepareNext(rest) {
    if (!next || !wantsNext || rest > 240 || prepared === next.videoId) return;
    prepared = next.videoId;
    sources.searchFor(nextTarget());
  }
  function offerNext(rest) {
    if (!next || !wantsNext || rest > 40 || rest < 1) { if (nextCard && rest > 45) { nextCard.remove(); nextCard = null; } return; }
    if (nextCard) return;
    closeSmaller();
    nextCard = h('div.nextcard', {}, h('b', {}, `Ďalšia časť ${nextName()}`), h('span.dim', {}, 'Spustí sa po skončení tejto časti'), h('div.inline', {}, btn('Pustiť hneď', 'play', () => playNext(false), 'main'), btn('Nepúšťať', 'close', () => { wantsNext = false; nextCard.remove(); nextCard = null; })));
    el.append(nextCard);
  }
  function playNext(isAutomatic) {
    if (!next) return;
    clearInterval(countdown);
    save();
    replace('player', { target: nextTarget(), automatic: isAutomatic ? count + 1 : 0, sizeLimit });
  }

  /** Ďalší diel filmu, ku ktorému je aj zdroj: { target, text } */
  let sequel = null, isSequelAsked = false, stopSequel = null, wantsSequel = true;
  async function prepareSequel() {
    if (isSeries || isSequelAsked || !current) return;
    isSequelAsked = true;
    const hint = sources.hintOf(current), t = await tmdb.sequel(target.metaId).catch(() => null);
    if (!t || isGone) return;
    stopSequel = sources.searchFor(t).watch(s => {
      const best = sources.pick(s.streams, hint);
      if (!sequel && best && (s.isDone || s.isLate || best.lang === LANG.sk)) sequel = { target: t, text: [t.year, describe(best)].filter(Boolean).join(' · ') };
    });
  }
  const playSequel = () => { save(); replace('player', { target: sequel.target }); };
  /** V závere filmu karta v rohu. Sama sa nič nepustí, film býva na celý večer. */
  function offerSequel(rest) {
    if (!sequel || !wantsSequel || nextCard || smallCard || rest > Math.min(300, length() * 0.05) || rest < 1) return;
    wantsSequel = false;
    const mine = nextCard = h('div.nextcard', {}, h('b', {}, `Ďalší diel · ${sequel.target.localName}`), h('span.dim', {}, sequel.text), h('div.inline', {}, btn('Pustiť hneď', 'play', playSequel, 'main'), btn('Zavrieť', 'close', () => { mine.remove(); nextCard = null; })));
    el.append(mine);
    setTimeout(() => { if (nextCard === mine) { mine.remove(); nextCard = null; } }, 15_000);
  }
  function askSequel() {
    const { target: t, text } = sequel;
    cover(playSequel, h('div.sequel', {}, t.poster && h('img', { src: t.poster, alt: '', referrerPolicy: 'no-referrer' }), h('div', {}, h('p.dim', {}, 'Ďalší diel'), h('p', {}, t.localName), h('p.dim', {}, text),
      h('div.inline', {}, btn('Pustiť', 'play', playSequel, 'main'), btn('Zavrieť', 'close', back)))));
  }
  /** Koniec časti: cez obraz otázka alebo odpočet s dvoma tlačidlami. */
  function cover(main, ...content) {
    nextCard?.remove(); nextCard = null; wantsNext = false; closeSmaller();
    if (panel) closePanel();
    wake(); say(null);
    confirm = main;
    wait.hidden = false; wait.classList.add('asks', 'end');
    wait.replaceChildren(...content);
  }
  function askStill() {
    cover(() => playNext(false), h('p', {}, 'Stále pozeráte?'), h('p.dim', {}, `${fullTitle(target)} · ďalšia časť ${nextName()}`),
      h('div.inline', { style: 'pointer-events:auto' }, btn('Pokračovať', 'play', () => playNext(false), 'main'), btn('Skončiť', 'close', back)));
  }
  function countDown() {
    // Pri krátkej časti alebo po skoku na koniec sa zdroje ešte hľadať nemuseli.
    prepareNext(0);
    let seconds = 5;
    const ring = h('div.count', { role: 'timer' }, String(seconds));
    cover(() => playNext(false), h('p.dim', {}, 'Ďalšia časť'), h('p', {}, fullTitle(nextTarget())), ring,
      h('div.inline', { style: 'pointer-events:auto' }, btn('Pustiť hneď', 'play', () => playNext(false), 'main'), btn('Zastaviť', 'stop', back)));
    countdown = setInterval(() => {
      // V odloženej appke odpočet počká, inak by sa ďalšia časť spustila na pozadí.
      if (document.visibilityState === 'hidden') return;
      seconds--;
      ring.textContent = seconds; ring.style.setProperty('--part', seconds * 20 + '%');
      if (!seconds) playNext(true);
    }, 1000);
  }
  on('ended', () => {
    if (!hasStarted) return;
    // Neúplný súbor alebo výpadok na konci: dopozeraný je len ten, ktorý naozaj dohral.
    store.record(target, length(), length(), sources.hintOf(current), next);
    if (sequel) askSequel(); else if (!next || !wantsNext) back(); else if (count >= 3) askStill(); else countDown();
  });

  // MARK: Titulky

  let list = null, cues = [], chosenSub = null, shift = 0, panel = null, wantsAuto = true, shownCue = '';
  const applySize = () => { subs.style.fontSize = SIZES[store.settings().subtitles][1] + 'rem'; };
  applySize();
  /** Poloha sa ráta od obrazu filmu, „Celkom dole“ od okraja obrazovky, teda v čiernom páse. */
  function applyPlace() {
    const W = el.clientWidth, H = el.clientHeight, ratio = video.videoWidth / video.videoHeight, picture = ratio > 0 ? Math.min(H, W / ratio) : H, bar = (H - picture) / 2;
    subs.style.setProperty('--subs', Math.round({ [-1]: H * 0.025, 1: bar + picture * 0.155, 2: bar + picture * 0.265 }[store.settings().place] ?? bar + picture * 0.065) + 'px');
  }
  on('loadedmetadata', applyPlace); on('resize', applyPlace);
  addEventListener('resize', applyPlace);
  requestAnimationFrame(applyPlace);
  /** Titulky, ktoré prišli priamo k tomuto videu, sú v rámci jazyka prvé. */
  const loadList = async () => { const own = current?.ownSubtitles ?? [], found = await (list ??= sources.findSubtitles(target, current?.filename).catch(() => [])); return sources.sortSubtitles([...own, ...found]); };
  async function subtitlesFor(s) {
    // Anglický alebo neznámy zvuk: najprv slovenské, potom české titulky.
    if (!wantsAuto || !wantsSubtitles(s.lang) || chosenSub) return;
    for (const t of (await loadList()).slice(0, 12)) {
      if (isGone || !wantsAuto || chosenSub || current !== s) return;
      if (await pickSubtitle(t, true)) { toast(`Titulky: ${t.label.toLowerCase()}`, 2.5); return; }
    }
  }
  async function pickSubtitle(t, isAuto = false) {
    if (!t) { chosenSub = null; cues = []; wantsAuto = false; drawSubtitle(); return true; }
    const got = await sources.loadSubtitles(t.url).catch(() => null);
    if (isGone || isAuto && (!wantsAuto || chosenSub)) return true;
    if (!got?.length) return false;
    wantsAuto = false; chosenSub = t; cues = got; shift = 0;
    drawSubtitle();
    return true;
  }
  async function nextSubtitles() {
    const all = await loadList(), i = all.findIndex(t => t.url === chosenSub?.url), rest = [...all.slice(i + 1), ...all.slice(0, Math.max(i, 0))];
    for (const t of [...rest.filter(t => t.lang === chosenSub?.lang), ...rest.filter(t => t.lang !== chosenSub?.lang)]) {
      if (isGone) return;
      if (await pickSubtitle(t)) { toast(`Titulky: ${t.label.toLowerCase()}`, 2.5); return; }
    }
    toast('Iné titulky sa nenašli.');
  }
  function drawSubtitle() {
    const t = video.currentTime - shift;
    const text = cues.length ? cues.filter(c => c.from <= t && c.to > t).map(c => c.text).join('\n') : '';
    if (text !== shownCue) { shownCue = text; subs.textContent = text; }
  }
  const ticker = setInterval(drawSubtitle, 120);
  function closePanel() { panel?.remove(); panel = null; wake(); }
  async function openSubtitles() {
    panel = h('div.panel', {}, h('h3', {}, 'Hľadám titulky…'));
    el.append(panel);
    const mine = panel, all = await loadList();
    if (panel !== mine) return;
    const draw = () => {
      const option = (name, on, f) => h('button.opt', { onclick: f }, name, on && icon('check'));
      const choice = (name, key, v, f) => h('button.opt', { class: store.settings()[key] === v ? 'on' : '', onclick: () => { store.setSetting(key, v); f(); draw(); } }, name);
      const pickOne = t => async () => { const ok = await pickSubtitle(t); if (!ok) toast('Tieto titulky sa nepodarilo načítať.'); if (panel === mine) draw(); };
      const top = mine.scrollTop;
      mine.replaceChildren(h('h3', {}, 'Titulky'), option('Vypnuté', !chosenSub, pickOne(null)), ...all.map(t => option(t.label, chosenSub?.url === t.url, pickOne(t))), ...(all.length ? [] : [h('p.dim', {}, 'Slovenské ani české titulky sa nenašli.')]),
        ...(chosenSub ? [h('h3', {}, `Posun: ${shift ? (shift > 0 ? '+' : '−') + String(Math.abs(shift)).replace('.', ',') + ' s' : 'žiadny'}`), h('div.inline', {}, option('Skôr', false, () => { shift -= 0.5; draw(); }), option('Neskôr', false, () => { shift += 0.5; draw(); }))] : []),
        h('h3', {}, 'Veľkosť'), h('div.inline', {}, SIZES.map(([name], i) => choice(name, 'subtitles', i, applySize))),
        h('h3', {}, 'Poloha'), h('div.inline', {}, PLACES.map(([v, name]) => choice(name, 'place', v, applyPlace))));
      mine.scrollTop = top;
    };
    draw();
  }

  // MARK: Ovládač

  screen.first = () => isIdle() ? null : wait.querySelector('button') ?? play;
  screen.onback = () => { if (panel) { closePanel(); return true; } if (smallCard) { closeSmaller(); return true; } if (nextCard) { wantsNext = wantsSequel = false; nextCard.remove(); nextCard = null; return true; } return false; };
  const keys = { MediaPlayPause: toggle, MediaPlay: () => confirm ? confirm() : video.play().catch(() => {}), MediaPause: () => video.pause(), MediaStop: back, MediaRewind: () => jump(-10), MediaFastForward: () => jump(10), ' ': toggle };
  // Číselné kódy pre televízory, ktoré tlačidlám nedávajú mená.
  const codes = { 415: 'MediaPlay', 19: 'MediaPause', 413: 'MediaStop', 412: 'MediaRewind', 417: 'MediaFastForward', 10252: 'MediaPlayPause' };
  const onKey = e => {
    if (el.inert || document.querySelector('.ask')) return;
    const f = keys[e.key] ?? keys[codes[e.keyCode]];
    if (f && !(e.key === ' ' && document.activeElement?.tagName === 'BUTTON')) { e.preventDefault(); wake(); f(); return; }
    const side = { ArrowLeft: -10, ArrowRight: 10 }[e.key];
    if (side && (isIdle() || document.activeElement === seek)) { e.preventDefault(); setKeys(true); wake(); seek.focus(); jump(side); return; }
    if (isIdle() && !nextCard && !smallCard && ['Enter', 'ArrowUp', 'ArrowDown'].includes(e.key)) { e.preventDefault(); setKeys(true); wake(); play.focus(); return; }
    if (!(e.keyCode === 10009 || e.keyCode === 461)) wake();
  };
  addEventListener('keydown', onKey, true);
  if ('mediaSession' in navigator) {
    try {
      navigator.mediaSession.metadata = new MediaMetadata({ title: fullTitle(target), artwork: target.poster ? [{ src: target.poster }] : [] });
      for (const [a, f] of [['play', () => confirm ? confirm() : video.play()], ['pause', () => video.pause()], ['seekbackward', () => jump(-10)], ['seekforward', () => jump(10)], ['nexttrack', () => playNext(false)]]) navigator.mediaSession.setActionHandler(a, f);
    } catch { /* prehliadač ich nepozná */ }
  }

  const onHide = () => {
    if (document.visibilityState !== 'hidden') return;
    save();
    // Appka na pozadí nesmie držať prehrávač televízora.
    if (isApp()) video.pause();
  };
  // Šetrič obrazovky nemá skočiť do filmu.
  const saver = isOn => { try { const c = globalThis.webapis.appcommon; c.setScreenSaver(c.AppCommonScreenSaverState[isOn ? 'SCREEN_SAVER_ON' : 'SCREEN_SAVER_OFF']); } catch { /* mimo televízora nie je */ } };
  on('playing', () => saver(false));
  on('pause', () => saver(true));
  document.addEventListener('visibilitychange', onHide);
  addEventListener('pagehide', save);
  screen.cleanup(() => {
    save();
    isGone = true;
    stop?.(); stopSequel?.();
    [startTimer, stallTimer, idleTimer].forEach(clearTimeout);
    clearInterval(ticker); clearInterval(countdown); clearInterval(pulse);
    log.end();
    removeEventListener('keydown', onKey, true); removeEventListener('mouseup', drop); removeEventListener('pagehide', save); removeEventListener('resize', applyPlace);
    document.removeEventListener('visibilitychange', onHide);
    current = null;
    sound?.close(); sound = null;
    saver(true);
    video.pause(); video.removeAttribute('src'); video.load();
    // Ďalšia časť ostáva na celej obrazovke.
    if (enters) setTimeout(() => { if (!document.querySelector('.player')) leaveFull(); });
  });
  wake();
  choose();
});
