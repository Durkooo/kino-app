// Spustenie: prevezme prenos z iPhonu, ak práve prišiel, a otvorí Domov.
import { start, setKeys, onExit, ask } from './ui.js';
import * as addons from './addons.js';
import * as builtin from './builtin.js';
import * as store from './store.js';
import * as transfer from './transfer.js';
import './home.js';
import './detail.js';
import { receive } from './pages.js';
import * as update from './update.js';
import './player.js';

const tv = globalThis.tizen;
// Televízory a projektory majú slabý procesor: menej efektov, aby pohyb šípkami nesekal.
if (tv?.application || /Tizen|Web0S|SMART-TV|SmartTV/i.test(navigator.userAgent)) document.body.classList.add('light');
if (tv?.application) {
  // Nainštalovaná appka na projektore alebo televízore: ovláda sa šípkami a má aj tlačidlá na prehrávanie.
  document.body.classList.add('app');
  setKeys(true);
  for (const k of ['MediaPlayPause', 'MediaPlay', 'MediaPause', 'MediaStop', 'MediaRewind', 'MediaFastForward']) try { tv.tvinputdevice.registerKey(k); } catch { /* ovládač ho nemá */ }
  onExit(async () => { if (await ask('Skončiť s Kinom?', null, [[true, 'Skončiť'], [false, 'Zostať']])) tv.application.getCurrentApplication().exit(); });
}
const sent = transfer.incoming();
if (sent) history.replaceState({ name: 'home', params: {}, n: 0 }, '');
start();
if (sent) receive(sent); else addons.retryWaiting();
update.watch();
// Kto dlhšie nič nepustil, toho účet sa medzitým nepýtal, dokedy platí. Stačí raz za deň.
setTimeout(() => { for (const s of builtin.ready()) if (Date.now() - (store.plans()[s.KEY]?.checked ?? 0) > 20 * 3_600_000) s.account.login().catch(() => {}); }, 5000);
