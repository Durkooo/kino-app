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
console.log(bad ? `CHYBY ${bad}` : 'VSETKO ok', 'z', n, 'porovnaní;', ((performance.now() - t) / judged * 1000).toFixed(0), 'µs na súbor');
