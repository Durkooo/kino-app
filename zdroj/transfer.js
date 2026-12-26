// Prenos z iPhonu. iPhone v tej istej Wi-Fi ukáže číslo, stránka z neho zistí jeho adresu a otvorí ju.
// Údaje sa vrátia zašifrované v adrese za znakom #, ktorú prehliadač nikam neposiela.
import * as store from './store.js';

export const PORT = 8099;
/** Číslo z iPhonu → adresa v domácej sieti. 192.168.x.y má najviac päť číslic. */
export function addressOf(code) {
  const n = /^\d{1,9}$/.test(code) ? +code : -1;
  if (n < 0) return null;
  const tail = (v, count) => Array.from({ length: count }, (_, i) => v >> 8 * (count - 1 - i) & 255);
  if (n < 65536) return ['192.168', ...tail(n, 2)].join('.');
  if (n >= 1_000_000 && n < 1_000_000 + 2 ** 20) { const v = n - 1_000_000; return ['172', 16 + (v >> 16), ...tail(v, 2)].join('.'); }
  if (n >= 100_000_000 && n < 100_000_000 + 2 ** 24) return ['10', ...tail(n - 100_000_000, 3)].join('.');
  return null;
}
const curve = { name: 'ECDH', namedCurve: 'P-256' };
const encode = b => btoa(String.fromCharCode(...new Uint8Array(b))).replaceAll('+', '-').replaceAll('/', '_').replaceAll('=', '');
const decode = s => Uint8Array.from(atob(s.replaceAll('-', '+').replaceAll('_', '/')), c => c.charCodeAt(0));

/** Pripraví kľúč a vráti adresu na iPhone. Tajná časť ostáva v tomto prehliadači. */
export async function request(code) {
  const ip = addressOf(code);
  if (!ip) return null;
  const pair = await crypto.subtle.generateKey(curve, true, ['deriveBits']);
  store.write('transferKey', { t: Date.now(), key: await crypto.subtle.exportKey('jwk', pair.privateKey) });
  return `http://${ip}:${PORT}/?k=${encode(await crypto.subtle.exportKey('raw', pair.publicKey))}`;
}

/** Štyri číslice z odtlačku kľúča; rovnaké ukáže iPhone. */
export async function checkOf(key) {
  const d = new Uint8Array(await crypto.subtle.digest('SHA-256', key)).slice(0, 4);
  return String(d.reduce((n, b) => (n * 256 + b) % 10_000, 0)).padStart(4, '0');
}
/** V nainštalovanej appke sa iPhonu pýta priamo. Vráti stav: číslo, ktoré má potvrdiť, alebo hotové údaje. */
export async function ask(url) {
  const r = await fetch(url.replace('/?', '/data?'), { cache: 'no-store', signal: AbortSignal.timeout(6000) });
  return r.json();
}
export const checkFor = url => checkOf(decode(new URL(url).searchParams.get('k')));

/** Rozšifruje, čo poslal iPhone: verejný kľúč (65 bajtov), nonce (12), údaje a značka. */
export async function open(text) {
  const saved = store.read('transferKey', null);
  store.forget('transferKey');
  if (!saved || Date.now() - saved.t > 30 * 60_000) throw new Error('Prenos vypršal, začnite ho znova.');
  const data = decode(text);
  const mine = await crypto.subtle.importKey('jwk', saved.key, curve, false, ['deriveBits']);
  const theirs = await crypto.subtle.importKey('raw', data.slice(0, 65), curve, false, []);
  const secret = await crypto.subtle.deriveBits({ name: 'ECDH', public: theirs }, mine, 256);
  const base = await crypto.subtle.importKey('raw', secret, 'HKDF', false, ['deriveKey']);
  const key = await crypto.subtle.deriveKey({ name: 'HKDF', hash: 'SHA-256', salt: new Uint8Array(), info: new TextEncoder().encode('kino-prenos-1') }, base, { name: 'AES-GCM', length: 256 }, false, ['decrypt']);
  const plain = await crypto.subtle.decrypt({ name: 'AES-GCM', iv: data.slice(65, 77) }, key, data.slice(77));
  return JSON.parse(new TextDecoder().decode(plain));
}
/** Údaje v adrese stránky; z adresy aj z histórie sa hneď odstránia. */
export function incoming() {
  const m = /^#prenos=([\w-]+)$/.exec(location.hash);
  if (location.hash) history.replaceState(history.state, '', location.pathname + location.search);
  return m?.[1] ?? null;
}
