// Pravidlá appky Kino: jazyk zvuku, kvalita, veľkosť a zvuk zdroja.
// Prenesené zo súborov Language.swift a VideoQuality.swift; výsledky sa porovnávajú s nimi.

export const fold = s => s.normalize('NFD').replace(/\p{M}+/gu, '').normalize('NFC');
export const lines = s => s.split(/[\n-\r\u0085\u2028\u2029]/);
export const tokens = s => s.split(/[^\p{L}\p{M}\p{N}]+/u).filter(Boolean);
export const join = (parts, by) => parts.filter(p => p != null).join(by);
export const plural = (n, one, few, many) => `${n} ${n === 1 ? one : n > 1 && n < 5 ? few : many}`;
const words = s => new Set(s.split(/\s+/).filter(Boolean));
const isUpper = s => s === s.toUpperCase();
const isLower = s => s === s.toLowerCase();

// MARK: Slová v názve súboru

const TECHNICAL = words(`2160p 1440p 1080p 1080i 1080 720p 720i 720 576p 480p 4k uhd fhd fullhd hd sd web webdl webrip bluray bdrip brrip
  hdrip dvdrip dvd hdtv tvrip x264 x265 h264 h265 hevc xvid divx`);

export const isYear = t => /^(?:19|20)\p{N}{2}$/u.test(t);
/** Rok alebo technický údaj; pred ním je názov filmu, za ním už len popis súboru. */
export const isMarker = t => isYear(t) || TECHNICAL.has(t);

// MARK: Jazyk

/** Poradie = priorita v zozname (SK, potom CZ, potom EN). */
export const LANG = { sk: 0, cz: 1, en: 2, unknown: 3, other: 9 };
export const langBadge = l => ['SK', 'CZ', 'EN'][l] ?? '?';
/** Pri anglickom (alebo neoznačenom) zvuku hľadáme slovenské, inak české titulky. */
export const wantsSubtitles = l => l === LANG.en || l === LANG.unknown;

// Zmienky o titulkoch nie sú jazykom zvuku. „EN titulky CZ“ je anglický zvuk s českými titulkami.
const subtitlePhrase = (() => {
  const word = String.raw`(?:titulk\w*|titl|tit|subs?|subtitles?)`;
  const gap = String.raw`[\s.:+-]*`;
  const ours = String.raw`(?:cz|sk|cs|czech|slovak|cesk\w*|slovensk\w*)`;
  const list = ours + String.raw`(?:(?:\s*[/,+&]\s*|[\s.]+(?:a|i|and)[\s.]+)` + ours + String.raw`\b)*`;
  const english = String.raw`(?:en|eng|english|anglick\w*)`;
  const parts = [
    word + gap + list,
    list + gap + String.raw`(?:forced|vynut\w*|vynuc\w*)?` + gap + word,
    String.raw`(?:cz|sk|cs)` + gap + 'forced',
    english + gap + word + String.raw`\b(?!` + gap + ours + String.raw`\b)`,
    word + gap + english,
  ];
  return new RegExp(String.raw`\b(?:` + parts.join('|') + String.raw`)\b`, 'giu');
})();

const SK = words('slovak slovensky slovencina slovenska slovenske slk svk');
const CZ = words('czech cesky cestina ceska ceske cze');
const EN = words('english anglicky eng');
const OTHER = words(`german deutsch french francais russian polish polski hungarian magyar spanish espanol italian italiano japanese korean
  hindi tamil telugu turkish portuguese dutch ukrainian arabic chinese thai hebrew greek romanian bulgarian croatian serbian swedish
  norwegian danish finnish`);
// Skratky len VEĽKÝMI písmenami (inak by sme zhodili „it“, „de“, „ces“ v názvoch).
const SK_CODES = words('SLO');
const CZ_CODES = words('CS CES');
const OTHER_CODES = words('DE FR RU PL HU ES JP KR NL GER FRE FRA RUS POL HUN SPA ITA JPN KOR HIN TUR POR UKR TAM TEL CHI ARA');

const gluedCodes = /^((?:cz|sk|en)+)(?:dabing|dabbing|dab|dubbing|dub|audio|zvuk|titulk\w*|titl|tit|subs?|forced|[257][01]?)?$/u;
const dubbed = /(?<!\bbez )\b(?:dabing|dabovan\w*|dab)\b/iu;
const website = /(?:https?:\/\/|www\.)\S+|(?<![\w.-])(?=[\w-]*[a-z])[\w-]+\.(?:cz|sk|com|net|org|eu|to|tv|info)(?![\w-]|\.\w)|\b(?:webshare|csfd|titulky|sosac|fastshare|uloz|ulozto|sktorrent|cztorrent)\.(?:cz|sk|com|net|eu|to|tv)\b/giu;
const labelled = /^\s*(\p{L}{2,})\s+-\s+(?:SD|HD|FHD|UHD|4K)\b/imu;
const FLAGS = [['🇸🇰', 'sk'], ['🇨🇿', 'cz'], ['🇬🇧', 'en'], ['🇺🇸', 'en'], ...['🇩🇪', '🇫🇷', '🇷🇺', '🇵🇱', '🇭🇺', '🇪🇸', '🇮🇹', '🇯🇵', '🇰🇷'].map(f => [f, 'other'])];

/** Bez diakritiky, podčiarkovníkov a adries stránok. */
const prepare = raw => fold(raw.replaceAll('_', ' ')).replace(website, ' ');

function codes(token) {
  const low = token.toLowerCase();
  // „sken“ je aj obyčajné slovo.
  if (low === 'sken' && !isUpper(token)) return [];
  const m = gluedCodes.exec(low);
  if (!m) return [];
  const body = m[1], out = [];
  if (body.includes('cz')) out.push('cz');
  if (body.includes('sk')) out.push('sk');
  if (body.endsWith('en') || body.startsWith('en')) out.push('en');
  return out;
}

const MARKS = words(`dab dabing dabbing dabingu dabovane dabovany dabovana dabovano dub dubbed dubbing dual multi titulky titulkami tit titl
  titulkovane sub subs subbed subtitles forced zvuk audio`);

/** Údaj o jazyku, dabingu alebo titulkoch: v názve súboru sa pri ňom končí názov filmu. */
export function isMark(token) {
  const low = token.toLowerCase(), short = codes(token);
  if (short.length) return !(short.length === 1 && short[0] === 'en') || low.length > 2 || isUpper(token);
  return MARKS.has(low) || SK.has(low) || CZ.has(low) || EN.has(low) || OTHER.has(low)
    || SK_CODES.has(token) || CZ_CODES.has(token) || OTHER_CODES.has(token);
}

function detect(raw, stripSubtitles) {
  const out = new Set();
  for (const [f, l] of FLAGS) if (raw.includes(f)) out.add(l);
  let text = prepare(raw);
  if (stripSubtitles) text = text.replace(subtitlePhrase, ' ');
  for (const line of lines(text)) {
    let afterTitle = false;
    for (const t of tokens(line)) {
      const low = t.toLowerCase(), short = codes(t);
      if (short.length === 1 && short[0] === 'en') {
        // Malé „en“ je v cudzích názvoch slovo, preto sa ráta až za rokom alebo kvalitou.
        if (isUpper(t) || afterTitle) out.add('en');
      } else if (short.length) short.forEach(s => out.add(s));
      else if (SK.has(low) || SK_CODES.has(t)) out.add('sk');
      else if (CZ.has(low) || CZ_CODES.has(t)) out.add('cz');
      else if (EN.has(low)) out.add('en');
      else if (OTHER.has(low) || OTHER_CODES.has(t)) out.add('other');
      if (isMarker(low)) afterTitle = true;
    }
  }
  if (!out.size && dubbed.test(text)) out.add('cz');
  return out;
}

/** Jazyk zvuku zdroja podľa textu (názov, popis, názov súboru). */
export function classify(parts, addonName) {
  const text = join(parts, '\n'), found = detect(text, true);
  for (const l of ['sk', 'cz', 'en', 'other']) if (found.has(l)) return LANG[l];
  // Sosáč má český obsah aj bez značky v názve; iný jazyk však vždy uvádza.
  if (fold(addonName).toLowerCase().includes('sosac')) return labelled.test(text) ? LANG.other : LANG.cz;
  return LANG.unknown;
}

/** Slovenské a české titulky, ktoré zdroj uvádza v texte. */
export function subtitleLanguages(parts) {
  const text = prepare(join(parts, '\n')), out = new Set();
  for (const m of text.matchAll(subtitlePhrase)) detect(m[0].toUpperCase(), false).forEach(l => out.add(l));
  return ['sk', 'cz'].filter(l => out.has(l)).map(l => LANG[l]);
}

/** Jazyk stopy z jej názvu (null = nepoznáme). */
export function classifyTrack(name) {
  const found = detect(name, false);
  for (const l of ['sk', 'cz', 'en']) if (found.has(l)) return LANG[l];
  return null;
}

// MARK: Kvalita

export const Q = { unknown: 0, sd: 1, hd: 2, fullHD: 3, above: 4 };
/** Od tejto veľkosti sa zdroje neponúkajú. */
export const MAX_SIZE = 20e9;
export const qualityLabel = q => [null, 'SD', 'HD', 'Full HD'][q] ?? null;
export const formatSize = n => n >= 1e9 ? `${(n / 1e9).toFixed(1).replace('.', ',')} GB` : `${Math.trunc(n / 1e6)} MB`;

const gluedSize = /(?<![a-z0-9])(?:f?hd)?(2160|1440|1080|720|576|480|360)[pi]/g;
const widthPattern = /\b(\d{3,4})\s?[x×]\s?\d{3,4}\b/;
const sizePattern = /(?<![\w.,])(\d{1,5}(?:[.,]\d{1,2})?)\s?(GB|GiB|MB|MiB)\b/i;

export function detectQuality(parts) {
  const text = join(parts, ' ').toLowerCase(), t = new Set(tokens(text));
  for (const m of text.matchAll(gluedSize)) t.add(m[1] + 'p');
  const has = (...w) => w.some(x => t.has(x));
  // Presné rozlíšenie má prednosť: „4K remaster 1080p“ je Full HD.
  if (has('2160p', '2160', '4320p', '4320', '1440p')) return Q.above;
  const w = widthPattern.exec(text);
  if (w) { const n = +w[1]; return n > 1920 ? Q.above : n > 1280 ? Q.fullHD : n >= 1200 ? Q.hd : Q.sd; }
  if (has('1080p', '1080i', '1080')) return Q.fullHD;
  if (has('720p', '720i', '720')) return Q.hd;
  if (has('576p', '576i', '480p', '480i', '360p')) return Q.sd;
  if (has('4k', 'uhd', '8k')) return Q.above;
  if (has('fhd', 'fullhd') || text.includes('full hd') || text.includes('full-hd')) return Q.fullHD;
  if (has('hd')) return Q.hd;
  if (has('sd', 'dvdrip')) return Q.sd;
  return Q.unknown;
}

const OLD_FORMATS = ['avi', 'xvid', 'divx', 'dvd', 'dvd5', 'dvd9', 'dvdscr', 'vhs', 'vhsrip', 'tvrip', 'satrip', 'dvbrip', 'mpg', 'wmv'];
const HD_ORIGINS = ['bluray', 'brrip', 'bdrip', 'web', 'webdl', 'webrip', 'hdtv', 'hdrip'];

/** Odhad, keď rozlíšenie v názve nie je: podľa pôvodu, formátu a veľkosti súboru. */
export function estimateQuality(parts, size, isEpisode) {
  const text = join(parts, ' ').toLowerCase(), t = new Set(tokens(text));
  if (OLD_FORMATS.some(x => t.has(x))) return Q.sd;
  const isHD = HD_ORIGINS.some(x => t.has(x)) || text.includes('blu-ray');
  if (size == null) return isHD ? Q.hd : Q.unknown;
  // Časť seriálu trvá asi polovicu filmu.
  const film = isEpisode ? size * 2.2 : size;
  if (film >= (isHD ? 4.5e9 : 5e9)) return Q.fullHD;
  return film >= (isHD ? 0.9e9 : 2e9) ? Q.hd : Q.unknown;
}

/** Prvá veľkosť v texte, napr. „4.2 GB“ alebo „850 MB“. */
export function sizeIn(parts) {
  const m = sizePattern.exec(join(parts, ' '));
  return m ? parseFloat(m[1].replace(',', '.')) * (/^g/i.test(m[2]) ? 1e9 : 1e6) : null;
}

export function isTooBig(size, parts) {
  if (size != null) return size >= MAX_SIZE;
  const t = new Set(tokens(join(parts, ' ').toLowerCase()));
  return ['remux', 'bdremux', 'bdmv', 'iso'].some(x => t.has(x));
}

// MARK: Nahrávka z kina

const certain = /(?<![a-z0-9])(?:(?:hd|hq)[ .-]?cam(?:[ .-]?rip)?|(?:hd|hq)[ -]?t[sc](?:[ .-]?rip)?|(?:cam|ts)[ .-]?rip|tele[ .-]?(?:sync|cine)|kino[ .-]?(?:rip|zaznam)|(?:zaznam|nahravka|natocen[aeoy]|obraz|rip)[ .-]+[zv][ .-]+kin[aeu])(?![a-z0-9])/i;
const BROADCAST = ['hdtv', 'dvb', 'dvbt', 'dvbs', 'dvbt2', 'tvrip', 'satrip', 'iptv', 'pvr', '1080i'];

function isRecording(raw) {
  const line = fold(raw.replaceAll('_', ' '));
  if (certain.test(line)) return true;
  // Samotné „CAM“ a „TS“ môžu byť aj slovom v názve („Nanny Cam“) alebo príponou súboru („film.ts“).
  const all = tokens(line), low = all.map(t => t.toLowerCase()), loud = all.map(isUpper);
  for (let i = 0; i < low.length; i++) {
    const t = low[i];
    if (!(t === 'cam' || t === 'ts' || t === 'tc' && loud[i])) continue;
    if (all.length === 1) return true;
    if (i === 0) continue;
    if (t === 'ts') {
      const isExtension = i === all.length - 1 && line.toLowerCase().trim().endsWith('.ts');
      if (isExtension || low[i - 1] === 'video' || BROADCAST.some(b => low.includes(b))) continue;
    }
    if (low.slice(0, i).some(isMarker)) return true;                                    // Novinka 2026 CAM
    if (!loud[i]) continue;
    if (all.every((x, j) => loud[j] && x.length <= 4)) return true;                     // CZ - CAM
    if (t !== 'tc' && all.slice(0, i).some(x => x.length > 2 && /\p{Ll}/u.test(x))) return true;  // Novinka CAM 2026
  }
  return false;
}

/** CAM, TS, HDTS, TELESYNC, kinorip… */
export const fromCinema = parts => parts.filter(p => p != null).flatMap(lines).some(isRecording);

// MARK: Zvuk

const atmos = /\batmos\b/i;
const withCodec = /(?:\bDDP?|\bDD\+|\bE?-?AC-?3|\bDTS(?:-?HD)?(?:[ ._-]?MA)?|\bAAC|\bTrueHD|\bFLAC)[ ._-]*(7|5|2)[ ._]([01])(?!\d)(?!\s?[GM]i?B)/i;
const bare = /(?<!\d)(?<!\d[.,])(7|5)\.(1)(?!\d)(?!\s?[GM]i?B)/i;

/** „5.1“, „7.1“, „Atmos“ alebo „stereo“, ak to zdroj uvádza. */
export function audioFormat(parts) {
  const text = join(parts, ' ');
  if (atmos.test(text)) return 'Atmos';
  for (const p of [withCodec, bare]) {
    const m = p.exec(text);
    if (m) return m[1] === '2' ? 'stereo' : `${m[1]}.${m[2]}`;
  }
  return null;
}

// MARK: Čo prehrá prehliadač televízora

/** Na projektore overené: AVI a zvuk DTS nejdú, MKV s H.264, HEVC, AC3 a E-AC3 áno.
 *  0 = nič tomu nebráni, 1 = nie je isté, 2 = neprehrá sa. */
export function playRisk(parts, url) {
  const text = fold(join(parts, ' ')).toLowerCase(), t = new Set(tokens(text));
  const path = (url ?? '').split(/[?#]/)[0].toLowerCase();
  if (/\.(?:avi|wmv|divx|mpe?g|vob|iso|flv|rmvb|ogm)(?![a-z0-9])/.test(text) || /\.(?:avi|wmv|divx|mpe?g|vob|iso|flv|rmvb|ogm)$/.test(path)
    || t.has('xvid') || t.has('divx')) return 2;
  const isDTS = /(?<![a-z0-9])dts(?![a-z]|\d{4})/.test(text) || t.has('dtshd');
  const isTrueHD = /(?<![a-z0-9])truehd/.test(text);
  if (!isDTS && !isTrueHD) return 0;
  // „CZ AC3 + EN DTS“: prvá stopa môže byť tá, ktorá ide.
  return /(?<![a-z0-9])(?:e?-?ac-?3|ddp?(?=[ ._+]?[257])|dd\+|aac|eac3)/.test(text) || isTrueHD && !isDTS ? 1 : 2;
}
export { isUpper, isLower };
