// Spoločný základ skúšok: stránka s umelými službami, kontroly a zoznam chýb.
const { chromium } = require('playwright'), M = require('./makety.js');
exports.M = M;
exports.run = async (name, size, f, opt = {}) => {
  const [W, H] = size.split('x').map(Number), b = await chromium.launch({ args: ['--autoplay-policy=no-user-gesture-required'] }), ctx = await b.newContext({ viewport: { width: W, height: H }, ignoreHTTPSErrors: true });
  await M.route(ctx);
  const errors = [], p = await ctx.newPage(); let ok = 0;
  p.on('pageerror', e => errors.push('CHYBA ' + e.message + ' ' + (e.stack ?? '').split('\n').slice(1, 3).join(' ')));
  p.on('console', m => m.type() === 'error' && !/404|ERR_FAILED/.test(m.text()) && !opt.expected?.test(m.text()) && errors.push('konzola ' + m.text().slice(0, 220)));
  const now = Date.now(), one = (i, tv, pos, x) => ({ metaId: M.imdb(i, tv), type: tv ? 'series' : 'movie', name: M.film(i, tv).original_title ?? M.film(i, tv).original_name, poster: null, videoId: M.imdb(i, tv) + (tv ? ':1:3' : ''), season: tv ? 1 : null, episode: tv ? 3 : null, position: pos, duration: 7000, updated: now - i * 1000, ...x });
  const pr = opt.progress ?? [one(2, false, 3000), one(4, true, 2000), one(5, true, 6900, { next: { videoId: M.imdb(5, true) + ':1:4', season: 1, episode: 4 } })];
  await p.addInitScript(([a, pr, empty]) => { if (!localStorage['kino.hotovo']) { localStorage['kino.hotovo'] = '1'; if (empty) return; localStorage['kino.addons'] = JSON.stringify(a); localStorage['kino.tmdb'] = '"skusobny"'; localStorage['kino.progress'] = JSON.stringify(pr); } }, [M.ADDONS, Object.fromEntries(pr.map(x => [x.videoId, x])), !!opt.empty]);
  const t = {
    p, ctx, one, wait: ms => p.waitForTimeout(ms), shot: n => p.screenshot({ path: `s-${name}-${n}.png` }),
    is(label, got, want = true) { if (JSON.stringify(got) === JSON.stringify(want)) ok++; else errors.push(`${label}: je ${JSON.stringify(got)}, má byť ${JSON.stringify(want)}`); },
    has(label, got, part) { if (String(got).includes(part)) ok++; else errors.push(`${label}: „${String(got).slice(0, 160)}“ neobsahuje „${part}“`); },
    // Text na práve otvorenej obrazovke.
    text: sel => p.locator('.screen:not([inert]) ' + sel).first().innerText({ timeout: 4000 }).catch(() => null),
    count: sel => p.locator('.screen:not([inert]) ' + sel).count(), click: (sel, n = 0) => p.locator('.screen:not([inert]) ' + sel).nth(n).click({ timeout: 5000 }),
    until: async (label, f, ms = 6000) => { const end = Date.now() + ms; for (;;) { if (await f().catch(() => false)) { ok++; return true; } if (Date.now() > end) { errors.push('nestalo sa: ' + label); return false; } await p.waitForTimeout(50); } },
    // Šípkou pri obrázku na riadok s týmto nadpisom.
    down: async title => { for (let i = 0; i < 9 && !(await t.text('.row:not([inert]) h2'))?.startsWith(title); i++) { await p.locator('.screen:not([inert]) .pager button').nth(1).click({ timeout: 5000 }); await p.waitForTimeout(330); } t.has('riadok', await t.text('.row:not([inert]) h2'), title); },
    name: () => p.evaluate(() => document.querySelector('.screen:not([inert])').className.replace('screen ', '').split(' ')[0]), screens: () => p.evaluate(() => document.querySelectorAll('.screen').length),
    key: async (...k) => { for (const x of k) { await p.keyboard.press(x); await p.waitForTimeout(60); } }, active: () => p.evaluate(() => document.activeElement?.ariaLabel || document.activeElement?.textContent || ''),
    tvBack: async () => { await p.evaluate(() => (document.activeElement ?? document.body).dispatchEvent(new KeyboardEvent('keydown', { keyCode: 10009, bubbles: true, cancelable: true }))); await p.waitForTimeout(200); },
    go: async (k, name, max = 14) => { for (let i = 0; i < max; i++) { if ((await t.active()) === name) { ok++; return; } await t.key(k); } errors.push(`výber sa nedostal na „${name}“, je na „${await t.active()}“`); },
    video: f => p.evaluate(f, null), back: async () => { await p.goBack({ waitUntil: 'commit' }).catch(() => {}); await p.waitForTimeout(120); }, store: k => p.evaluate(k => JSON.parse(localStorage['kino.' + k] ?? 'null'), k),
  };
  const start = Date.now();
  // Zaseknutá skúška sa po minúte ukončí sama.
  setTimeout(() => { console.log(`${name}: ZASEKNUTÉ po ${ok} kontrolách`, errors); process.exit(1); }, 60_000).unref();
  try { await opt.before?.(t); await p.goto(opt.url ?? 'http://127.0.0.1:8123/', { waitUntil: 'load' }); await f(t); } catch (e) { errors.push('SKÚŠKA PADLA ' + e.message.split('\n').slice(0, 12).join(' ') + ' ' + (e.stack ?? '').split('\n').find(l => /beh_/.test(l))); await t.shot('pad'); }
  console.log(`${name} ${size}: ${ok} kontrol v poriadku, ${errors.length} chýb, ${((Date.now() - start) / 1000).toFixed(1)} s`); for (const e of [...errors, ...M.log]) console.log('   ✗ ' + e);
  await b.close();
  process.exitCode = errors.length || M.log.length ? 1 : 0;
};
