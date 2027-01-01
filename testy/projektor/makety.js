// Umelé odpovede TMDB, Cinemety, addonov a titulkov pre skúšky webového Kina. Nič nejde na internet.
const hash = s => [...String(s)].reduce((a, c) => (a * 31 + c.charCodeAt(0)) >>> 0, 7);
const svg = (w, hgt, seed, text) => { const x = hash(seed) % 360, y = (x + 70) % 360; return `<svg xmlns="http://www.w3.org/2000/svg" width="${w}" height="${hgt}" viewBox="0 0 ${w} ${hgt}"><defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="hsl(${x} 60% 22%)"/><stop offset="1" stop-color="hsl(${y} 70% 62%)"/></linearGradient></defs><rect width="100%" height="100%" fill="url(#g)"/><circle cx="${w * .72}" cy="${hgt * .4}" r="${hgt * .22}" fill="hsl(${y} 80% 75% / .6)"/><text x="50%" y="92%" fill="#fff8" font-size="${hgt / 12}" text-anchor="middle" font-family="sans-serif">${text ?? ''}</text></svg>`; };
const A = ['Tichý', 'Posledný', 'Stratený', 'Červený', 'Nočný', 'Druhý', 'Ľadový', 'Skrytý'], B = ['vlak', 'ostrov', 'svedok', 'prameň', 'strážca domu', 'let do Lisabonu', 'dych', 'kontinent – cesta späť'];
const EN = ['Quiet', 'Last', 'Lost', 'Red', 'Night', 'Second', 'Ice', 'Hidden'], EB = ['Train', 'Island', 'Witness', 'Spring', 'House Guard', 'Flight to Lisbon', 'Breath', 'Continent'];
const LOREM = 'Keď sa po rokoch vráti do mesta, ktoré ju kedysi vyhnalo, zistí, že nikto zo starých susedov si ju nepamätá. Jediná stopa vedie k opustenej stanici za riekou, kde každú noc o tretej zastaví vlak, ktorý v žiadnom poriadku nie je.';
const film = (id, tv) => { const a = id % 8, b = Math.floor(id / 8) % 8, name = `${A[a]} ${B[b]}`, en = `${EN[a]} ${EB[b]}`, date = `${2025 - id % 9}-0${1 + id % 9}-1${id % 9}`;
  return { id, ...(tv ? { name, original_name: en, first_air_date: date } : { title: name, original_title: en, release_date: date }), poster_path: `/p${id}.jpg`, backdrop_path: `/b${id}.jpg`, vote_average: 5 + id % 45 / 10, vote_count: 60 + id * 13, genre_ids: tv ? [18, 80] : [878, 12, 18], overview: LOREM, original_language: 'en', media_type: tv ? 'tv' : 'movie' }; };
const page = (n, tv, from = 0) => ({ page: n, total_pages: 4, results: Array.from({ length: 20 }, (_, i) => film(from + (n - 1) * 20 + i + 1, tv)) });
const people = Array.from({ length: 12 }, (_, i) => ({ id: 900 + i, name: ['Jana Horáková', 'Peter Malý', 'Eva Nová', 'Ivan Kováč'][i % 4] + (i > 3 ? ' ml.' : ''), character: 'Postava ' + i, profile_path: i % 3 ? `/h${i}.jpg` : null }));
const day = d => new Date(Date.now() + d * 864e5).toISOString();
const imdb = (id, tv) => 'tt' + (tv ? 8 : 7) + String(id).padStart(6, '0');
const VID = 'http://127.0.0.1:8123/skuska/';

const discovered = exports.discovered = [];
// Otázky podľa témy alebo jazyka a otázky na hodnotenie z IMDb.
const asked = exports.asked = [], ratings = exports.ratings = [];
function tmdb(u) {
  const p = u.pathname.replace('/3/', ''), q = u.searchParams, n = +(q.get('page') ?? 1);
  if (q.get('api_key') !== 'skusobny') return [401, { status_message: 'zle' }];
  let m;
  if (p.startsWith('discover/')) { discovered.push(`${p.slice(9)} ${n} ${q.get('with_runtime.gte') ?? '-'}-${q.get('with_runtime.lte') ?? '-'} ${q.get('with_genres') ?? '-'}`); const tv = p.endsWith('tv'); const words = q.get('with_keywords'), lang = q.get('with_original_language');
    if (words || lang) {
      asked.push([n, q.get('sort_by'), words, lang, q.get('with_genres'), q.get('without_genres'), q.get('vote_count.gte'), q.get('with_runtime.gte')].map(x => x ?? '-').join(' '));
      if (state.noTopics) return [503, {}];
      const from = words ? 200 : lang === 'sk' ? 320 : lang === 'cs' ? 400 : 250; return [200, lang === 'sk' ? { page: 1, total_pages: 1, results: page(1, false, from).results.slice(0, 5) } : page(n, false, from + (q.get('sort_by').startsWith('vote') ? 11 : q.get('sort_by').startsWith('primary') ? 3 : 0))];
    }
    if (q.get('with_genres') === '37') return [200, { page: 1, total_pages: 1, results: [] }]; return [200, page(n, tv, (q.get('with_watch_providers') ? 30 : 0) + (q.get('sort_by').startsWith('vote') ? 11 : 0) + (q.get('with_genres') ? 5 : 0))]; }
  if (p === 'search/multi' && q.get('query').startsWith('xq')) return [200, { results: [] }];
  if (p === 'search/multi' && q.get('query').startsWith('strat')) return [200, { results: page(1).results.slice(0, 7) }];
  if (p === 'search/multi') return [200, { results: [{ id: 903, media_type: 'person', name: 'Ivan Kováč', profile_path: '/h4.jpg', known_for: [film(3)] }, ...page(1).results.slice(0, 7), ...page(1, true).results.slice(0, 5)] }];
  if (p.startsWith('search/')) return [200, { results: page(1, p.endsWith('tv')).results.filter(f => (f.title ?? f.name) === q.get('query') || (f.original_title ?? f.original_name) === q.get('query')) }];
  if ((m = /^find\/tt([78])(\d+)$/.exec(p))) { const f = film(+m[2], m[1] === '8'); return [200, m[1] === '8' ? { movie_results: [], tv_results: [f] } : { movie_results: [f], tv_results: [] }]; }
  if ((m = /^(movie|tv)\/(\d+)\/external_ids$/.exec(p))) return [200, { imdb_id: imdb(+m[2], m[1] === 'tv') }];
  if ((m = /^person\/(\d+)\/combined_credits$/.exec(p))) return [200, { cast: page(1).results.map(f => ({ ...f, character: 'Niekto' })), crew: [] }];
  if (p.startsWith('find/') && state.posters) return [200, { movie_results: [{ ...film(700 + p.length), poster_path: '/plagat.jpg' }], tv_results: [] }];
  if (p.startsWith('find/')) return [200, { movie_results: [], tv_results: [] }];
  if (p.startsWith('collection/')) return [200, { name: 'Tichý (séria)', parts: [film(1), film(9), film(17)] }];
  if ((m = /^(movie|tv)\/(\d+)$/.exec(p))) {
    const tv = m[1] === 'tv', f = film(+m[2], tv), t = (l, x) => ({ iso_639_1: l, data: x });
    return [200, { ...f, runtime: tv ? undefined : 118, number_of_seasons: tv ? 2 : undefined, genres: f.genre_ids.map(id => ({ id })), imdb_id: imdb(f.id, tv), external_ids: { imdb_id: imdb(f.id, tv) }, belongs_to_collection: !tv && f.id % 8 === 1 ? { id: 5 } : null,
      translations: { translations: [t('sk', { title: f.title, name: f.name, overview: LOREM }), t('cs', { title: f.title && f.title + ' CZ', name: f.name })] }, alternative_titles: { titles: [] }, images: { backdrops: [] },
      recommendations: page(2, tv), similar: page(3, tv), credits: { cast: people, crew: [{ id: 990, name: 'Réžia Osoba', job: 'Director' }] }, aggregate_credits: { cast: people }, created_by: [],
      ...(tv ? { content_ratings: { results: [{ iso_3166_1: 'US', rating: 'TV-MA' }, { iso_3166_1: 'DE', rating: '16' }] } } : { release_dates: { results: f.id % 8 === 5 ? [] : [{ iso_3166_1: 'US', release_dates: [{ certification: 'R', type: 3 }] }, { iso_3166_1: 'SK', release_dates: [{ certification: f.id % 8 === 2 ? 'U' : '12', type: 3 }] }] } }) }];
  }
  return [404, {}];
}
function cinemeta(u) {
  const m = /^\/meta\/(movie|series)\/tt[78](\d+)\.json$/.exec(u.pathname);
  if (u.pathname === '/manifest.json') return [200, manifests.cinemeta];
  const last = /lastVideosIds=tt8(\d+)\.json$/.exec(u.pathname); if (last) { ratings.push(u.pathname); return [200, { metasDetailed: [{ id: 'tt8' + last[1], type: 'series', imdbRating: '9.1' }] }]; }
  if (u.pathname.startsWith('/catalog/')) return [200, { metas: Array.from({ length: 24 }, (_, i) => ({ id: imdb(100 + i), type: 'movie', name: film(100 + i).original_title, poster: `https://images.metahub.space/poster/small/${imdb(100 + i)}/img`, releaseInfo: '2019', imdbRating: '7.1' })) }];
  if (!m) return [u.pathname.startsWith('/meta/') ? 200 : 404, {}];
  const tv = m[1] === 'series', f = film(+m[2], tv), id = imdb(+m[2], tv); ratings.push(u.pathname);
  return [200, { meta: { id, type: m[1], name: f.original_title ?? f.original_name, poster: `https://images.metahub.space/poster/small/${id}/img`, releaseInfo: tv ? '2021–2025' : String(f.release_date).slice(0, 4), runtime: '118 min', imdbRating: '7.4', genres: ['Drama'], description: 'English.',
    videos: tv ? [0, 1, 2].flatMap(s => Array.from({ length: s ? 8 : 2 }, (_, i) => ({ id: `${id}:${s}:${i + 1}`, season: s, number: i + 1, name: `Časť o niečom ${i + 1}`, released: day(s === 2 ? (i - 5) * 7 : -900 + i * 7), thumbnail: `https://image.tmdb.org/t/p/w500/e${s}${i}.jpg`, overview: LOREM }))) : undefined } }];
}
const manifests = {
  cinemeta: { id: 'com.linvo.cinemeta', version: '3', name: 'Cinemeta', resources: ['catalog', 'meta'], types: ['movie', 'series'], idPrefixes: ['tt'], catalogs: [{ type: 'movie', id: 'top', name: 'Popular', extra: [{ name: 'search' }, { name: 'skip' }] }] },
  web: { id: 'web.share', version: '1', name: 'Webshare', resources: ['stream'], types: ['movie', 'series'], idPrefixes: ['tt'], catalogs: [] },
  sosac: { id: 'sosac', version: '2', name: 'SosacTV2', resources: ['catalog', 'meta', 'stream'], types: ['movie', 'series'], idPrefixes: ['sosac2_'], catalogs: [{ type: 'movie', id: 'nove', name: 'Nové filmy', extra: [{ name: 'skip' }] }, { type: 'movie', id: 'hladaj', name: 'Hľadanie', extra: [{ name: 'search', isRequired: true }] }] },
};
const sosacMeta = i => { const f = film(i); return { id: 'sosac2_m' + i, type: 'movie', name: `${f.title} CZ - (${f.original_title}) - CZ - (${f.release_date.slice(0, 4)})`, poster: `https://image.tmdb.org/t/p/w342/p${i}.jpg`, imdbRating: '78' }; };
const stream = (name, title, file, more = {}) => ({ name, title, url: (state.far ? VID.replace('127.0.0.1', 'localhost') : VID) + file, behaviorHints: { filename: title.split('\n')[0], ...more } });
const state = { broken: false, dead: null };
function web(u) {
  if (u.pathname === '/manifest.json') return [200, manifests.web];
  const m = /^\/stream\/(movie|series)\/tt[78](\d+)(?::(\d+):(\d+))?\.json$/.exec(decodeURIComponent(u.pathname));
  if (!m) return [404, {}];
  const tv = m[1] === 'series', f = film(+m[2], tv), en = (f.original_title ?? f.original_name).replaceAll(' ', '.'), sk = (f.title ?? f.name).replaceAll(' ', '.'), y = (f.release_date ?? '').slice(0, 4), part = tv ? `.S0${m[3]}E0${m[4]}` : `.${y}`;
  const s = (b, size) => `${b}\n💾 ${size} GB`;
  const list = [
    stream('Webshare\n1080p', s(`${sk}${part}.1080p.BluRay.x264.SK.dabing.AC3.mkv`, '6.2'), state.broken ? 'chyba.mkv' : 'film.mkv', { videoSize: 6.2e9 }),
    stream('Webshare\n1080p', s(`${sk}${part}.1080p.WEB.CZ.dabing.mkv`, '4.1'), 'film.mkv', { videoSize: 4.1e9 }),
    stream('Webshare\n720p', s(`${en}${part}.720p.WEB-DL.EN.titulky.CZ.mkv`, '2.0'), 'film.mkv', { videoSize: 2e9 }),
    stream('Webshare\n1080p', s(`${en}${part}.1080p.BluRay.DTS.EN.mkv`, '9.0'), 'film.mkv', { videoSize: 9e9 }),
    stream('Webshare\n2160p', s(`${en}${part}.2160p.UHD.CZ.mkv`, '40'), 'film.mkv', { videoSize: 4e10 }),
    stream('Webshare\n1080p', s(`Uplne.Iny.Film.2001.1080p.CZ.mkv`, '5'), 'film.mkv', { videoSize: 5e9 }),
  ];
  if (state.small) list.push(stream('Webshare\n720p', s(`${sk}${part}.720p.SK.dabing.mkv`, '2.4'), 'film.mkv', { videoSize: 2.4e9 }));
  return [200, { streams: +m[2] === 6 ? list.slice(2, 4) : +m[2] === 7 ? [] : list }];
}
function sosac(u) {
  if (u.pathname === '/cs/manifest.json') return [200, manifests.sosac];
  const p = decodeURIComponent(u.pathname);
  if (p.includes('search=')) { const q = /search=(.+)\.json/.exec(p)[1].toLowerCase(); return [200, { metas: Array.from({ length: 60 }, (_, i) => sosacMeta(i + 1)).filter(m => m.name.toLowerCase().includes(q)) }]; }
  if (p.includes('/catalog/')) { const s = +(/skip=(\d+)/.exec(p)?.[1] ?? 0); return [200, { metas: s >= 300 ? [] : Array.from({ length: 100 }, (_, i) => sosacMeta(s + i + 1)) }]; }
  if (p.includes('/meta/')) return [200, { meta: { ...sosacMeta(+/m(\d+)/.exec(p)[1]), runtime: '118 min' } }];
  if (p.includes('/stream/')) return [200, { streams: [{ name: 'Sosáč', title: state.sosacTitle ?? 'CZ 1080p', url: VID + 'film.mp4' }] }];
  return [404, {}];
}
// Webshare: hľadanie, údaje o videu, prihlásenie a odkaz na video. ws.* mení správanie, wsLog zapisuje otázky bez relácie.
const KEY = '0123456789abcdef0123456789abcdef01234567', crypto = require('crypto');
const ws = { vip: 1, days: 120, refused: false, from: 0, tokens: 0, gone: new Set(), down: false }, wsLog = [];
const plainText = s => s.normalize('NFD').replace(/\p{M}/gu, '').toLowerCase();
const wsFiles = () => [...Array(40).keys()].flatMap(i => [i + 1, -(i + 1)]).concat(133093).flatMap(n => {
  if (n === 133093) return [['Matrix 1999 CZ 1080p.mkv', 5e9, 8160, 'H264', [['AC3', 'CZE']]]].map((x, k) => [`m${k}`, ...x]);
  const tv = n < 0, i = Math.abs(n), f = film(i, tv), en = (f.original_title ?? f.original_name).replaceAll(' ', '.'), sk = (f.title ?? f.name).replaceAll(' ', '.'), part = tv ? '.S01E04' : '.' + f.release_date.slice(0, 4), id = (tv ? 's' : 'f') + i + 'x';
  const list = [[`${sk}${part}.1080p.WEB.CZ.dabing.mkv`, 4.1e9, 7080, 'H264', [['AC3', 'CZE']]], [`${en}${part}.mkv`, 3.3e9, 7080, 'H264', [['EAC3', 'SLO'], ['AC3', 'ENG']], '1920x800'], [`${en}${part}.CZ.1080p.mkv`, 8e9, 7080, 'H264', [['DTS', 'CZE']]],
    [`${en}${part}.CZ.1080p.kratky.mkv`, 2.2e9, 1200, 'H264', [['AC3', 'CZE']]], [`${sk}${part}.CZ.1080p.avi`, 1.5e9, 7080, 'MPEG4', [['MP3', 'CZE']]], [`${sk}${part}.CZ.1080p.zamok.mkv`, 3e9, 7080, 'H264', [], null, 1]];
  return list.map((x, k) => [id + k, ...x]);
});
function webshare(name, q) {
  const ok = b => `<?xml version="1.0"?><response><status>OK</status>${b}</response>`, no = c => `<response><status>FATAL</status><code>${c}</code><message>x</message></response>`;
  wsLog.push([name, q.what ?? q.ident ?? q.username_or_email].filter(Boolean).join(' '));
  if (name === 'login') { if (ws.refused || q.password !== KEY || q.digest !== crypto.createHash('md5').update(`${q.username_or_email}:Webshare:${KEY}`).digest('hex')) return no('LOGIN_FATAL_1'); return ok(`<token>T${++ws.tokens}</token>`); }
  if (name === 'user_data') return ok(`<username>x</username><vip>${ws.vip}</vip><vip_days>${ws.days}</vip_days>`);
  if (name === 'search') { const w = plainText(q.what).split(' '); const hit = wsFiles().map(f => [f, w.filter(x => plainText(f[1]).replaceAll('.', ' ').includes(x)).length]).filter(x => x[1]).sort((a, b) => b[1] - a[1]).slice(0, +q.limit); return ok(hit.map(([f]) => `<file><ident>${f[0]}</ident><name>${f[1]}</name><size>${f[2]}</size><password>${f[7] ?? 0}</password></file>`).join('')); }
  if (name === 'file_info') { const f = wsFiles().find(f => f[0] === q.ident), [w, h] = (f[6] ?? '1920x1080').split('x'); return ok(`<length>${f[3]}</length><width>${w}</width><height>${h}</height><video><stream><format>${f[4]}</format><width>1</width></stream></video><audio>${f[5].map(([a, l]) => `<stream><format>${a}</format><language>${l}</language></stream>`).join('')}</audio>`); }
  if (name === 'file_link') { if (ws.gone.has(q.ident)) return no('FILE_LINK_FATAL_1'); const good = +q.wst.slice(1) >= ws.from; return ok(`<link>${good ? 'http://127.0.0.1:8123/skuska/film.mkv?a=1&amp;b=2' : 'https://free.1.dl.webshare.test/pomaly.mkv'}</link>`); }
  return no('NEZNAME');
}
exports.ws = ws; exports.wsLog = wsLog; exports.KEY = KEY;
// Sosáč a Streamuj.tv: zoznamy, hľadanie, seriál, prihlásenie a odkaz na video. so.* mení správanie, soLog zapisuje otázky bez hesla.
const SOKEY = '0123456789abcdef'.repeat(2);
const so = { level: 2, days: 90, refused: false, gone: new Set(), down: false }, soLog = [];
const sosacTitle = (i, tv) => { const f = film(i, tv); return { _id: i, q: 'hd', i: `http://kodi-api.sosac.to/obrazky/300s/${i}.jpg`, b: `http://kodi-api.sosac.to/obrazky/960s/${i}.jpg`, n: i % 50 === 49 ? null : tv ? { cs: f.name, us: f.original_name } : { us: [f.original_title], cs: [f.title] },
  d: ['cz', 'en+cztit'], y: tv ? '2021' : f.release_date.slice(0, 4), m: 74, g: ['Drama'], p: LOREM, l: tv ? null : `film${i}`, dl: 7080 }; };
const sosacPart = (i, s, e) => ({ ...sosacTitle(i, true), _id: i * 1000 + s * 100 + e, n: { cs: `Časť ${e}` }, l: `cast${i}s${s}e${e}`, dl: 2700 });
function kodi(path, q) {
  soLog.push(path + (q.q ? ' ' + q.q : '') + (+q.stranka > 1 ? ' ' + q.stranka : ''));
  const tv = !path.startsWith('movies'), all = Array.from({ length: 60 }, (_, i) => sosacTitle(i + 1, tv));
  if (path.endsWith('simple-search')) return [200, all.filter(x => Object.values(x.n ?? {}).flat().some(n => plainText(n).includes(plainText(q.q))))];
  if (path.includes('/lists/')) return [200, +q.stranka > 2 ? [] : Array.from({ length: 100 }, (_, i) => path.startsWith('episodes') ? { ...sosacPart(i + 1, 1, 4), n: sosacTitle(i + 1, true).n, id: i + 1, s: 1, ep: 4 } : sosacTitle((+q.stranka - 1) * 100 + i + 1, tv))];
  const [kind, id] = path.split('/');
  if (kind === 'movies') return +id < 300 ? [200, sosacTitle(+id, false)] : [404, { code: 404 }];
  if (kind === 'serials') return [200, { ...Object.fromEntries([1, 2].map(s => [s, Object.fromEntries(Array.from({ length: 8 }, (_, e) => [e + 1, sosacPart(+id, s, e + 1)]))])), info: sosacTitle(+id, true) }];
  const i = Math.floor(+id / 1000); return [200, { ...sosacPart(i, 1, +id % 100), n: sosacTitle(i, true).n, id: i, s: 1, ep: +id % 100 }];
}
function streamuj(q, body) {
  soLog.push([q.action, q.link, q.location, body.login ?? 'bez mena'].filter(Boolean).join(' '));
  if ('login' in q || 'password' in q) log.push('streamuj: prihlásenie v adrese');
  const isKnown = !so.refused && body.password === SOKEY;
  if (q.action === 'check-user') return [200, { result: isKnown ? so.level : 0, UID: 1, expiration: isKnown ? Math.floor(Date.now() / 1000) + so.days * 86400 - 60 : 0 }];
  const tail = body.login ? `&pass=${body.login}:::${body.password}` : '', v = (lang, k) => `https://www.streamuj.tv/video/${q.link}/${lang}/${k}?l=${q.location}${tail}`;
  return [200, { errormessage: !body.login || isKnown && so.level === 2 ? null : isKnown ? 'Nemáte premium. Přehraje se pouze část videa.' : 'Uživatel s tímto jménem a heslem na streamuj.tv neexistuje. Přehraje se pouze část videa.',
    URL: { CZ: { SD: v('CZ', 'SD'), HD: v('CZ', 'HD'), FHD: v('CZ', 'FHD') }, EN: { HD: v('EN', 'HD'), subtitles: { CZ: 'https://www.streamuj.tv/subtitles/cz.srt' } } } }];
}
exports.so = so; exports.soLog = soLog; exports.SOKEY = SOKEY;
const SRT = '1\r\n00:00:00,200 --> 00:00:04,000\r\n<i>Prvý titulok</i>\r\ndruhý riadok\r\n\r\n2\r\n00:00:04,500 --> 00:00:09,000\r\nŽltý kôň, čučoriedky\r\n';
const log = [];
exports.state = state; exports.log = log; exports.imdb = imdb; exports.film = film; exports.manifests = manifests;
exports.ADDONS = [{ url: 'https://v3-cinemeta.strem.io/manifest.json', manifest: manifests.cinemeta }, { url: 'https://web.test/manifest.json', manifest: manifests.web }, { url: 'https://sosac.test/cs/manifest.json?userId=x', manifest: manifests.sosac }];
exports.route = async ctx => ctx.route(u => u.hostname !== '127.0.0.1' && u.hostname !== 'localhost', async r => {
  const u = new URL(r.request().url()), send = ([status, body]) => r.fulfill({ status, contentType: 'application/json', headers: { 'Access-Control-Allow-Origin': '*' }, body: JSON.stringify(body) });
  const pic = (w, h) => r.fulfill({ contentType: 'image/svg+xml', headers: { 'Access-Control-Allow-Origin': '*' }, body: svg(w, h, u.pathname.split('/').pop() + u.pathname.split('/')[4]) });
  if (state.slow) await new Promise(f => setTimeout(f, state.slow));
  if (state.dead?.test(u.pathname)) return r.abort();
  // Server, ktorý spojenie prijme, ale nikdy neodpovie.
  if (state.hang?.test(u.hostname)) { state.hung = (state.hung ?? 0) + 1; return new Promise(() => {}); }
  if (state.seen) state.seen.push(u.hostname + u.pathname);
  switch (u.hostname) {
    case 'api.themoviedb.org': return send(tmdb(u));
    case 'v3-cinemeta.strem.io': return send(cinemeta(u));
    case 'web.test': return send(web(u));
    case 'webshare.cz': {
      const q = r.request(), h = q.headers(), body = Object.fromEntries((q.postData() ?? '').split('&').map(x => x.split('=').map(decodeURIComponent)));
      if (q.method() !== 'POST' || !h['content-type']?.startsWith('application/x-www-form-urlencoded') || h.referer) log.push('webshare: zlá otázka ' + u.pathname);
      if (ws.down) return r.abort();
      return r.fulfill({ contentType: 'text/xml; charset=UTF-8', headers: { 'Access-Control-Allow-Origin': '*' }, body: webshare(u.pathname.split('/')[2], body) });
    }
    case 'kodi-api.sosac.to': if (so.down) return r.abort(); return u.pathname.startsWith('/obrazky/') ? pic(342, 513) : send(kodi(u.pathname.slice(1), Object.fromEntries(u.searchParams)));
    case 'www.streamuj.tv': {
      const body = Object.fromEntries((r.request().postData() ?? '').split('&').filter(Boolean).map(x => x.split('=').map(decodeURIComponent))), text = x => r.fulfill({ contentType: 'text/html; charset=UTF-8', headers: { 'Access-Control-Allow-Origin': '*' }, body: x });
      if (r.request().headers().referer) log.push('streamuj: posiela sa, odkiaľ otázka prišla');
      if (so.down) return r.abort();
      if (u.pathname.startsWith('/subtitles/')) return text('\uFEFF1\n00:00:00,200 --> 00:59:00,000\nTitulok od videa\n');
      if (!u.pathname.startsWith('/video/')) return send(streamuj(Object.fromEntries(u.searchParams), body));
      soLog.push('adresa ' + u.pathname.slice(7) + ' ' + u.searchParams.get('l')); if (!u.searchParams.get('pass')) log.push('streamuj: video bez prihlásenia');
      return text(so.gone.has(u.searchParams.get('l')) ? '' : '\nhttp://127.0.0.1:8123/skuska/film.mp4?a=1&b=2\n');
    }
    case 'sosac.test': return u.search.includes('userId=x') ? send(sosac(u)) : (log.push('sosac bez nastavení ' + u.pathname), r.abort());
    case 'image.tmdb.org': return /\/(w342|w185|w780\/p)/.test(u.pathname) ? pic(342, 513) : pic(1280, 720);
    case 'images.metahub.space': return u.pathname.includes('poster') ? pic(342, 513) : pic(1280, 720);
    case 'opensubtitles-v3.strem.io': return send([200, { subtitles: [{ id: 1, lang: 'slk', url: 'https://subs5.strem.io/zle.srt' }, { id: 2, lang: 'slk', url: 'https://subs5.strem.io/sk.srt' }, { id: 3, lang: 'cze', url: 'https://subs5.strem.io/cz.srt' }, { id: 4, lang: 'eng', url: 'https://subs5.strem.io/en.srt' }] }]);
    case 'subs5.strem.io': return u.pathname === '/zle.srt' ? r.fulfill({ status: 404, headers: { 'Access-Control-Allow-Origin': '*' } }) : r.fulfill({ contentType: 'text/plain', headers: { 'Access-Control-Allow-Origin': '*' }, body: Buffer.from(SRT) });
    default: log.push('neznáma adresa ' + u.origin); return r.abort();
  }
});
