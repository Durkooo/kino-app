globalThis.localStorage = { d: {}, getItem(k) { return this.d[k] ?? null; }, setItem(k, v) { this.d[k] = v; }, removeItem(k) { delete this.d[k]; } };
const W = '/tmp/claude-0/s/774781586305/scratchpad/web/zdroj/';
for (const f of ['store', 'addons', 'tmdb', 'sources']) { const m = await import(W + f + '.js'); console.log(f, Object.keys(m).length); }
