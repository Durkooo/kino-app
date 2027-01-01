// Patrí súbor k hľadanému titulu? Prenesené z TitleMatch.swift, poradie krokov je zámerne rovnaké.
import { fold, tokens as releaseTokens, isMarker, isMark, isYear } from './rules.js';

export const MATCH = { right: 0, unsure: 1, other: 2 };

// MARK: Slová

const set = s => new Set(s.split(/\s+/).filter(Boolean));
const ARTICLES = set('the a an and');
const PARTS = set('part pt chapter kapitola cast casti dil dilu diel dielu vol volume epizoda episode ep');
const ROMANS = { ii: 2, iii: 3, iv: 4, vi: 6, vii: 7, viii: 8, ix: 9, xi: 11, xii: 12, xiii: 13 };
/** Jedno písmeno je číslom len na konci názvu alebo pri slove „časť“ („Rocky V“, nie „V hlave“). */
const LONE = { i: 1, v: 5, x: 10 };
const NUMERALS = new Map(Object.entries({
  1: 'one first prvni prva prvy prve jedna', 2: 'two second druhy druha druhe dva dve', 3: 'three third treti tretia tretie tri',
  4: 'four fourth ctvrty ctvrta ctvrte stvrty stvrta stvrte ctyri styri', 5: 'five fifth paty pata pate piaty piata piate pet',
  6: 'six sixth sesty sesta seste siesty siesta sieste sest', 7: 'seven seventh sedmy sedma sedme siedmy siedma siedme sedm sedem',
  8: 'eight eighth osmy osma osme osm osem', 9: 'nine ninth devaty devata devate deviaty deviata deviate devet',
  10: 'tenth desaty desata desate desiaty desiata desiate deset', 11: 'eleven', 12: 'twelve dvanact dvanast', 13: 'thirteen trinact trinast',
}).flatMap(([n, w]) => w.split(' ').map(x => [x, +n])));
const own = (o, k) => Object.hasOwn(o, k) ? o[k] : null;
const isInt = t => /^\d+$/.test(t);
const isLetters = t => /^\p{L}+$/u.test(t);

/** Slovo: text (rímske čísla a číslovky sú číslice), number, sure, byPart, stop, year. */
function toWords(segments) {
  return segments.map(segment => {
    // „A“ v „M*A*S*H“ nie je člen.
    const isInitial = i => i >= 0 && i < segment.length && segment[i].length === 1 && isLetters(segment[i]);
    const kept = segment.filter((t, i) => !ARTICLES.has(t.toLowerCase()) || isInitial(i) && (isInitial(i - 1) || isInitial(i + 1)));
    const all = kept.length ? kept : segment, low = all.map(t => t.toLowerCase());
    const values = low.map(t => (t.length <= 2 && isInt(t) && +t > 0 ? +t : null) ?? own(ROMANS, t) ?? own(LONE, t) ?? NUMERALS.get(t) ?? null);
    const isPart = low.map((t, i) => PARTS.has(t) && (i > 0 && values[i - 1] != null || i + 1 < low.length && values[i + 1] != null));
    const stops = all.map(isStop), out = [];
    all.forEach((_, i) => {
      if (isPart[i]) return;
      const t = low[i], byPart = i > 0 && isPart[i - 1] || i + 1 < low.length && isPart[i + 1];
      const isLast = i + 1 === low.length || stops[i + 1];
      const written = isInt(t) || own(ROMANS, t) != null;
      const number = own(LONE, t) == null || byPart || i > 0 && isLast ? values[i] : null;
      out.push({
        text: number != null ? String(number) : t, number, sure: number != null && (written || byPart), byPart: number != null && byPart,
        stop: stops[i] && number == null, year: isYear(t) ? +t : null,
      });
    });
    return out;
  });
}

/** Slová textu bez diakritiky; zlepené časti oddelené: „Story5CZ“, „5CZ“, „2026CZ“, „13th“. „F9“ či „1080p“ ostáva. */
const titleTokens = text => releaseTokens(text).flatMap(pieces);

function pieces(t) {
  if (!/\p{N}/u.test(t) || !/\p{L}/u.test(t) || isStop(t)) return [t];
  const head = /^\p{N}*/u.exec(t)[0], rest = t.slice(head.length);
  if (head && !/\p{N}/u.test(rest)) {
    if (head.length <= 2 && ['st', 'nd', 'rd', 'th'].includes(rest.toLowerCase())) return [head];
    if ((head.length <= 2 || isYear(head)) && isStop(rest)) return [head, rest];
  }
  const word = /^\p{L}*/u.exec(t)[0], digits = /^\p{N}*/u.exec(t.slice(word.length))[0], tail = t.slice(word.length + digits.length);
  if ((digits.length <= 2 || isYear(digits)) && (word.length >= 3 || PARTS.has(word.toLowerCase())) && (!tail || isStop(tail)))
    return [word, digits, tail].filter(Boolean);
  return [t];
}

const technical = /^(?:\d{3,4}[pi]\w*|[xh]26[45]\w*|\d{1,2}(?:bit|ch|fps)|\d+(?:[gm]i?b|[km]bps)|e?ac3\w*|dts\w*|aac\w*|ddp?\d*|truehd|atmos|flac|mp[34]|avc|av1|hevc|xvid|divx|(?:web|hd|dvd|bd|br|tv|sat|vhs|vod|cam|ts|kino|blu|bluray)(?:rip|dl|tv|scr|cam|ts)?|(?:bd)?remux|brip|uhd|hdr\d*|sdr|dv|[23]d|h?sbs|hou|cd\d|dvd\d|v\d|\d?x(?:cz|sk|en)\w*)$/;
/** V názve súboru sa tu končí názov filmu. */
const isStop = token => { const low = token.toLowerCase(); return isMarker(low) || isMark(token) || technical.test(low); };

// MARK: Hľadaný názov

const separator = /\s*[:|()[\]!?–—]\s*|\s+-\s+/g;
const joined = list => list.length ? list.map(w => w.text).join('') : null;

/** Jeden z názvov titulu: „Toy Story 5: Príbeh hračiek“ → séria „toy story“, číslo 5, podnázov „pribeh hraciek“. */
export function titleName(name) {
  const segments = toWords(fold(name).replace(separator, '\n').split('\n').map(titleTokens)).filter(s => s.length);
  const all = segments.flat();
  if (!all.length) return null;
  // Poradové číslo stojí na konci časti názvu alebo pri slove „časť“, nikdy nie na začiatku („12 opíc“).
  let at = null, i = 0;
  for (const s of segments) s.forEach((w, k) => {
    if (i > 0 && w.number != null && (k === s.length - 1 || w.byPart)) at = i;
    i++;
  });
  const full = joined(all);
  if (at != null) {
    const head = joined(all.slice(0, at)), sub = joined(all.slice(at + 1));
    return { full, number: all[at].number, head, sub, bare: (head ?? '') + (sub ?? ''),
             words: [...all.slice(0, at), ...all.slice(at + 1)].map(w => w.text), prefix: all.slice(0, at).map(w => w.text) };
  }
  const last = segments.length > 1 ? segments.at(-1).length : 0;
  const words = all.map(w => w.text);
  return { full, number: null, bare: full, words, prefix: words,
           head: last ? joined(all.slice(0, -last)) : null, sub: last ? joined(all.slice(-last)) : null };
}

/** Film alebo seriál, s ktorým sa názov súboru porovnáva.
 *  parts = názov série a poradie v nej podľa TMDB: „Avatar“, 2 z 3. aliases = názvy z iných trhov. */
export function knownTitle({ names, aliases = [], years = [], votes = 0, parts = [], season = null }) {
  const seen = new Set(), fresh = n => n && !seen.has(n.full) && seen.add(n.full);
  const main = names.map(titleName).filter(fresh);
  // Samotný názov série patrí prvému filmu, nie jej druhému dielu.
  const series = new Set([...main.filter(n => (n.number ?? 1) > 1).map(n => n.head).filter(Boolean), ...parts.filter(p => p.number > 1).map(p => p.name)]);
  const more = aliases.map(titleName).filter(n => n && !series.has(n.full) && fresh(n));
  const all = [...main, ...more];
  return {
    names: main, aliases: more, years: [...new Set(years.filter(y => y != null))], votes, parts,
    numbers: new Set([...all.map(n => n.number), ...parts.map(p => p.number), season].filter(n => n != null)),
    vocabulary: new Set(all.flatMap(n => [...n.words, n.full, n.bare, n.head, n.sub].filter(x => x != null))),
  };
}

/** Poradie v sérii, ktoré v názve nie je: „Avatar: Cesta vody“ sa medzi súbormi volá „Avatar 2“.
 *  names = názvy všetkých dielov v jednom jazyku (titleName), podľa dátumu premiéry. */
export function seriesParts(index, names) {
  const mine = names[index];
  if (!mine) return [];
  const starts = names.map(n => new Set((n?.prefix ?? []).map((_, i) => n.prefix.slice(0, i + 1).join(''))));
  const numbered = names.map(n => n?.number != null ? n.prefix.join('') : null);
  // Spoločný začiatok názvov: „Harry Potter“. Z dvoch pre tie isté diely platí dlhší.
  const phrases = new Map(), own = mine.prefix.map((_, i) => mine.prefix.slice(0, i + 1).join(''));
  for (const p of [...numbered.filter(n => n != null), ...own]) {
    if (p.length < 3) continue;
    const members = names.map((_, i) => i).filter(i => starts[i].has(p)), key = members.join();
    if (members.length >= 2 && (phrases.get(key)?.p.length ?? 0) <= p.length) phrases.set(key, { members, p });
  }
  const out = [];
  for (const { members, p } of phrases.values()) {
    if (numbered[index] === p) continue;
    // Čísla v názvoch ostatných dielov prezradia, či sa rátajú len tieto diely, alebo celá séria.
    const given = members.filter(i => numbered[i] === p), at = members.indexOf(index);
    if (at >= 0 && given.every(i => members.indexOf(i) + 1 === names[i].number)) out.push({ name: p, number: at + 1, count: members.length });
    else if (given.length && given.every(i => i + 1 === names[i].number)) out.push({ name: p, number: index + 1, count: names.length });
  }
  return out;
}

// MARK: Názov súboru

const CLIPS = set('trailer teaser ukazka ukazky sample soundtrack ost featurette gameplay audiokniha audiobook ebook');
/** Slová, ktoré uploaderi pridávajú k názvu a nič nemenia na tom, o aký film ide. */
const NEUTRAL = set(`film filmy movie cely cele novinka novinky premiera novy nova nove new top super hit kvalita kvalite cinema final verze verzia version edice
  edicia edition extended uncut unrated theatrical directors director cut remastered remaster rezisersky reziserska rozsirena rozsireny
  prodlouzena prodlouzeny predlzena predlzeny necenzurovana necenzurovany special specialni imax open matte proper repack limited internal
  original orig vision dolby walt disney disneys pixar marvel marvels dreamworks netflix hbo max amazon amzn nf dsnp paramount universal
  sony warner lucasfilm illumination nejlepsi najlepsia najlepsi animovany animovana animovane animak rodinny rodinna pohadka rozpravka komedie komedia akcni akcny akcna
  horor horror thriller triler scifi sci fi fantasy drama dobrodruzny dobrodruzna romanticky romanticka valecny vojnovy historicky western
  krimi zivotopisny muzikal dokument detsky detska detske rok vyroba by od www com`);
const fileExtension = /(?:\.(?:mkv|avi|mp4|m4v|ts|m2ts|mov|wmv|mpe?g|divx|webm|flv|vob|iso|ogm|3gp|rmvb|srt|rar|zip))+\s*$/i;
const copyMark = /\s*\(\d{1,2}\)\s*$/i;
/** „5.1“ je zvuk a „1.8 GB“ veľkosť, nie poradové číslo. V „Film.5.1080p“ je päťka naopak číslo. */
const noise = /(?<![\d.,])[1-7][.,][01](?:ch)?(?!\d)|(?<![\d])\d{1,4}(?:[.,]\d{1,2})?\s?(?:gb|gib|mb|mib|kbps|mbps|fps)\b/gi;
const EPISODE_MARKS = [
  /(?<![a-z0-9])s(\d{1,2})[ ._-]{0,3}ep?[ ._]?(\d{1,3})(?:(?:[ ._-]{0,2}ep?|-)(\d{1,3}))?(?![0-9pi])/i,
  /(?<![a-z0-9])(\d{1,2})x(\d{2,3})()(?![0-9])/i,
  /(?<![a-z0-9])(\d{1,2})\.?\s?(?:serie|seria|sezona|season|rada)[ ._,-]{0,3}(\d{1,3})()\.?\s?(?:dil|diel|epizoda|cast|episode)(?![a-z])/i,
  /(?<![a-z])(?:serie|seria|sezona|season)[ ._]?(\d{1,2})[ ._,-]{0,3}(?:dil|diel|epizoda|cast|episode|ep)[ ._]?(\d{1,3})()(?!\d)/i,
];

const isStranger = (w, known) => !w.sure && w.text.length > 1 && !known.has(w.text) && !NEUTRAL.has(w.text) && !isInt(w.text);

class FileTitle {
  constructor(fileName) {
    let decoded = fileName;
    if (fileName.includes('%')) try { decoded = decodeURIComponent(fileName); } catch { /* nie je to zakódovaný názov */ }
    let text = fold(decoded).replaceAll('_', ' ').replace(fileExtension, '').replace(copyMark, '').replace(noise, ' ');
    this.season = null;
    this.episodes = null;
    for (const r of EPISODE_MARKS) {
      const m = r.exec(text);
      if (!m) continue;
      const first = +m[2];
      this.season = +m[1];
      this.episodes = [first, Math.max(first, m[3] ? +m[3] : first)];
      // Za označením časti býva jej názov; meno seriálu je pred ním.
      const before = text.slice(0, m.index);
      text = /\p{L}/u.test(before) ? before : text.slice(m.index + m[0].length);
      break;
    }
    const all = titleTokens(text);
    this.clip = all.map(t => t.toLowerCase()).find(t => CLIPS.has(t)) ?? null;
    this.words = toWords([all])[0];
  }

  /** Súvislé slová, ktoré spolu dajú hľadaný názov. Poradové číslo medzi nimi môže byť navyše: „Avengers 4 Endgame“. */
  find(phrase) {
    if (!phrase) return null;
    for (let start = 0; start < this.words.length; start++) {
      let pos = 0;
      const inserted = [];
      for (let j = start; j < this.words.length; j++) {
        const w = this.words[j];
        if (phrase.startsWith(w.text, pos)) {
          pos += w.text.length;
          if (pos === phrase.length) return { at: [start, j], inserted };
        } else if (j > start && w.number != null && w.sure) inserted.push(w.number);
        else break;
      }
    }
    return null;
  }

  /** Začína sa tým istým miestom aj kratší názov? */
  isPrefix(name, [a, b]) {
    const f = this.find(name);
    return !!f && !f.inserted.length && f.at[0] === a && f.at[1] < b;
  }

  /** Poradové čísla za názvom, po najbližší rok, jazyk alebo technický údaj. */
  numbers(after, byPartOnly = false) {
    const out = [], w = this.words;
    for (let j = after + 1; j < w.length; j++) {
      if (w[j].stop) break;
      if (w[j].number == null || !(w[j].byPart || !byPartOnly)) continue;
      if (w[j].sure || j === after + 1 && (j + 1 === w.length || w[j + 1].stop)) out.push(w[j].number);
    }
    return out;
  }

  /** Je pred názvom alebo za ním slovo, ktoré k filmu nepatrí? */
  strangers([a, b], known) {
    let before = false, after = false;
    for (let j = a - 1; j >= 0 && !this.words[j].stop; j--) before ||= isStranger(this.words[j], known);
    for (let j = b + 1; j < this.words.length && !this.words[j].stop; j++) after ||= isStranger(this.words[j], known);
    return { before, after };
  }

  hasStrangers(known) { return this.words.some(w => !w.stop && isStranger(w, known)); }

  /** Počet písmen na mieste, kde sa názov našiel. */
  length(at) { return at ? this.words.slice(at[0], at[1] + 1).reduce((n, w) => n + w.text.length, 0) : 0; }

  /** Prvý súvislý úsek pred technickými údajmi (súbor môže začínať aj značkou jazyka): [začiatok, slová]. */
  get title() {
    let a = this.words.findIndex(w => !w.stop);
    if (a < 0) return [0, []];
    let b = a;
    while (b < this.words.length && !this.words[b].stop) b++;
    return [a, this.words.slice(a, b)];
  }

  years(at) { return this.words.filter((w, i) => w.year != null && !(at && i >= at[0] && i <= at[1])).map(w => w.year); }
}

const parsed = new Map();
/** Rozobrať názov trvá dlhšie než porovnanie a súborov bývajú stovky. */
function titleOf(fileName) {
  let f = parsed.get(fileName);
  if (!f) { if (parsed.size > 2000) parsed.clear(); parsed.set(fileName, f = new FileTitle(fileName)); }
  return f;
}

// MARK: Porovnanie

/** Od najslabšej zhody po najsilnejšiu. missing a conflict znamenajú iný diel tej istej série,
 *  unnumbered je celý názov aj s podnázvom, len bez čísla: „Sám doma: Ztracen v New Yorku“. */
const FIT = { none: 0, partial: 1, missing: 2, conflict: 3, unnumbered: 4, part: 5, exact: 6 };
const found = (fit = FIT.none, at = null, numbered = false) => ({ fit, at, numbered });
/** Najviac o rok vedľa; neznámy rok neprekáža. */
const isNear = (years, known) => !known.length || years.some(y => known.some(k => Math.abs(k - y) <= 1));

/** Porovnáva súbory s hľadaným titulom. runtime je dĺžka filmu v minútach. */
export class TitleMatcher {
  constructor({ wanted, others = [], isSeries = false, season = null, episode = null, runtime = null }) {
    Object.assign(this, { wanted, others, isSeries, season, episode, runtime, fits: new Map() });
  }

  /** Zhoda s hľadaným titulom. Na ten istý súbor sa Kino pýta viackrát, ráta sa raz. */
  fitOf(file) {
    if (!this.fits.has(file)) this.fits.set(file, this.best(file, this.wanted));
    return this.fits.get(file);
  }

  /** duration = skutočná dĺžka videa v sekundách, ak ju zdroj uvádza. */
  judge(fileName, size = null, duration = null) {
    const file = titleOf(fileName);
    // „2012 CZ.avi“: aj samotný rok môže byť názvom filmu.
    if (!file.words.some(w => !w.stop) && !this.wanted.names.some(n => file.find(n.full))) return MATCH.unsure;
    if (this.isSeries) return this.judgeEpisode(file);
    // Do 100 MB sa zmestí ukážka, celý film nie.
    const match = Math.max(this.judgeFilm(file, size), size != null && size < 100e6 ? MATCH.unsure : MATCH.right);
    if (duration == null || !(this.runtime > 0)) return match;
    const part = duration / (this.runtime * 60);
    // Kratší býva jeden z dvoch diskov alebo iný film, dlhší viac filmov spolu.
    if (part < 0.8 || part > 1.6) return MATCH.other;
    return match === MATCH.unsure && Math.abs(part - 1) <= 0.02 && this.mentionsFile(file) ? MATCH.right : match;
  }

  /** Týka sa súbor hľadaného titulu? */
  mentions(fileName) { return this.mentionsFile(titleOf(fileName)); }

  mentionsFile(f) {
    const a = this.fitOf(f);
    if (a.fit === FIT.none || this.isSeries && !f.episodes) return false;
    // „To“ je v kadejakom názve a „F1 2025“ v každom zázname pretekov.
    if (f.length(a.at) < 4) return a.fit !== FIT.partial && !f.hasStrangers(this.wanted.vocabulary);
    if (a.fit !== FIT.partial) return true;
    return this.isSeries ? (a.at ? a.at[1] - a.at[0] + 1 : 0) > 1 : f.length(a.at) >= 5;
  }

  judgeEpisode(f) {
    if (f.season != null && this.season != null && f.season !== this.season) return MATCH.other;
    if (f.episodes && this.episode != null && (this.episode < f.episodes[0] || this.episode > f.episodes[1])) return MATCH.other;
    const a = this.fitOf(f), years = f.years(a.at);
    // Rok pri časti býva aj rokom série, preto prekáža len starší než celý seriál.
    if (this.wanted.years.length && years.some(y => y < Math.min(...this.wanted.years) - 1)) return MATCH.other;
    if (a.fit === FIT.exact) return f.season == null ? MATCH.unsure : MATCH.right;
    // „Blue Planet III S01E01“ nie je „Blue Planet II“. Bez označenia časti môže byť číslo za názvom jej poradím: „Planet Earth 03“.
    if (a.fit === FIT.conflict && f.season != null) return MATCH.other;
    return this.others.some(o => this.best(f, o).fit === FIT.exact) ? MATCH.other : MATCH.unsure;
  }

  judgeFilm(f, size) {
    const { wanted, others } = this;
    if (f.season != null) return MATCH.other;
    if (f.clip && !wanted.vocabulary.has(f.clip) && (size == null || size < 500e6)) return MATCH.other;
    const a = this.fitOf(f), years = f.years(a.at);
    const sameYear = wanted.years.some(y => years.includes(y));
    const wrongYear = years.length > 0 && !isNear(years, wanted.years);
    const isOther = (level = FIT.exact) => others.some(o => {
      const b = this.best(f, o);
      if (b.fit < level) return false;
      const y = f.years(b.at);
      return !y.length || isNear(y, o.years);
    });
    switch (a.fit) {
      case FIT.exact: {
        if (wrongYear) return a.numbered && !isOther() ? MATCH.unsure : MATCH.other;
        // „Dannyho parťáci – Ocean's Thirteen“ má český názov prvého dielu, ale číslo tretieho.
        if (!a.numbered && wanted.names.some(n => n.number != null && this.fit(f, n, wanted).fit === FIT.conflict)) return sameYear ? MATCH.unsure : MATCH.other;
        // Remake: súbor bez roka je skôr ten starší film.
        const isNamesake = !years.length && others.some(o => {
          const b = this.best(f, o);
          return (b.fit === FIT.exact || b.fit === FIT.part) && (b.numbered && !a.numbered || this.isOlderNamesake(o) && b.numbered === a.numbered);
        });
        return isNamesake ? MATCH.unsure : MATCH.right;
      }
      case FIT.part: return wrongYear ? MATCH.other : sameYear || !isOther() ? MATCH.right : MATCH.other;
      case FIT.unnumbered:
        // Podnázov môžu mať diely spoločný: „Toy Story: Příběh hraček“ je prvý z nich.
        if (wrongYear || !sameYear && isOther()) return MATCH.other;
        return sameYear || others.length ? MATCH.right : MATCH.unsure;
      case FIT.conflict: return sameYear ? MATCH.unsure : MATCH.other;
      case FIT.missing: return sameYear ? MATCH.right : MATCH.other;
      case FIT.partial:
        if (wrongYear || isOther(FIT.part)) return MATCH.other;
        return sameYear && f.length(a.at) >= 5 ? MATCH.right : MATCH.unsure;
      default: return wrongYear || isOther(FIT.part) ? MATCH.other : MATCH.unsure;
    }
  }

  isOlderNamesake(o) {
    if (!this.wanted.years.length || !o.years.length || !(Math.max(...o.years) < Math.min(...this.wanted.years) - 1)) return false;
    return o.votes * 10 >= this.wanted.votes && o.votes > 0;
  }

  best(f, t) {
    let out = found();
    for (const n of t.names) {
      const r = this.fit(f, n, t);
      if (r.fit > out.fit) out = r;
      if (out.fit === FIT.exact) return out;
    }
    for (const r of [...t.aliases.map(n => this.fit(f, n, t)), ...t.parts.map(p => this.fitPart(f, p, t))]) {
      if (r.fit === FIT.exact) r.fit = FIT.part;
      if (r.fit > out.fit) out = r;
    }
    return out;
  }

  fit(f, n, t) {
    // Cudzie slovo navyše môže znamenať iný film; za poradovým číslom je to už len popis.
    const whole = (at, numbered) => {
      const s = f.strangers(at, t.vocabulary);
      return found(!s.before && (numbered || !s.after) ? FIT.exact : FIT.partial, at, numbered);
    };
    const r = f.find(n.full);
    if (r) {
      if (n.number != null) {
        const extra = f.numbers(r.at[1], true)[0];
        if (extra != null && extra !== n.number) return found(FIT.conflict, r.at);
        return whole(r.at, true);
      }
      let next = f.numbers(r.at[1])[0] ?? null;
      // „Toy Story 2 Příběh hraček“ nie je „Toy Story: Příběh hraček“, ale „Avengers 4 Endgame“ je „Avengers: Endgame“.
      if (next == null && r.inserted.length && t.names.some(x => f.isPrefix(x.full, r.at))) next = r.inserted[0];
      if (next != null && next !== 1 && !t.numbers.has(next)) return found(FIT.conflict, r.at);
      return whole(r.at, next != null && t.numbers.has(next));
    }
    if (n.number != null) {
      const bare = f.find(n.bare), h = bare ?? f.find(n.head);
      if (h) {
        const after = f.numbers(h.at[1]);
        if (n.number === 1) return (after[0] ?? 1) === 1 ? whole(h.at, after.length > 0) : found(FIT.conflict, h.at);
        if (after[0] === n.number || h.inserted.includes(n.number)) return whole(h.at, true);
        if (!after.length) {
          const hasSubtitle = bare && n.head != null && n.sub != null;
          return found(h.inserted.length ? FIT.partial : hasSubtitle ? FIT.unnumbered : FIT.missing, h.at);
        }
        return found(FIT.conflict, h.at);
      }
      const s = n.sub && n.sub.length >= 6 ? f.find(n.sub) : null;
      if (s) {
        const after = f.numbers(s.at[1]);
        if (after.includes(n.number)) return whole(s.at, true);
        return found(after.length ? FIT.conflict : FIT.partial, s.at);
      }
    }
    // Chýba len málo podstatné slovo: „Pán prsteňov Spoločenstvo“.
    const [start, title] = f.title, all = new Set(n.words);
    if (title.length && !title.some(w => isStranger(w, all))) {
      const used = new Set(title.map(w => w.text)), numbers = title.filter(w => w.sure && w.number != null).map(w => w.number);
      const size = l => l.reduce((x, w) => x + w.length, 0);
      const covered = size([...all].filter(w => used.has(w))) / Math.max(size([...all]), 1);
      const fits = n.number != null ? (n.number === 1 ? !numbers.length : numbers.includes(n.number)) : numbers.every(x => t.numbers.has(x));
      if (covered >= 0.5 && fits) return found(covered >= 0.75 ? FIT.exact : FIT.partial, [start, start + title.length - 1], numbers.length > 0);
    }
    if (n.number == null) {
      const h = f.find(n.head) ?? (n.sub && n.sub.length >= 8 ? f.find(n.sub) : null);
      if (h) return found(FIT.partial, h.at);
    }
    return found();
  }

  /** „Avatar 2“: číslo nie je v názve filmu, vyplýva z poradia v sérii. */
  fitPart(f, p, t) {
    const r = f.find(p.name);
    if (!r) return found();
    const s = f.strangers(r.at, t.vocabulary);
    if (s.before) return found(FIT.partial, r.at);
    // „Jurský svět 4“ nie je štvrtý z filmov, ktoré sa začínajú slovom „Jurský“.
    const adjacent = f.words[r.at[1] + 1]?.number === p.number, n = f.numbers(r.at[1])[0];
    let fit;
    if (n === p.number) fit = adjacent && (p.number > 1 || !s.after) ? FIT.part : FIT.partial;
    else if (n != null) fit = n <= p.count ? FIT.conflict : FIT.partial;
    else fit = s.after ? FIT.partial : p.number === 1 ? FIT.part : FIT.missing;
    return found(fit, r.at, fit === FIT.part && p.number > 1);
  }
}
