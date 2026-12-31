// Porovná pravidlá webu (web/zdroj) s výsledkami appky (data/swift.json).
import fs from 'node:fs';
const W = '/tmp/claude-0/s/774781586305/scratchpad/web/zdroj/', D = new URL('./data/', import.meta.url).pathname;
const r = await import(W + 'rules.js'), m = await import(W + 'match.js');
const read = f => JSON.parse(fs.readFileSync(D + f, 'utf8'));
const files = read('subory.json'), films = read('filmy.json'), want = read('swift.json');
const cols = ['jazyk', 'jazyk Sosáč', 'titulky', 'stopa', 'kvalita', 'odhad film', 'odhad časť', 'veľkosť', 'priveľký', 'z kina', 'zvuk'];
let bad = 0, n = 0;
const miss = (what, name, a, b) => { if (++bad <= 40) console.log(`  ${what}: ${JSON.stringify(name)} web=${JSON.stringify(a)} appka=${JSON.stringify(b)}`); };
files.forEach((f, i) => {
  const p = [f.name];
  const got = [r.classify(p, 'x'), r.classify(p, 'Sosáč'), r.subtitleLanguages(p), r.classifyTrack(f.name) ?? -1, r.detectQuality(p),
    r.estimateQuality(p, f.size, false), r.estimateQuality(p, f.size, true), Math.trunc(r.sizeIn(p) ?? -1), r.isTooBig(null, p), r.fromCinema(p), r.audioFormat(p) ?? ''];
  got.forEach((g, k) => { n++; const w = want.files[i][k]; if (JSON.stringify(g) !== JSON.stringify(typeof g === 'boolean' ? !!w : w)) miss(cols[k], f.name, g, w); });
});
const t = performance.now(); let judged = 0;
for (const [key, f] of Object.entries(films)) {
  const parts = f.series.flatMap(s => m.seriesParts(f.at, s.map(m.titleName)));
  const uniq = [...new Map(parts.map(p => [JSON.stringify(p), p])).values()];
  const x = new m.TitleMatcher({ wanted: m.knownTitle({ names: f.names, years: [f.year], votes: 10000, parts: uniq, season: f.se?.s }),
    others: f.others.map(o => m.knownTitle({ names: o.names, years: [o.year], votes: o.votes })), isSeries: !!f.se, season: f.se?.s ?? null, episode: f.se?.e ?? null, runtime: f.runtime ?? null });
  files.forEach((file, i) => {
    const got = [x.judge(file.name, file.size), x.judge(file.name, file.size, file.duration), x.mentions(file.name) ? 1 : 0];
    judged++; got.forEach((g, k) => { n++; if (g !== want.judged[key][i][k]) miss(key + ' ' + ['zhoda', 'zhoda s dĺžkou', 'týka sa'][k], file.name, g, want.judged[key][i][k]); });
  });
}
// Poradie zdrojov podľa jazyka, plynulosti a kvality. Sivé zóny prehrateľnosti v názvoch nie sú, tie appka nepozná.
globalThis.localStorage = { getItem: () => null, setItem() {} };
const src = await import(W + 'sources.js');
for (const c of read('poradie.json')) {
  const groups = c.groups.map((l, g) => ({ addon: { manifest: { id: 'a' + g, name: 'A' + g } }, streams: l.map(([f, size]) => ({ url: 'http://x/v.mkv', behaviorHints: { filename: f, videoSize: +size } })) }));
  const x = new m.TitleMatcher({ wanted: m.knownTitle({ names: [c.series ? 'Serial' : 'Film'], years: [2020], votes: 1, parts: [], season: c.series ? 1 : undefined }), others: [], isSeries: c.series, season: c.series ? 1 : null, episode: c.series ? 2 : null, runtime: null });
  const got = src.rank(groups, x, c.speeds ?? null), name = s => s ? s.filename + (s.isHeavy ? '!' : '') : '', hint = c.hint && { addon: c.hint[0], lang: +c.hint[1], quality: +c.hint[2], label: '' };
  for (const [what, g, w] of [['poradie', got.items.map(name), c.items], ['skryté SD', got.hiddenSD.map(name), c.sd], ['výber', name(src.pick(got, hint)), c.pick], ['zhoda s výberom', src.isCloseMatch(got, hint), c.close]]) { n++; if (JSON.stringify(g) !== JSON.stringify(w)) miss(what, c.hint, g, w); }
}
const ws = await import(W + 'webshare.js');
for (const c of read('vlastne.json')) {
  const g = (id, name, l) => ({ addon: { manifest: { id, name } }, streams: l.map(([f, size]) => ({ url: 'http://x/v.mkv', behaviorHints: { filename: f, videoSize: +size } })) });
  const mine = { addon: ws.ADDON, streams: c.own.map(([f, size], i) => ({ url: 'webshare:a', behaviorHints: { filename: f, videoSize: +size }, known: { lang: c.known[i].lang ?? null, quality: c.known[i].quality ?? null, duration: c.known[i].duration ?? null, risk: null } })) };
  const x = new m.TitleMatcher({ wanted: m.knownTitle({ names: ['Film'], years: [2020], votes: 1 }), others: [m.knownTitle({ names: ['Film 2'], years: [2022], votes: 1 })], runtime: 120 });
  const got = src.rank([g('ws', 'Webshare.cz', c.addon), g('iny', 'Iny', c.other), mine], x, c.speeds ?? null), name = s => s ? `${s.addon}|${s.filename}|${s.size}|${s.lang}|${s.quality}${s.isHeavy ? '!' : ''}` : '';
  const hint = c.hint && { addon: c.hint[0], lang: +c.hint[1], quality: +c.hint[2], label: c.hint[3] };
  for (const [what, a, w] of [['zoznam', got.items.map(name), c.items], ['neisté', got.unsure.map(name), c.unsure], ['iné', got.others.map(name), c.others], ['kópie', got.copies.map(name), c.copies], ['náhrady', src.poolOf(got, m.MATCH.unsure).map(name), c.pool],
    ['výber', name(src.pick(got, hint)), c.pick], ['zhoda', src.isCloseMatch(got, hint), c.close], ['skryté', [got.otherLanguage, got.tooBig, got.hiddenSD.length], c.hidden]]) { n++; if (JSON.stringify(a) !== JSON.stringify(w)) miss('vlastný ' + what, hint, a, w); }
}
console.log(bad ? `CHYBY ${bad}` : 'VSETKO ok', 'z', n, 'porovnaní;', ((performance.now() - t) / judged * 1000).toFixed(0), 'µs na súbor');
