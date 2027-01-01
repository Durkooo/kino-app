// Skutočná stránka: karty tém majú obrázky a hodnotenie z IMDb príde zo skutočnej Cinemety. Umelé je len TMDB, na ten tu nie je kľúč.
const { chromium } = require('playwright');
const end = setTimeout(() => { console.log('čas vypršal'); process.exit(1); }, 70_000);
const film = { id: 161, title: 'Ocean’s Eleven', original_title: 'Ocean’s Eleven', original_language: 'en', release_date: '2001-12-07', poster_path: '/x.jpg', vote_average: 7.5, vote_count: 9000, genre_ids: [80, 53], overview: 'Skúšobný popis.' };
(async () => {
  const b = await chromium.launch(), ctx = await b.newContext({ viewport: { width: 1920, height: 1080 }, serviceWorkers: 'block' }), p = await ctx.newPage(), errors = [];
  p.on('pageerror', e => errors.push(e.message));
  await ctx.route('https://api.themoviedb.org/**', r => { const u = new URL(r.request().url()).pathname.slice(3); const d = u.startsWith('discover/') ? { page: 1, total_pages: 1, results: [film] } : u.startsWith('find/') ? { movie_results: [film], tv_results: [] } : u === 'movie/161' ? { ...film, runtime: 117, genres: [{ id: 80 }], external_ids: { imdb_id: 'tt0240772' }, translations: { translations: [] }, release_dates: { results: [{ iso_3166_1: 'CZ', release_dates: [{ certification: '12', type: 3 }] }] } } : { results: [] };
    return r.fulfill({ status: 200, headers: { 'access-control-allow-origin': '*' }, contentType: 'application/json', body: JSON.stringify(d) }); });
  await p.addInitScript(() => { localStorage['kino.tmdb'] = '"vymysleny"'; });
  await p.goto('https://durkooo.github.io/kino-app/'); await p.waitForTimeout(4000); console.log('verzia', await p.evaluate(() => document.documentElement.dataset.verzia));
  console.log('údaje', (await p.locator('.herotext .facts').innerText()).replace(/\s+/g, ' ')); await p.screenshot({ path: 's-zive-temy-1.png' });
  for (let i = 0; i < 5 && !(await p.locator('.row:not([inert]) h2').innerText().catch(() => '')).startsWith('Filmy podľa'); i++) { await p.locator('.pager button').nth(1).click(); await p.waitForTimeout(500); }
  await p.evaluate(async () => { const t = document.querySelector('.row:not([inert]) .track'); for (let x = 0; x < t.scrollWidth; x += 900) { t.scrollLeft = x; await new Promise(r => setTimeout(r, 500)); } }); await p.waitForTimeout(1500);
  console.log('témy', await p.locator('.row:not([inert]) .card').count(), 's obrázkom', await p.evaluate(() => [...document.querySelectorAll('.row:not([inert]) img')].filter(i => i.naturalWidth > 100).length)); await p.screenshot({ path: 's-zive-temy-2.png' });
  console.log('chyby', errors); clearTimeout(end); await b.close();
})();
