// Stavebnica obrazoviek: prvky, ikony, posúvanie kurzorom aj šípkami, krok späť, pásy s kartami a veľký obrázok.
import * as store from './store.js';
import * as tmdb from './tmdb.js';
import { fold } from './rules.js';
import * as age from './age.js';
import { isLight, calm, moved, later, timed, nameOfWork } from './calm.js';

// MARK: Prvky

export function h(tag, props = {}, ...children) {
  const [name, ...classes] = tag.split('.'), el = document.createElement(name || 'div');
  if (classes.length) el.className = classes.join(' ');
  for (const [k, v] of Object.entries(props ?? {})) {
    if (v == null || v === false) continue;
    if (k.startsWith('on')) el.addEventListener(k.slice(2), v);
    else if (k === 'class') el.className += ' ' + v;
    else if (k === 'style') el.style.cssText = v;
    else if (k in el && k !== 'list') el[k] = v;
    else el.setAttribute(k, v);
  }
  el.append(...children.flat(3).filter(c => c != null && c !== false));
  return el;
}

const PATHS = {
  stop: 'M5.500 5.500h13v13h-13z', bolt: 'M13.500 2 4.500 13.500h6L9.500 22l9.500-12.500h-6.500z',
  play: 'M7 4.5v15l12.5-7.5z', pause: 'M6 4.5h4.2v15H6zm7.8 0H18v15h-4.2z', back: 'M15.6 4.4 8 12l7.6 7.6-1.8 1.8L4.4 12l9.4-9.4z', next: 'M8.4 4.4 16 12l-7.6 7.6 1.8 1.8 9.4-9.4-9.4-9.4z',
  up: 'M4.4 15.6 12 8l7.6 7.6 1.8-1.8L12 4.4l-9.4 9.4z', down: 'M4.4 8.4 12 16l7.6-7.6 1.8 1.8L12 19.6l-9.4-9.4z', star: 'm12 2.6 2.9 6.2 6.7.8-5 4.6 1.4 6.7-6-3.4-6 3.4 1.400-6.700-5-4.600 6.700-.8z',
  search: 'M10.500 3a7.500 7.500 0 0 1 5.900 12.100l5 5-1.900 1.900-5-5A7.500 7.500 0 1 1 10.500 3zm0 2.700a4.800 4.800 0 1 0 0 9.600 4.800 4.800 0 0 0 0-9.600z',
  list: 'M6 3h12a1 1 0 0 1 1 1v17l-7-4.600L5 21V4a1 1 0 0 1 1-1z', sparkle: 'M12 2l2.200 6.800L21 11l-6.800 2.200L12 20l-2.200-6.800L3 11l6.800-2.200z', gear: 'M10.200 2h3.600l.5 2.700 1.700.7 2.300-1.600 2.500 2.500-1.500 2.300.7 1.700 2.700.5v3.600l-2.700.5-.7 1.700 1.500 2.300-2.500 2.500-2.300-1.500-1.700.7-.5 2.600h-3.600l-.5-2.600-1.700-.7-2.300 1.500-2.500-2.500 1.600-2.300-.7-1.700L2 14.400v-3.600l2.600-.5.7-1.700-1.600-2.300 2.500-2.500L8.500 5.400l1.700-.7zM12 8.400a3.900 3.900 0 1 0 0 7.800 3.900 3.900 0 0 0 0-7.800z',
  plus: 'M10.700 4h2.600v6.700H20v2.600h-6.700V20h-2.600v-6.700H4v-2.600h6.700z', check: 'M9.500 18.600 3.300 12.400l1.900-1.900 4.300 4.300L18.800 5.500l1.900 1.900z', close: 'M5.900 4 12 10.100 18.100 4 20 5.900 13.900 12l6.100 6.100-1.900 1.900-6.100-6.100L5.900 20 4 18.100 10.100 12 4 5.900z',
  info: 'M12 2a10 10 0 1 1 0 20 10 10 0 0 1 0-20zm-1.400 8.400v7.200h2.800v-7.200zM12 6.200a1.600 1.600 0 1 0 0 3.200 1.600 1.600 0 0 0 0-3.200z', sound: 'M3 9v6h4l5 4.500v-15L7 9zm11.500-1.700v9.400a5 5 0 0 0 0-9.400zm0-3.600v2.100a6.500 6.500 0 0 1 0 12.400v2.100a8.500 8.500 0 0 0 0-16.600z',
  again: 'M12 4a8 8 0 1 1-7.700 10h2.700A5.400 5.400 0 1 0 7.700 9L10.500 11.800H3V4.300l2.800 2.800A8 8 0 0 1 12 4z', lines: 'M3 5h3v3H3zm5 0h13v3H8zM3 10.500h3v3H3zm5 0h13v3H8zM3 16h3v3H3zm5 0h13v3H8z',
  text: 'M3 4.500h18a1 1 0 0 1 1 1v13a1 1 0 0 1-1 1H3a1 1 0 0 1-1-1v-13a1 1 0 0 1 1-1zM5 11v2.200h4V11zm6 0v2.200h8V11zM5 15v2.200h8V15zm10 0v2.200h4V15z', skip: 'M4 4.500v15L14.500 12zM16 4.500h3.500v15H16z',
  moon: 'M20.500 14.700A8.800 8.800 0 0 1 9.300 3.500a9 9 0 1 0 11.200 11.200z', clock: 'M12 2a10 10 0 1 1 0 20 10 10 0 0 1 0-20zm0 2.700a7.300 7.300 0 1 0 0 14.600 7.300 7.300 0 0 0 0-14.600zm-1.300 2.300h2.600v4.500l3.300 2-1.300 2.200-4.600-2.800z',
  flag: 'M5 2.500h2.400v1.300c3.600-1.700 6 1.400 11.600 0v10.400c-5.600 1.500-8-1.700-11.600 0v7.300H5z',
  full: 'M3 3h7v2.600H5.600V10H3zm11 0h7v7h-2.600V5.600H14zM3 14h2.600v4.400H10V21H3zm15.400 0H21v7h-7v-2.600h4.400z', phone: 'M7.500 1.500h9A1.500 1.500 0 0 1 18 3v18a1.500 1.500 0 0 1-1.500 1.500h-9A1.500 1.500 0 0 1 6 21V3a1.500 1.500 0 0 1 1.500-1.500zM8.400 4.500v14h7.200v-14z', erase: 'M8 5h13v14H8l-6-7zm3 3.500-1.500 1.500 2.500 2.500-2.500 2.500 1.500 1.500 2.500-2.500 2.500 2.500 1.500-1.500-2.500-2.500 2.500-2.500L16 8.500 13.500 11z',
};
export function icon(name) {
  const s = document.createElementNS('http://www.w3.org/2000/svg', 'svg'), p = document.createElementNS(s.namespaceURI, 'path');
  s.setAttribute('viewBox', '0 0 24 24'); s.setAttribute('aria-hidden', 'true'); p.setAttribute('d', PATHS[name]); p.setAttribute('fill-rule', 'evenodd');
  s.append(p);
  return s;
}
/** Pole na písanie. V appke sa klávesnica nesmie otvoriť už pri prechode šípkami, otvorí ju až OK. */
export function field(props) {
  const el = h('input.field', { autocomplete: 'off', spellcheck: false, ...props });
  if (!isApp()) return el;
  el.readOnly = true;
  el.addEventListener('blur', () => { el.readOnly = true; });
  return el;
}
export function write(el) { el.blur(); el.readOnly = false; el.focus(); }
// Hotovo (65376) a Zrušiť (65385) na klávesnici televízora; Späť ju len zavrie.
addEventListener('keydown', e => {
  const el = e.target;
  if (!isApp() || !(el instanceof HTMLInputElement) || !el.classList.contains('field')) return;
  const take = () => { e.preventDefault(); e.stopImmediatePropagation(); };
  if (el.readOnly) { if (e.key === 'Enter') { take(); write(el); } return; }
  if (![65376, 65385, 10009].includes(e.keyCode)) return;
  take();
  if (e.keyCode === 65376) el.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', bubbles: true, cancelable: true }));
  if (document.activeElement === el) { el.blur(); el.focus(); }
}, true);

export const btn = (label, name, onclick, cls = '') => h('button.btn', { class: cls, onclick }, name && icon(name), label);
export const round = (name, label, onclick, cls = '') => h('button.round', { class: cls, onclick, title: label, ariaLabel: label }, icon(name));
export const spinner = text => h('div.wait', {}, h('div.spin'), text);

let toastTimer;
export function toast(text, seconds = 3.5) {
  document.querySelector('.toast')?.remove();
  const el = h('div.toast', { role: 'status' }, text);
  document.body.append(el);
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => { el.style.opacity = 0; setTimeout(() => el.remove(), 300); }, seconds * 1000);
}

/** Otázka cez celú obrazovku. Vráti zvolenú odpoveď alebo null. */
export function ask(title, text, answers) {
  return new Promise(done => {
    const before = document.activeElement, close = v => { el.remove(); closeAsk = null; if (isKeys && before?.isConnected) before.focus({ preventScroll: true }); done(v); };
    const el = h('div.ask', { onclick: e => { if (e.target === el) close(null); } },
      h('div', {}, h('h2', {}, title), text && h('p.dim', {}, text), h('div.inline', {}, answers.map(([v, label], i) => h('button.btn', { class: i ? '' : 'main', onclick: () => close(v) }, label)))));
    closeAsk?.();
    closeAsk = () => close(null);
    document.body.append(el);
    el.querySelector('button').focus({ preventScroll: true });
  });
}
let closeAsk = null;

// MARK: Obrazovky a krok späť

const screens = {}, stack = [];
const app = () => document.getElementById('app');
/** Slabé zariadenie, kde efekty ustúpia plynulosti. */
export { isLight, calm };
/** Ako plynulo sa obrazovky hýbu, do správy o chybe: obrazovka → [stlačenia, snímky, pomalé snímky, najdlhšia v ms]. */
export const pace = new Map();
let isMeasured = false;
function measure() {
  if (!isLight() || isMeasured) return;
  isMeasured = true;
  const name = current()?.name ?? '', s = pace.get(name) ?? [0, 0, 0, 0], begin = performance.now();
  pace.set(name, s);
  s[0]++;
  let before = begin;
  const frame = () => {
    const now = performance.now(), took = now - before;
    before = now;
    s[1]++; if (took > 50) s[2]++; s[3] = Math.max(s[3], Math.round(took));
    if (now - begin < 400) requestAnimationFrame(frame); else isMeasured = false;
  };
  requestAnimationFrame(frame);
}
/** Práce, ktoré obrazovku zastavili najdlhšie: „film – triedenie súborov“ → [koľkokrát, najviac ms]. */
export const stalls = new Map();
try {
  new PerformanceObserver(list => {
    if (isLight()) for (const e of list.getEntries()) {
      if (e.duration < 80) continue;
      const name = `${current()?.name ?? ''}|${nameOfWork(e.startTime, e.startTime + e.duration)}`, s = stalls.get(name) ?? [0, 0];
      stalls.set(name, [s[0] + 1, Math.max(s[1], Math.round(e.duration))]);
    }
  }).observe({ type: 'longtask' });
} catch { /* starší prehliadač to nevie */ }
/** Nainštalovaná appka v televízore alebo projektore, nie stránka v prehliadači. */
export const isApp = () => document.body.classList.contains('app');
export const define = (name, make) => { screens[name] = make; };
export const current = () => stack.at(-1);

function build(name, params, n) {
  const el = h('section.screen', { class: name }), s = { name, params, n, el, cleanups: [], onshow: null };
  s.cleanup = f => s.cleanups.push(f);
  screens[name](el, params, s);
  return s;
}
function destroy(s) { s.cleanups.forEach(f => f()); s.el.remove(); }
function show(s) {
  stack.forEach(x => { x.el.inert = x !== s; });
  if (!s.el.isConnected) app().append(s.el);
  s.onshow?.();
  if (isKeys) setTimeout(ensureFocus);
}
export function go(name, params = {}) {
  const n = (history.state?.n ?? 0) + 1;
  history.pushState({ name, params, n }, '');
  const s = build(name, params, n);
  stack.push(s);
  show(s);
}
/** Nahradí obrazovku inou bez kroku navyše (napr. zdroje → prehrávač po výbere zdroja nie). */
export function replace(name, params = {}) {
  const n = history.state?.n ?? 0, old = stack.pop();
  history.replaceState({ name, params, n }, '');
  if (old) destroy(old);
  const s = build(name, params, n);
  stack.push(s);
  show(s);
}
export const back = () => { if ((history.state?.n ?? 0) > 0 || isSub()) history.back(); else exit?.(); };
/** V nainštalovanej appke: čo urobí Späť na Domove. */
let exit = null;
export const onExit = f => { exit = f; };
/** Preskočí naraz viac obrazoviek späť. */
export const backTo = steps => history.go(-steps);

function restore(state) {
  const { name, params, n } = state?.name && screens[state.name] ? state : { name: 'home', params: {}, n: 0 };
  while (stack.length && stack.at(-1).n > n) destroy(stack.pop());
  if (stack.at(-1)?.n !== n || stack.at(-1).name !== name) {
    // Po obnovení stránky nižšie obrazovky ešte nie sú postavené.
    while (stack.length && stack.at(-1).n >= n) destroy(stack.pop());
    stack.push(build(name, params, n));
  }
  show(stack.at(-1));
  stack.at(-1).onstate?.(state);
}
/** Krok v rámci jednej obrazovky (napr. zvolený žáner na Domove), ktorý sa dá vrátiť tlačidlom Späť. */
export const pushSub = () => history.pushState({ ...history.state, sub: true }, '');
export const isSub = () => !!history.state?.sub;
export function start() {
  // Prehrávač ani zoznam zdrojov sa po obnovení stránky samy neotvoria.
  if (['player', 'transfer'].includes(history.state?.name)) history.replaceState({ name: 'home', params: {}, n: history.state.n }, '');
  if (!history.state) history.replaceState({ name: 'home', params: {}, n: 0 }, '');
  if (isSub()) history.replaceState({ ...history.state, sub: false }, '');
  addEventListener('popstate', e => { if (closeAsk) { closeAsk(); } restore(e.state); });
  restore(history.state);
}
/** Nový Domov po prenose. Krok späť z neho nevedie na prenos. */
export function home() {
  const n = history.state?.n ?? 0;
  while (stack.length) destroy(stack.pop());
  // Domov je v histórii prvý; keď sa naň nedá vrátiť, nahradí súčasnú obrazovku.
  if (n > 0) { history.go(-n); setTimeout(() => { if (!stack.length) { history.replaceState({ name: 'home', params: {}, n: 0 }, ''); restore(history.state); } }, 400); } else restore({ name: 'home', params: {}, n: 0 });
}

// MARK: Celá obrazovka

let wasFull = false;
export const isFull = () => !!(document.fullscreenElement || document.webkitFullscreenElement);
export function enterFull() {
  const d = document.documentElement;
  // Nainštalovaná appka je na celej obrazovke vždy.
  if (isApp() || isFull() || !(d.requestFullscreen || d.webkitRequestFullscreen)) return;
  try { (d.requestFullscreen ?? d.webkitRequestFullscreen).call(d, { navigationUI: 'hide' })?.catch?.(() => {}); } catch { /* prehliadač ju nedovolil */ }
}
let leaving = false;
export function leaveFull() {
  if (!isFull()) return;
  leaving = true;
  try { (document.exitFullscreen ?? document.webkitExitFullscreen).call(document)?.catch?.(() => {}); } catch { /* nič */ }
}
for (const e of ['fullscreenchange', 'webkitfullscreenchange']) document.addEventListener(e, () => {
  const now = isFull();
  if (wasFull && !now && !leaving) {
    // Celú obrazovku zavrelo tlačidlo Späť. To má zároveň urobiť krok späť, ibaže ho prehliadač urobil sám.
    const s = current();
    setTimeout(() => { if (current() === s && s?.leavesWithFull && !s.onback?.()) back(); }, 250);
  }
  leaving = false;
  wasFull = now;
});

// MARK: Posúvanie

/** Kým je kurzor na okraji obrazovky, obsah sa plynulo posúva. */
function edgeScroll(el, target = el) {
  let speed = 0, frame = 0, held = 0;
  const step = () => { frame = 0; if (!speed) return; target.scrollTop += speed; frame = requestAnimationFrame(step); };
  const set = v => {
    clearTimeout(held);
    if (!v) { speed = 0; return; }
    if (speed) { speed = v; return; }
    held = setTimeout(() => { speed = v; frame ||= requestAnimationFrame(step); }, 250);
  };
  el.addEventListener('mousemove', e => {
    const y = e.clientY / innerHeight;
    set(y > 0.975 ? innerHeight / 90 : y < 0.015 ? -innerHeight / 90 : 0);
  });
  el.addEventListener('mouseleave', () => set(0));
}

/** Obrazovka, ktorá sa posúva nadol: vlastný obsah a dve veľké šípky vpravo dole. */
export function scroller(screen, ...children) {
  const box = h('div.scroll', {}, ...children);
  const by = d => box.scrollBy({ top: d * box.clientHeight * 0.72, behavior: 'smooth' });
  const up = round('up', 'Vyššie', () => by(-1)), down = round('down', 'Nižšie', () => by(1));
  const update = () => { up.disabled = box.scrollTop < 8; down.disabled = box.scrollTop + box.clientHeight > box.scrollHeight - 8; };
  box.addEventListener('scroll', update, { passive: true });
  const seen = new ResizeObserver(update);
  seen.observe(box);
  for (const c of children) if (c instanceof Element) seen.observe(c);
  edgeScroll(screen, box);
  screen.append(box, h('div.vert', {}, up, down));
  update();
  return box;
}

/**
 * Pridáva do box prvky pre položky v ich poradí. Na slabom zariadení hneď len prvé a ostatné po jednom medzi snímkami,
 * lebo celý pás naraz by obrazovku na chvíľu zastavil. done() sa zavolá, až keď sú pridané všetky.
 */
export function feeder(box, make, { first = 4, done = () => {} } = {}) {
  let waiting = 0, count = 0;
  const feed = items => {
    const now = isLight() ? waiting ? 0 : Math.max(0, first - count) : items.length, rest = items.slice(now);
    count += now;
    box.append(...items.slice(0, now).map(make));
    if (!rest.length) { if (!waiting) done(); return; }
    waiting += rest.length;
    later(...rest.map(t => () => { waiting--; if (!box.isConnected) return; box.append(make(t)); if (!waiting) done(); }));
  };
  feed.isBusy = () => waiting > 0;
  return feed;
}
/** Naplní miesta v páse: pri from hneď, na slabom zariadení ostatné postupne od najbližších. Výber tak môže byť aj ďaleko od začiatku. */
export function fillSlots(slots, fill, from = 0) {
  const order = slots.map((_, i) => i).sort((a, b) => Math.abs(a - from) - Math.abs(b - from)), now = isLight() ? 7 : order.length;
  order.slice(0, now).forEach(i => fill(slots[i], i));
  if (order.length > now) later(...order.slice(now).map(i => () => { if (slots[i].isConnected) fill(slots[i], i); }));
}
/** Pás s kartami, ktoré na slabom zariadení pribúdajú postupne. */
export function shelfOf(items, make) {
  const el = shelf([]);
  feeder(el.track, make, { done: el.update })(items);
  return el;
}

/** Vodorovný pás so šípkami na okrajoch. more() sa zavolá, keď sa blíži koniec. */
export function shelf(children, { more, cls = '' } = {}) {
  const track = h('div.track', {}, ...children);
  const by = d => track.scrollBy({ left: d * track.clientWidth * 0.8, behavior: 'smooth' });
  const make = (dir, name, label) => h('button.arrow', { class: dir, onclick: () => by(dir === 'next' ? 1 : -1), ariaLabel: label, tabIndex: -1 }, h('span', {}, icon(name)));
  const prev = make('prev', 'back', 'Predchádzajúce'), next = make('next', 'next', 'Ďalšie');
  const update = () => {
    const left = track.scrollLeft, rest = track.scrollWidth - track.clientWidth - left;
    prev.classList.toggle('can', left > 8);
    next.classList.toggle('can', rest > 8);
    if (more && rest < track.clientWidth * 1.5 && track.clientWidth) more();
  };
  track.addEventListener('scroll', update, { passive: true });
  const size = new ResizeObserver(update);
  size.observe(track);
  const el = h('div.shelf', { class: cls }, track, prev, next);
  Object.assign(el, { track, update });
  return el;
}

// MARK: Šípky na ovládači

/** Ovláda sa šípkami? V nainštalovanej appke od začiatku, na stránke po prvom stlačení šípky, kým sa nepohne kurzor. */
let isKeys = false;
export function setKeys(v) {
  if (isKeys === v) return;
  isKeys = v;
  document.body.classList.toggle('keys', v);
  if (v) ensureFocus();
}
addEventListener('mousemove', e => { if (isKeys && !isApp() && Math.abs(e.movementX) + Math.abs(e.movementY) > 2) setKeys(false); });

const root = () => document.querySelector('.ask') ?? document.querySelector('.panel') ?? document.querySelector('.pwait.asks') ?? document.querySelector('.nextcard') ?? current()?.el;
const usable = el => [...el.querySelectorAll('button, input, [tabindex="0"]')].filter(b => !b.disabled && b.tabIndex >= 0 && b.offsetParent !== null && !b.closest('[inert], .tools'));
const focused = el => { const a = document.activeElement; return a && a !== document.body && el?.contains(a) && a.offsetParent !== null ? a : null; };
export const focus = b => { b.focus({ preventScroll: true }); reveal(b); };
const nameOf = b => b.ariaLabel || b.textContent;
const lasts = new WeakMap();
const kindOf = b => b.tagName + b.className.split(' ')[0];
addEventListener('focusin', e => {
  const el = root(), b = e.target;
  if (!isKeys || !el?.contains(b)) return;
  const last = { b, name: nameOf(b), kind: kindOf(b), index: -1 };
  lasts.set(el, last);
  // Poradie sa zistí až pri kreslení snímky, kedy je rozloženie aj tak hotové. Pri stlačení by sa počítalo dvakrát.
  requestAnimationFrame(() => { if (lasts.get(el) === last && b.isConnected) last.index = usable(el).indexOf(b); });
});

/** Po návrate či prekreslení ostane výber na tom istom mieste, inak prejde na hlavné tlačidlo. */
function ensureFocus() {
  const el = root(), s = current();
  if (!isKeys || !el || focused(el) || el.classList.contains('idle')) return;
  const all = usable(el), last = lasts.get(el);
  const b = last && (all.includes(last.b) ? last.b : all.find(x => nameOf(x) === last.name && kindOf(x) === last.kind) ?? (all[last.index] && kindOf(all[last.index]) === last.kind ? all[last.index] : null))
    || el === s.el && s.first?.() || all.find(x => x.matches('.main, .card button, .line, .field, .opt')) || all[0];
  if (b) focus(b);
}
let isEnsuring = false;
new MutationObserver(() => {
  if (!isLight()) { ensureFocus(); return; }
  // Zisťovať výber po každej zmene by znamenalo prepočítať obrazovku viackrát za snímku.
  if (isEnsuring) return;
  isEnsuring = true;
  requestAnimationFrame(() => { isEnsuring = false; ensureFocus(); });
}).observe(document.documentElement, { childList: true, subtree: true });

const keyDirs = { ArrowLeft: [-1, 0], ArrowRight: [1, 0], ArrowUp: [0, -1], ArrowDown: [0, 1] };
/** Presunie výber na najbližší prvok daným smerom. Vráti false, keď tam žiadny nie je. */
export function move([dx, dy], box) {
  const now = focused(box);
  if (!now) { ensureFocus(); return true; }
  const a = now.getBoundingClientRect(), ax = a.left + a.width / 2, ay = a.top + a.height / 2, track = now.closest('.track');
  let best = null, least = Infinity;
  for (const b of usable(box)) {
    if (b === now || now.contains(b) || b.contains(now)) continue;
    const r = b.getBoundingClientRect(), x = r.left + r.width / 2 - ax, y = r.top + r.height / 2 - ay;
    const ahead = dx ? x * dx : y * dy;
    // Doprava a doľava len v tom istom riadku, hore a dole až za okrajom súčasného prvku.
    if (ahead <= 4 || dx && Math.abs(y) > (a.height + r.height) / 2 * 0.8 || dy && (dy > 0 ? r.top < a.bottom - a.height * 0.35 : r.bottom > a.top + a.height * 0.35)) continue;
    if (dx && track && b.closest('.track') !== track && now.closest('.card') === null) continue;
    // Pri pohybe nadol sa ráta vzdialenosť po najbližší okraj, nie po stred širokého prvku.
    const aside = dx ? Math.abs(y) : Math.max(0, r.left - ax, ax - r.right);
    const cost = ahead + aside * (dy ? 0.6 : 3);
    if (cost < least) { least = cost; best = b; }
  }
  if (best) focus(best);
  return !!best;
}
/** Posunie pás alebo obrazovku tak, aby prvok nebol pri okraji. Počíta s tým, kam sa ešte len posúva. */
function slide(box, isAcross, el, edge) {
  const a = el.getBoundingClientRect(), b = box.getBoundingClientRect(), now = isAcross ? box.scrollLeft : box.scrollTop;
  const from = now + (isAcross ? a.left - b.left : a.top - b.top), size = isAcross ? a.width : a.height, view = isAcross ? b.width : b.height;
  const goal = box.goal ?? now;
  glide(box, isAcross, Math.max(0, from + size + edge > goal + view ? from + size + edge - view : from - edge < goal ? from - edge : goal));
}
/** Plynulý posun, ktorý pri držaní šípky nezaostáva: každé ďalšie stlačenie len posunie cieľ. */
function glide(box, isAcross, to) {
  const key = isAcross ? 'scrollLeft' : 'scrollTop', isRunning = box.goal != null;
  box.goal = Math.min(to, isAcross ? box.scrollWidth - box.clientWidth : box.scrollHeight - box.clientHeight);
  if (isLight()) {
    // Posúva grafika, nie Kino po snímkach. Pri držaní šípky sa ide rovno na miesto, aby výber neušiel z obrazovky.
    if (isRunning || Math.abs(box[key] - box.goal) >= 1) box.scrollTo({ [isAcross ? 'left' : 'top']: box.goal, behavior: isRunning ? 'instant' : 'smooth' });
    clearTimeout(box.rest);
    box.rest = setTimeout(() => { box.goal = null; }, 380);
    return;
  }
  if (isRunning) return;
  let at = box[key], before = performance.now();
  const step = now => {
    const goal = box.goal;
    if (goal == null) return;
    at += (goal - at) * (1 - Math.exp(-(now - before) / 70));
    before = now;
    if (Math.abs(goal - at) < 1) { box[key] = goal; box.goal = null; return; }
    box[key] = at;
    requestAnimationFrame(step);
  };
  requestAnimationFrame(step);
}
function reveal(el) {
  const track = el.closest('.track'), box = el.closest('.scroll, .panel');
  if (track) slide(track, true, el.closest('.card') ?? el, innerWidth * 0.06);
  // K tlačidlám pod názvom patrí celý obrázok.
  if (box && el.closest('.hero')) glide(box, false, 0);
  else if (box) slide(box, false, el, box.clientHeight * 0.18);
}

// Podržanie OK na karte ukáže to, čo má kurzor v jej rohu.
let hold = null;
addEventListener('keydown', e => {
  if (e.key !== 'Enter' || e.defaultPrevented) return;
  // Tlačidlo, na ktorom bol výber, sa mohlo práve prekresliť; stlačenie sa nesmie stratiť.
  if (isKeys && document.activeElement === document.body) { ensureFocus(); if (document.activeElement !== document.body) { e.preventDefault(); document.activeElement.click(); } return; }
  const b = document.activeElement, card = isKeys && b?.closest?.('.card'), tools = card && [...card.querySelectorAll('.tools button')];
  if (!tools?.length) return;
  e.preventDefault();
  hold ??= { b, timer: setTimeout(async () => {
    hold = { b: null };
    const answer = await ask(b.ariaLabel || b.textContent, null, [['open', 'Otvoriť'], ...tools.map((t, i) => [i, t.ariaLabel])]);
    if (answer === 'open') b.click(); else if (answer != null) tools[answer].click();
  }, 600) };
});
addEventListener('keyup', e => {
  if (e.key !== 'Enter' || !hold) return;
  const { b, timer } = hold;
  hold = null;
  clearTimeout(timer);
  // Kým sa OK držalo, karta mohla zmiznúť.
  if (b?.isConnected) b.click();
});

addEventListener('keydown', e => {
  if (e.defaultPrevented) return;
  const typing = e.target instanceof HTMLInputElement && !e.target.readOnly;
  // 10009 a 461 sú tlačidlá Späť na televízoroch; Escape na klávesnici.
  if (e.keyCode === 10009 || e.keyCode === 461 || e.key === 'Escape' && !isFull()) { e.preventDefault(); if (closeAsk) closeAsk(); else if (!current()?.onback?.()) back(); return; }
  const d = keyDirs[e.key];
  if (!d || typing && !d[1]) return;
  e.preventDefault();
  moved();
  measure();
  if (!isKeys) { setKeys(true); return; }
  const box = root();
  if (box === current()?.el && focused(box) && current().onmove?.(d)) return;
  move(d, box);
});

// MARK: Karty

const marksOf = t => {
  const id = tmdb.imdbOf(t);
  const seen = tmdb.isSeen(t), saved = store.isSaved(id);
  return (seen || saved) && h('div.marks', {}, seen && h('span', { title: 'Pozreté' }, icon('check')), saved && h('span.saved', { title: 'V zozname' }, icon('list')));
};
/** Servery s obrázkami, ktoré sa naposledy neozvali. Kým sa neozvú, skúšajú sa až ako posledné. */
const silent = new Set(), PATIENCE = 6000;
const hostOf = url => { try { return new URL(url).host; } catch { return ''; } };
const isSilent = s => typeof s === 'string' && silent.has(hostOf(s));
/** Obrázok z prvého zdroja, ktorý odpovie. Zdroj je adresa alebo funkcia, ktorá ju zistí, až keď treba. Keď nepríde nič, ukáže sa názov. */
const picture = (sources, fallback) => {
  const list = sources.filter(Boolean).sort((a, b) => isSilent(a) - isSilent(b)), none = h('div.none', {}, fallback);
  if (!list.length) return none;
  const img = h('img', { loading: 'lazy', decoding: 'async', alt: '', referrerPolicy: 'no-referrer' });
  let isSeen = false, timer, turn = 0, lookup = null;
  // Server, ktorý mlčí, chybu neohlási. Čaká sa naň, len kým je obrázok na obrazovke, a nie donekonečna.
  const wait = () => { clearTimeout(timer); timer = setTimeout(() => { if (!img.isConnected) return; silent.add(hostOf(img.src)); if (list.length) next(); else img.before(none); }, PATIENCE); };
  const use = url => { img.src = url; if (isSeen) wait(); };
  function next() {
    clearTimeout(timer);
    const s = list.shift(), mine = ++turn;
    if (!s) { none.remove(); img.replaceWith(none); return; }
    if (typeof s === 'string') { use(s); return; }
    lookup = () => { lookup = null; s().catch(() => null).then(url => { if (mine === turn) url ? use(url) : next(); }); };
    if (isSeen) lookup();
  }
  img.addEventListener('load', () => { clearTimeout(timer); silent.delete(hostOf(img.src)); none.remove(); });
  img.addEventListener('error', () => next());
  next();
  once(img, () => { isSeen = true; if (lookup) lookup(); else if (!img.naturalWidth) wait(); });
  return img;
};
const metahub = (t, size) => t.id?.startsWith('tt') ? `https://images.metahub.space/background/${size}/${t.id}/img` : null;

const progressBar = value => value != null && h('div.bar', {}, h('i', { style: `width:${Math.max(value, 0.02) * 100}%` }));
/** Karta na šírku: obrázok, názov, priebeh pozerania. tools = [ikona, popis, činnosť]; label = nápis namiesto názvu filmu. */
export function wideCard(t, { onopen, onover, progress, tools = [], label }) {
  const el = h('div.card.wide'), b = h('button', { onclick: onopen, ariaLabel: t.name });
  const draw = () => {
    const i = tmdb.filled(t, tmdb.knownInfo(t));
    b.replaceChildren(picture([tmdb.image(i.wide, 'w780')?.replace('/w780/', '/w500/'), metahub(t, 'small'), i.poster], ''),
      h('div.label', { class: progress != null ? 'up' : '' }, label ?? i.name), !label && marksOf(t) || '', progressBar(progress) || '');
  };
  draw();
  // Titul z histórie alebo z addonu obrázok na šírku nemá, kým sa nezistí.
  if (!t.wide && !tmdb.knownInfo(t)?.wide) once(el, async () => { await calm(); const i = await tmdb.info(t); if (!i?.wide) return; await calm(); if (el.isConnected) draw(); });
  el.append(b);
  if (tools.length) el.append(h('div.tools', {}, tools.map(([name, label, f]) => round(name, label, f))));
  if (onover) hover(el, onover);
  return el;
}
/** Plagát; pod ním názov a poznámka, ak majú byť. fromTMDB = najprv plagát z TMDB a až potom ten, ktorý má titul pri sebe. */
export function posterCard(t, { onopen, onover, tools = [], under = true, note, progress, fromTMDB = false }) {
  const rating = t.rating ?? t.imdbRating, spare = t.id?.startsWith('tt') && hostOf(t.poster) !== 'image.tmdb.org' ? () => tmdb.posterOf(t) : null;
  const el = h('div.card.poster', {}, h('button', { onclick: onopen, ariaLabel: t.name }, picture(fromTMDB ? [spare, t.poster] : [t.poster, spare], t.name), marksOf(t), progressBar(progress), !under && progress == null && rating != null && h('div.rate', {}, '★ ' + tmdb.ratingText(rating))));
  if (tools.length) el.append(h('div.tools', {}, tools.map(([name, label, f]) => round(name, label, f))));
  if (onover) hover(el, onover);
  if (!under) return el;
  return h('div', {}, el, h('div.under', {}, h('b', {}, t.name), h('span', {}, note ?? [t.year, rating != null && '★ ' + tmdb.ratingText(rating)].filter(Boolean).join(' · '))));
}
export const personCard = (p, onopen) => h('div.human', {}, h('div.card', {}, h('button', { onclick: onopen, ariaLabel: p.name }, picture([p.photo], p.name.split(' ').map(w => w[0]).join('').slice(0, 2)))),
  h('div.under', {}, h('b', {}, p.name), h('span', {}, p.role ?? '')));
export function videoCard(image, fallback, onopen, progress, watched) {
  return h('div.card', {}, h('button', { onclick: onopen }, picture([image], fallback), watched && h('div.marks', {}, h('span', { title: 'Pozreté' }, icon('check'))),
    progress > 0 && !watched && h('div.bar', {}, h('i', { style: `width:${Math.max(progress, 0.02) * 100}%` }))));
}

const visible = new IntersectionObserver(list => { for (const e of list) if (e.isIntersecting) { visible.unobserve(e.target); e.target.onceSeen?.(); } }, { rootMargin: '20%' });
/** Zavolá sa, až keď je prvok na obrazovke, nech sa zbytočne nesťahuje. */
export function once(el, f) { el.onceSeen = f; visible.observe(el); }
function hover(el, f) {
  let timer;
  el.addEventListener('mouseenter', () => { timer = setTimeout(f, 160); });
  el.addEventListener('mouseleave', () => clearTimeout(timer));
  el.addEventListener('focusin', f);
}

// MARK: Veľký obrázok

const tints = new Map();
/** Prevládajúca farba obrázka stmavená tak, aby bol na nej biely text vždy čitateľný. */
export function tintOf(px) {
  let r = 0, g = 0, b = 0, sum = 0;
  for (let i = 0; i + 3 < px.length; i += 4) {
    const R = px[i] / 255, G = px[i + 1] / 255, B = px[i + 2] / 255, top = Math.max(R, G, B);
    if (!top) continue;
    // Sýte miesta rozhodujú viac než sivé; čierna ani biela o farbe filmu nič nehovoria.
    const s = (top - Math.min(R, G, B)) / top, w = s * s * top + 0.002;
    r += R * w; g += G * w; b += B * w; sum += w;
  }
  const top = Math.max(r, g, b), low = Math.min(r, g, b);
  if (!sum || !top) return NEUTRAL;
  const limited = Math.max(low / top, 0.2), ch = v => Math.round(255 * (top > low ? 0.13 * (limited + (1 - limited) * (v - low) / (top - low)) : 0.09));
  return `${ch(r)} ${ch(g)} ${ch(b)}`;
}
const NEUTRAL = '18 18 23';
async function loadTint(path) {
  if (!path?.startsWith('/')) return NEUTRAL;
  if (tints.has(path)) return tints.get(path);
  const p = new Promise(done => {
    const i = new Image();
    i.crossOrigin = 'anonymous';
    i.referrerPolicy = 'no-referrer';
    i.onload = async () => {
      try {
        // Rozbalenie obrázka mimo hlavnej práce, kreslenie by naň inak čakalo.
        await i.decode();
        const c = document.createElement('canvas'), x = c.getContext('2d', { willReadFrequently: true });
        c.width = 32; c.height = 18;
        x.drawImage(i, 0, 0, 32, 18);
        done(tintOf(x.getImageData(0, 0, 32, 18).data));
      } catch { done(NEUTRAL); }
    };
    i.onerror = () => done(NEUTRAL);
    i.src = tmdb.image(path, 'w300');
  });
  tints.set(path, p);
  return p;
}

/** Obrázok cez celú obrazovku. show(titul) ho plynulo vymení, až keď je načítaný. */
export function stage(screen) {
  const el = h('div.stage', {}, h('i.left'), h('i.bottom'), h('i.top'));
  let turn = 0;
  screen.append(el);
  const load = url => new Promise((ok, no) => {
    const i = h('img', { alt: '', referrerPolicy: 'no-referrer' });
    // Rozbalí sa mimo hlavnej práce, inak by obrazovka na chvíľu zamrzla.
    i.onload = () => i.decode().catch(() => {}).then(() => ok(i)); i.onerror = no; i.src = url;
    setTimeout(no, isSilent(url) ? 1500 : 9000);
  });
  return {
    el,
    /** Nedokončená výmena obrázka sa zahodí. */
    stop() { turn++; },
    async show(t) {
      const mine = ++turn, urls = [[tmdb.image(t.wide, 'w1280')], [metahub(t, 'medium')], [t.poster?.replace('/w342/', '/w780/'), true]].filter(([u]) => u);
      const tint = loadTint(t.wide);
      for (const [url, isPoster] of urls) {
        const img = await load(url).catch(() => null);
        if (mine !== turn) return;
        if (!img) continue;
        el.classList.toggle('poster', !!isPoster);
        el.querySelectorAll('img').forEach(o => { o.classList.remove('on'); setTimeout(() => o.remove(), 400); });
        el.prepend(img);
        requestAnimationFrame(() => requestAnimationFrame(() => img.classList.add('on')));
        break;
      }
      const c = await tint;
      if (mine === turn) screen.style.setProperty('--tint', c);
    },
  };
}
export const nameSize = (name, full) => (name.length <= 18 ? full : name.length <= 30 ? full * 0.8 : full * 0.63) + 'rem';
export const facts = (t, o) => h('div.facts', {}, t.rating != null && h('span.rating', { title: 'Hodnotenie' }, icon('star'), tmdb.ratingText(t.rating)),
  t.imdbRating != null && h('span.rating', { title: 'Hodnotenie z IMDb' }, h('b', {}, 'IMDb'), tmdb.ratingText(t.imdbRating)),
  h('span', {}, tmdb.factLine(t, o)), t.age != null && h('span.age', { title: age.spoken(t.age) }, age.label(t.age)));
export { fold };
