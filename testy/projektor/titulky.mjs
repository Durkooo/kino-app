// Skutočné titulky: vyhľadá, zoradí, stiahne a rozoberie. Vypisuje len počty.
globalThis.localStorage = { d: {}, getItem(k) { return this.d[k] ?? null; }, setItem(k, v) { this.d[k] = String(v); }, removeItem(k) { delete this.d[k]; } };
const store = await import('../web/zdroj/store.js'), s = await import('../web/zdroj/sources.js'), a = await import('../web/zdroj/addons.js');
await a.install('https://opensubtitles-v3.strem.io/manifest.json');
await Promise.all([['movie', 'tt0111161', 'The Shawshank Redemption'], ['movie', 'tt15239678', 'Dune: Part Two'], ['series', 'tt0944947:1:3', 'Game of Thrones']].map(async ([type, videoId, name]) => {
  const target = { type, videoId, metaId: videoId.split(':')[0], name, season: 1, episode: 3 };
  const list = await s.findSubtitles(target).catch(e => 'chyba ' + e.message); if (!Array.isArray(list)) { console.log(name, list); return; }
  if (list[0]) console.log(name, Object.keys(list[0]), list.slice(0, 3).map(t => t.label)); const by = {}; for (const t of list) by[t.lang ?? t.label] = (by[t.lang ?? t.label] ?? 0) + 1;
  const first = list[0] && await s.loadSubtitles(list[0].url).catch(e => 'chyba ' + e.message);
  console.log(name, list.length, by, '→', Array.isArray(first) ? `${first.length} replík, ${JSON.stringify(Object.keys(first[0]))} od ${first[0].from ?? first[0].start ?? first[0][0]} s` : first, Array.isArray(first) && /[áčďéíľňóšťúýžô]/.test(JSON.stringify(first.slice(0, 80))) ? 'diakritika v poriadku' : 'BEZ DIAKRITIKY');
}));
process.exit(0);
