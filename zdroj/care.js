// Starostlivosť o prehrávanie: sekanie a menší súbor, nahlásené súbory, správa o chybe, koniec predplatného a kedy film skončí.
// Prenesené z Stutter.swift, FileReports.swift, ErrorReport.swift a Plans.swift.
import * as store from './store.js';
import { Q, plural } from './rules.js';

// MARK: Film sa seká

/** Ráta sa v polsekundách. Po spustení a skoku sa čaká na tri sekundy obrazu. */
const SETTLED = 6, PAUSE = 3, RESERVE = 12, WINDOW = 600;
export class StutterWatch {
  #now = 0; #still = 0; #counted = false; #toSettle = SETTLED; #stops = [];
  interrupted() { this.#toSettle = SETTLED; this.#still = 0; this.#counted = false; }
  /** buffering = prehrávač hlási, že sa mu minula zásoba. Vráti true, keď by pomohol menší súbor: tri zastavenia alebo dvanásť sekúnd čakania za päť minút. */
  tick(moving, buffering) {
    this.#now++;
    if (this.#toSettle) { if (moving) this.#toSettle--; return false; }
    if (!moving) this.#still++;
    if (this.#still >= PAUSE && (buffering || this.#still >= RESERVE)) {
      if (this.#counted) this.#stops.at(-1).length = this.#still; else this.#stops.push({ at: this.#now, length: this.#still });
      this.#counted = true;
    }
    if (moving) { this.#still = 0; this.#counted = false; }
    this.#stops = this.#stops.filter(s => this.#now - s.at <= WINDOW);
    return this.#stops.length >= 3 || this.#total >= 24;
  }
  get #total() { return this.#stops.reduce((n, s) => n + s.length, 0); }
  get summary() { return `${this.#stops.length}× za 5 min, spolu ${Math.trunc(this.#total / 2)} s`; }
}

/** Najväčší súbor v rovnakom jazyku, ktorý je citeľne menší než ten, čo sa seká. Kde veľkosť chýba (Sosáč), rozhodne nižšia kvalita. */
export function smaller(pool, { lang, size, quality }, isUsable = () => true) {
  let best = null, least = Infinity;
  for (const s of pool) {
    if (s.lang !== lang || !isUsable(s)) continue;
    let cost = (s.quality === Q.sd ? 8 : 0) + (s.isHeavy ? 4 : 0) + s.risk * 2;
    if (size != null && s.size != null) { if (s.size > size * 0.8) continue; if (s.size > size * 0.6) cost += 2; }
    else { if (s.quality === Q.unknown || s.quality >= quality) continue; cost += 1; }
    if (cost < least || cost === least && (s.size ?? 0) > (best.size ?? 0)) { best = s; least = cost; }
  }
  return best;
}

// MARK: Nahlásené súbory

export const REASONS = ['title', 'sound', 'subtitles'];
export const reasonLabel = (r, isSeries) => r === 'sound' ? 'Zlý zvuk' : r === 'subtitles' ? 'Zlé titulky' : isSeries ? 'Iný seriál alebo časť' : 'Iný film';
/** „tt0133093#1y2p0ij32e8e7“, rovnaké ako v iPhone: pri inom titule môže byť ten istý súbor správny. */
export function reportKey(video, identity) {
  let n = 0xcbf29ce484222325n;
  for (const b of new TextEncoder().encode(identity)) n = BigInt.asUintN(64, (n ^ BigInt(b)) * 0x100000001b3n);
  return `${video}#${n.toString(36)}`;
}
/** Dôvod, pre ktorý sa súbor pri tomto videu neponúka, inak null. */
export function reasonsFor(video) {
  const all = store.reports(), hasAny = Object.keys(all).some(k => k.startsWith(video + '#'));
  return identity => hasAny ? all[reportKey(video, identity)]?.[0] ?? null : null;
}
export const report = (video, identity, reason) => store.setReport(reportKey(video, identity), reason);

// MARK: Správa o chybe

const SECRETS = [/[a-z][a-z0-9+.-]*:\/\/\S+/gi, /\b(?:pass(?:word)?|pwd|heslo|login|user(?:name|id)?|wst|token|hash|key|sosac)[=:]\S+/gi, /\S+@\S+\.\S+/g, /\b[0-9a-f]{20,}\b/gi];
/** Adresy, mená ani heslá sa do správy nepíšu, toto je poistka. */
export const clean = text => SECRETS.reduce((t, r) => t.replace(r, '…'), String(text));

/** Čo sa pri posledných filmoch dialo. */
export const log = {
  films: () => store.read('playLog', []),
  begin(title) {
    const all = this.films();
    // Keď to tu ostalo z minula, Kino skončilo počas filmu.
    if (store.read('playLogOpen', false)) this.add('Kino sa počas prehrávania zatvorilo');
    if (all.at(-1)?.title !== title) all.push({ title, lines: [] });
    store.write('playLog', all.slice(-6)); store.write('playLogOpen', true);
  },
  end() { store.write('playLogOpen', false); },
  add(text) {
    const all = this.films(), film = all.at(-1);
    if (!film) return;
    film.lines.push([Date.now(), clean(text)]);
    // Začiatok povie, čo sa pustilo, koniec, ako to dopadlo.
    if (film.lines.length > 40) film.lines.splice(12, 1);
    store.write('playLog', all);
  },
};

// MARK: Koniec predplatného

const PLANS = { webshare: ['VIP na Webshare', 'webshare.cz'], sosac: ['Premium na Streamuj.tv', 'streamuj.tv'] };
const midnight = t => new Date(t).setHours(0, 0, 0, 0), DAY = 86_400_000;
/** Týždeň vopred a týždeň potom; kto si ho nepredĺžil zámerne, tomu by stále zavadzalo. */
export function planNotice(key, plan, now = Date.now()) {
  if (!plan?.ends) return null;
  let days = Math.round((midnight(plan.ends) - midnight(now)) / DAY);
  // Kým účet prehráva, predplatné platí, nech je dátum akýkoľvek. Prázdny účet pred koncom znamená zlé heslo.
  if (Math.abs(days) > 7 || (plan.isPaid ? days < 0 : days > 0)) return null;
  if (!plan.isPaid) days = Math.min(days, -1);
  const [name, site] = PLANS[key], when = days < 0 ? 'skončilo' : days === 0 ? 'končí dnes' : days === 1 ? 'končí zajtra' : `končí o ${plural(days, 'deň', 'dni', 'dní')}`;
  return { key, days, title: `${name} ${when}`, text: `${days < 0 ? 'Filmy odtiaľ teraz nepôjdu.' : 'Potom filmy odtiaľ nepôjdu.'} Predĺžite ho na ${site}.`,
           mark: `${midnight(plan.ends)} ${days < 0 ? 'po' : days <= 1 ? 'zajtra' : 'skoro'}` };
}
export const planNotices = () => Object.entries(store.plans()).map(([k, p]) => planNotice(k, p)).filter(n => n && store.read('plansRead', {})[n.key] !== n.mark);
export const markRead = n => { store.write('plansRead', { ...store.read('plansRead', {}), [n.key]: n.mark }); store.touchPlans(); };

// MARK: Kedy film skončí a čo sa stihne

/** „Skončí o 22:40“, keď pôjde bez prestávky. */
export function endText(remaining, now = Date.now()) {
  if (!(remaining >= 60 && remaining < 86_400)) return null;
  return 'Skončí o ' + hourText(now + remaining * 1000);
}
/** „22:30“ */
export const hourText = t => { const d = new Date(t); return `${d.getHours()}:${String(d.getMinutes()).padStart(2, '0')}`; };

/** Kratší film sa pri „Stihnem do…“ nehľadá, TMDB pri takých dĺžku často ani nevie. */
export const SHORTEST = 40;
export const minutesTo = (until, now = Date.now()) => Math.floor((until - now) / 60_000);
export const isOver = (until, now = Date.now()) => minutesTo(until, now) < SHORTEST;
/** Každá polhodina od najbližšej hodiny, zhruba do piatich hodín. */
export function timeChoices(now = Date.now()) {
  const d = new Date(now + 3_600_000), m = d.getMinutes() * 60 + d.getSeconds() + d.getMilliseconds() / 1000, first = d.getTime() + (Math.ceil(m / 1800) * 1800 - m) * 1000;
  return Array.from({ length: 9 }, (_, i) => Math.round(first + i * 1_800_000));
}
/** Rozpozerané filmy, ktorých zvyšok sa stihne. */
export const finishable = (items, until, now = Date.now()) => items.filter(r => r.target.type === 'movie' && r.remaining > 0 && now + r.remaining * 1000 <= until);
