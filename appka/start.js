// Spustenie nainštalovaného Kina. Hneď otvorí poslednú stiahnutú verziu (alebo tú z balíka) a novšiu stiahne na pozadí
// pre ďalšie otvorenie. Vďaka tomu sa Kino pri zmenách nemusí inštalovať znova.
(function () {
  'use strict';
  var SITE = 'https://durkooo.github.io/kino-app/', KEY = 'kino-verzia', TRY = 'kino-skuska', PACKED = 0;
  var app = document.getElementById('app'), pending = false, hiddenAt = 0;

  function read() {
    try { var v = JSON.parse(localStorage.getItem(KEY)); return v && v.n > PACKED && v.js && v.css ? v : null; } catch (e) { return null; }
  }
  function drop() { try { localStorage.removeItem(KEY); localStorage.removeItem(TRY); } catch (e) { /* nič uložené */ } }

  var saved = read();
  // Minulé otvorenie s touto verziou nič neukázalo, preto sa vráti tá z balíka.
  if (saved && localStorage.getItem(TRY) === String(saved.n)) { drop(); saved = null; }
  document.documentElement.dataset.verzia = saved ? saved.n : PACKED;

  var script = document.createElement('script'), style;
  if (saved) {
    localStorage.setItem(TRY, String(saved.n));
    style = document.createElement('style');
    style.textContent = saved.css;
    script.textContent = saved.js;
    var fail = function () { if (saved && !app.children.length) { drop(); location.reload(); } };
    addEventListener('error', fail);
    addEventListener('unhandledrejection', fail);
    setTimeout(fail, 8000);
    new MutationObserver(function (_, o) { if (app.children.length) { o.disconnect(); localStorage.removeItem(TRY); } }).observe(app, { childList: true });
  } else {
    style = document.createElement('link');
    style.rel = 'stylesheet';
    style.href = 'style.css';
    script.src = 'kino.js';
  }
  document.head.appendChild(style);
  document.body.appendChild(script);

  function digest(text) {
    return crypto.subtle.digest('SHA-256', new TextEncoder().encode(text)).then(function (d) {
      return Array.from(new Uint8Array(d), function (b) { return b.toString(16).padStart(2, '0'); }).join('');
    });
  }
  function load(name, sum) {
    return fetch(SITE + name + '?v=' + sum.slice(0, 8), { cache: 'no-store' }).then(function (r) { if (!r.ok) throw new Error(name); return r.text(); })
      .then(function (t) { return digest(t).then(function (d) { if (d !== sum) throw new Error(name); return t; }); });
  }
  function update() {
    var have = Math.max(PACKED, saved ? saved.n : 0);
    return fetch(SITE + 'verzia.json', { cache: 'no-store' }).then(function (r) { return r.json(); }).then(function (v) {
      if (!(v.n > have)) return;
      return Promise.all([load('kino.js', v.js), load('style.css', v.css)]).then(function (f) {
        localStorage.setItem(KEY, JSON.stringify({ n: v.n, js: f[0], css: f[1] }));
        saved = { n: v.n };
        pending = true;
      });
    }).catch(function () { /* bez internetu ostáva, čo je */ });
  }
  setTimeout(update, 5000);
  document.addEventListener('visibilitychange', function () {
    if (document.visibilityState === 'hidden') { hiddenAt = Date.now(); return; }
    // Televízor appku nezatvára, len odloží. Po dlhšom čase sa otvorí odznova v novej verzii.
    if (Date.now() - hiddenAt < 3600000) return;
    if (pending) location.reload(); else update();
  });
})();
