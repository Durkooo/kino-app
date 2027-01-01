// Logika starostlivosti o prehrávanie na projektore: rovnaké čísla ako Swift (t27, FileReports, Plans).
globalThis.localStorage = { d: {}, getItem(k) { return this.d[k] ?? null; }, setItem(k, v) { this.d[k] = v; }, removeItem(k) { delete this.d[k]; } };
const care = await import('../web/zdroj/care.js'), store = await import('../web/zdroj/store.js'), { rank, poolOf } = await import('../web/zdroj/sources.js'), { Q, LANG } = await import('../web/zdroj/rules.js');
let ok = 0, bad = 0; const is = (n, a, b = true) => { if (JSON.stringify(a) === JSON.stringify(b)) ok++; else { bad++; console.log(`   ✗ ${n}: je ${JSON.stringify(a)}, má byť ${JSON.stringify(b)}`); } };
// Kľúč vypočítaný Swiftom v t27.
is('kľúč ako v iPhone', care.reportKey('tt0133093', 'webshare film.mkv'), 'tt0133093#19eomssbm8l76'); is('diakritika', care.reportKey('tt1', 'webshare žltý.mkv') !== care.reportKey('tt1', 'webshare zlty.mkv'));
// Sekanie, tie isté situácie ako v Swifte: [posun, čakanie] po polsekundách.
const run = (w, n, moving, buffering = false) => { let r = false; for (let i = 0; i < n; i++) r = w.tick(moving, buffering) || r; return r; }, settled = () => { const w = new care.StutterWatch(); run(w, 6, true); return w; };
let w = settled(); is('jedno zastavenie nič', run(w, 6, false, true) || run(w, 20, true), false); is('tretie áno', [run(w, 4, false, true) || run(w, 20, true), run(w, 3, false, true)], [false, true]);
w = settled(); is('dlhé čakanie 12 s', [run(w, 23, false, true), run(w, 1, false, true)], [false, true]);
w = settled(); is('krátke trhnutia nič', Array.from({ length: 30 }, () => run(w, 2, false, true) || run(w, 6, true)).some(Boolean), false);
w = settled(); is('čas stojí bez čakania', [run(w, 11, false), run(w, 8, true)], [false, false]);
w = settled(); run(w, 4, false, true); run(w, 6, true); run(w, 4, false, true); run(w, 620, true); is('staré sa zabudnú', run(w, 4, false, true), false);
w = settled(); is('po skoku sa čaká', Array.from({ length: 5 }, () => { w.interrupted(); return run(w, 6, false, true); }).some(Boolean), false); is('zhrnutie', /^\d× za 5 min, spolu \d+ s$/.test(settled().summary));
// Menší súbor
const f = (id, lang, quality, gb, x = {}) => ({ id, lang, quality, size: gb && gb * 1e9, risk: 0, ...x }), F = Q.fullHD ?? Q.fhd, L = [f('a', LANG.cz, F, 12), f('b', LANG.cz, F, 11), f('c', LANG.cz, F, 8.5), f('d', LANG.cz, F, 5), f('e', LANG.cz, Q.hd, 2), f('en', LANG.en, F, 6.5), f('x', LANG.cz, F, null), f('y', LANG.cz, Q.hd, null)];
is('kvalita je číslo', Number.isFinite(F)); is('najväčší citeľne menší', care.smaller(L, L[0])?.id, 'd'); is('ďalší', care.smaller(L, L[3])?.id, 'e'); is('bez veľkosti nižšia kvalita', care.smaller(L, L[6])?.id, 'e'); is('bez skúšaného', care.smaller(L, L[0], s => s.id !== 'd')?.id, 'e'); is('nič menšie', care.smaller([L[5]], L[0]), null);
// Nahlásené súbory
const addon = { manifest: { id: 'web.share', name: 'Webshare' } }, st = (n, gb) => ({ name: 'Webshare', title: n, url: 'https://x.test/' + n, behaviorHints: { filename: n, videoSize: gb * 1e9 } }), g = [{ addon, streams: [st('Film.1999.CZ.dabing.1080p.mkv', 8), st('Film.1999.CZ.dabing.720p.mkv', 3)] }];
let r = rank(g); const first = r.items[0]; is('totožnosť', first.identity, 'webshare film.1999.cz.dabing.1080p.mkv');
care.report('tt1', first.identity, 'sound'); r = rank(g, null, null, care.reasonsFor('tt1')); is('nahlásený zmizol', [r.items.length, r.reported.length, r.reported[0]?.reason, poolOf(r, 0).some(s => s.identity === first.identity)], [1, 1, 'sound', false]);
is('pri inom filme ostáva', rank(g, null, null, care.reasonsFor('tt2')).items.length, 2); is('ani tt10', rank(g, null, null, care.reasonsFor('tt')).items.length, 2); care.report('tt1', first.identity, null); is('vrátený', [rank(g, null, null, care.reasonsFor('tt1')).items.length, store.reports()], [2, {}]);
const plain = { manifest: { id: 'iny.addon', name: 'Iný' } }; is('iný addon', rank([{ addon: plain, streams: [{ name: 'CZ 1080p', url: 'https://x.test/1' }, { url: 'https://x.test/2', name: '', title: '', behaviorHints: { videoSize: 5e9 } }] }]).items.concat(rank([{ addon: plain, streams: [{ name: 'CZ 1080p', url: 'https://x.test/1' }] }]).items)[0]?.identity, 'Iný cz 1080p');
// Predplatné
const now = new Date(2027, 0, 1, 20, 0).getTime(), plan = (days, isPaid = true) => care.planNotice('webshare', { ends: now + days * 864e5, isPaid, checked: now }, now);
is('kedy sa ukáže', [8, 7, 1, 0, -1].map(d => !!plan(d)), [false, true, true, true, false]); is('texty', [5, 4, 1, 0].map(d => plan(d).title), ['VIP na Webshare končí o 5 dní', 'VIP na Webshare končí o 4 dni', 'VIP na Webshare končí zajtra', 'VIP na Webshare končí dnes']);
is('po konci', [plan(-2, false).title, plan(-2, false).text, !!plan(-8, false), !!plan(3, false)], ['VIP na Webshare skončilo', 'Filmy odtiaľ teraz nepôjdu. Predĺžite ho na webshare.cz.', false, false]); is('značka sa mení raz', new Set([7, 6, 3].map(d => care.planNotice('sosac', { ends: now + 7 * 864e5, isPaid: true }, now + (7 - d) * 864e5).mark)).size, 1);
store.savePlan('webshare', { isPaid: true, days: 3 }); is('dní z účtu', care.planNotices().map(n => n.days), [3]); store.savePlan('webshare', { isPaid: true, days: 0 }); is('bez dní ostáva známe', care.planNotices().length, 1); care.markRead(care.planNotices()[0]); is('prečítané', care.planNotices().length, 0); store.signOut('webshare'); is('odhlásené', store.plans(), {});
// Koniec filmu a správa
is('koniec', [care.endText(160 * 60, now), care.endText(5 * 3600, now), care.endText(30, now), care.endText(NaN, now), care.endText(null, now)], ['Skončí o 22:40', 'Skončí o 1:00', null, null, null]);
const secret = 'zlé https://user:heslo@x.test/a?pass=' + 'abc:::def pass=' + 'tajne wst=' + 'XYZ123 token:abc ja@posta.test ' + 'ab12'.repeat(8); is('nič tajné', /tajne|XYZ|posta|x\.test|ab12|abc/.test(care.clean(secret)), false); is('bežný text ostáva', care.clean('CZ · Full HD · 6,2 GB · Film.1999.CZ.mkv, chyba 4'), 'CZ · Full HD · 6,2 GB · Film.1999.CZ.mkv, chyba 4');
for (let i = 0; i < 8; i++) { care.log.begin('Film ' + i); for (let n = 0; n < 60; n++) care.log.add('riadok ' + n); care.log.end(); } const films = care.log.films(); is('šesť filmov', [films.length, films[0].title, films[5].lines.length, films[5].lines[0][1], films[5].lines.at(-1)[1]], [6, 'Film 2', 40, 'riadok 0', 'riadok 59']);
care.log.begin('Film 7'); care.log.begin('Film 8'); is('zatvorené počas filmu', store.read('playLog').at(-2).lines.at(-1)[1], 'Kino sa počas prehrávania zatvorilo');
// Prenos z iPhonu
store.importData({ lists: { order: ['b', 'a', 5], hidden: ['c'] }, reports: [['tt9#abc', 'title'], ['tt9#zle'], 7] }); is('prenos', [store.layout(), Object.entries(store.reports()).map(([k, v]) => [k, v[0]])], [{ order: ['b', 'a'], hidden: ['c'] }, [['tt9#abc', 'title']]]);
// Iný film: späť na miesto pred ním, alebo od začiatku
store.saveProgress?.({}); console.log(`starostlivosť: ${ok} kontrol v poriadku, ${bad} chýb`); process.exit(bad ? 1 : 0);
