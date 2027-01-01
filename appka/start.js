// Spustenie nainštalovaného Kina. Hneď otvorí poslednú stiahnutú verziu (alebo tú z balíka) a novšiu stiahne na pozadí
// pre ďalšie otvorenie. Vďaka tomu sa Kino pri zmenách nemusí inštalovať znova.
(function () {
  'use strict';
  var SITE = 'https://durkooo.github.io/kino-app/', KEY = 'kino-verzia', TRY = 'kino-skuska', STATE = 'kino-stav', PACKED = 0;
  var app = document.getElementById('app'), pending = false, hiddenAt = 0;

  function read() {
    try { var v = JSON.parse(localStorage.getItem(KEY)); return v && v.n > PACKED && v.js && v.css ? v : null; } catch (e) { return null; }
  }
  function drop() { try { localStorage.removeItem(KEY); localStorage.removeItem(TRY); } catch (e) { /* nič uložené */ } }

  // Ako dopadlo posledné sťahovanie a spustenie. Ukáže to správa o chybe v Nastaveniach.
  function note(text) { var d = new Date(); try { localStorage.setItem(STATE, 'aktualizácia ' + d.getDate() + '. ' + (d.getMonth() + 1) + '. ' + d.getHours() + ':' + String(d.getMinutes()).padStart(2, '0') + ': ' + text); } catch (e) { /* bez úložiska */ } }

  var saved = read();
  // Minulé otvorenie s touto verziou nič neukázalo, preto sa vráti tá z balíka.
  if (saved && localStorage.getItem(TRY) === String(saved.n)) { note('verzia ' + saved.n + ' sa nespustila'); drop(); saved = null; }
  document.documentElement.dataset.verzia = saved ? saved.n : PACKED;

  var script = document.createElement('script'), style;
  if (saved) {
    localStorage.setItem(TRY, String(saved.n));
    style = document.createElement('style');
    style.textContent = saved.css;
    script.textContent = saved.js;
    var fail = function (e) { if (saved && !app.children.length) { note('verzia ' + saved.n + ' sa nespustila ' + String((e && (e.message || e.reason)) || '').slice(0, 120)); drop(); location.reload(); } };
    addEventListener('error', fail);
    addEventListener('unhandledrejection', fail);
    setTimeout(fail, 20000);
    new MutationObserver(function (_, o) { if (app.children.length) { o.disconnect(); localStorage.removeItem(TRY); } }).observe(app, { childList: true });
  } else {
    style = document.createElement('link');
    style.rel = 'stylesheet';
    style.href = 'style.css';
    script.src = 'kino.js';
  }
  document.head.appendChild(style);
  document.body.appendChild(script);

  // Bez zabezpečeného prostredia televízor odtlačok spočítať nevie, vtedy stačí dĺžka.
  function check(text, sum, size) {
    var b = new TextEncoder().encode(text);
    if (!window.crypto || !crypto.subtle) return Promise.resolve(!size || b.length === size);
    return crypto.subtle.digest('SHA-256', b).then(function (d) {
      return Array.from(new Uint8Array(d), function (x) { return x.toString(16).padStart(2, '0'); }).join('') === sum;
    });
  }
  function load(name, sum, size) {
    return fetch(SITE + name + '?v=' + sum.slice(0, 8), { cache: 'no-store' }).then(function (r) { if (!r.ok) throw new Error(name + ' ' + r.status); return r.text(); })
      .then(function (t) { return check(t, sum, size).then(function (ok) { if (!ok) throw new Error(name + ' nie je celý'); return t; }); });
  }
  function update() {
    var have = Math.max(PACKED, saved ? saved.n : 0);
    return fetch(SITE + 'verzia.json', { cache: 'no-store' }).then(function (r) { return r.json(); }).then(function (v) {
      if (!(v.n > have)) { note('najnovšia'); return; }
      return Promise.all([load('kino.js', v.js, v.jb), load('style.css', v.css, v.cb)]).then(function (f) {
        localStorage.setItem(KEY, JSON.stringify({ n: v.n, js: f[0], css: f[1] }));
        saved = { n: v.n };
        pending = true;
        note('stiahnutá ' + v.n);
      });
    }).catch(function (e) { note('chyba ' + String((e && (e.message || e.name)) || e).slice(0, 120)); /* ostáva, čo je */ });
  }
  setTimeout(update, 5000);
  document.addEventListener('visibilitychange', function () {
    if (document.visibilityState === 'hidden') { hiddenAt = Date.now(); return; }
    // Televízor appku nezatvára, len odloží. Nová verzia sa z Domova otvorí hneď po návrate, odinakiaľ až po dlhšom čase.
    var away = Date.now() - hiddenAt, isHome = !history.state || history.state.name === 'home';
    if (pending && (away > 3600000 || isHome && away > 30000)) location.reload();
    else if (!pending && away > 600000) update();
  });
})();
