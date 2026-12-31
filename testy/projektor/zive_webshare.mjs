// Skutočný Webshare kódom projektora, bez účtu a bez TMDB. Porovná s výsledkom appky (tc/zivyws) a overí MD5 a CORS.
import crypto from 'node:crypto';
import { execFileSync } from 'node:child_process';
const W = '/tmp/claude-0/s/774781586305/scratchpad/web/zdroj/', mem = {};
globalThis.localStorage = { getItem: k => mem[k] ?? null, setItem: (k, v) => { mem[k] = v; }, removeItem: k => delete mem[k] };
// Node nejde cez proxy sám, preto sieť obslúži curl.
let calls = 0;
globalThis.fetch = async (url, o = {}) => { calls++; const { spawn } = await import('node:child_process'); return new Promise((ok, no) => { const c = spawn('curl', ['-sS', '--max-time', '15', '-X', o.method ?? 'GET', ...Object.entries(o.headers ?? {}).flatMap(([k, v]) => ['-H', `${k}: ${v}`]), ...(o.body ? ['--data-binary', o.body] : []), url]); let t = ''; c.stdout.on('data', d => t += d); c.on('close', s => s ? no(new Error('curl')) : ok({ ok: true, status: 200, text: async () => t, json: async () => JSON.parse(t) })); }); };
const ws = await import(W + 'webshare.js'), src = await import(W + 'sources.js'), store = await import(W + 'store.js'), tm = await import(W + 'tmdb.js'), r = await import(W + 'rules.js');
let bad = 0; for (const t of ['', 'a', 'x'.repeat(55), 'x'.repeat(56), 'x'.repeat(64), 'Žluťoučký kôň €'.repeat(9)]) if (ws.md5(t) !== crypto.createHash('md5').update(t).digest('hex')) bad++; console.log('MD5', bad ? 'ZLE' : 'ok');
const film = (name, localName, year) => ({ metaId: 'tt1', type: 'movie', name, localName, videoId: 'tt1', season: null, episode: null, year });
for (const t of [film('The Matrix', 'Matrix', 1999), film('Moana 2', 'Vaiana 2', 2024), film("Ocean's Eleven", 'Dannyho parťáci', 2001), { ...film('Friends', 'Přátelé', null), type: 'series', season: 2, episode: 5 }, film('Dune', 'Duna', 2021)]) {
  const t0 = Date.now(); calls = 0;
  // Bez účtu by sa hľadanie skončilo poznámkou, preto sa prihlásenie len predstiera.
  store.write('webshare', { login: 'x', key: 'x' }); const real = globalThis.fetch; globalThis.fetch = (u, o) => u.includes('/login/') || u.includes('/user_data/') ? Promise.resolve({ ok: true, text: async () => '<response><status>OK</status><token>x</token><vip>1</vip></response>' }) : real(u, o);
  const s = await ws.streams(t), k = src.rank([{ addon: ws.ADDON, streams: s.streams }], tm.basicMatcher(t)); globalThis.fetch = real;
  console.log(`== ${t.localName}: ${s.streams.length} súborov, v zozname ${k.items.length}, neprehrá ${k.cannot.length}, neisté ${k.unsure.length}, otázok ${calls}, ${((Date.now() - t0) / 1000).toFixed(1)} s`);
  for (const x of k.items.slice(0, 4)) console.log('  ', r.langBadge(x.lang), src.summary(x), x.risk ? '(neisté)' : '', '|', x.filename);
  for (const x of k.cannot.slice(0, 2)) console.log('   neprehrá:', r.langBadge(x.lang), src.summary(x), '|', x.filename);
}
store.write('webshare', { login: 'kinoskuska' + Date.now(), key: '0'.repeat(40) }); console.log('vymyslený účet:', (await ws.status()).text);
