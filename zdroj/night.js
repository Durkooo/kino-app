// Pokojný zvuk v noci: výbuchy tichšie, reč zrozumiteľnejšia. Ide to len pri videu, ktorého zvuk smie stránka čítať.
// V iPhone to robí NightSound.swift cez ekvalizér VLC, tu kompresor prehliadača.

/** Dovolí server stránke čítať obsah videa? Stačí začiatok odpovede, potom sa spojenie zavrie. */
export async function canRead(url) {
  const stop = new AbortController(), timer = setTimeout(() => stop.abort(), 5000);
  try { return (await fetch(url, { signal: stop.signal, credentials: 'omit', referrerPolicy: 'no-referrer', cache: 'no-store' })).ok; }
  catch { return false; } finally { clearTimeout(timer); stop.abort(); }
}

/** Zapojenie úpravy: menej dunenia, výraznejšia reč, kompresor a hlasitosť, pri ktorej reč ostane tam, kde bola. */
export function chain(ctx) {
  const node = (make, set) => { const n = ctx[make](); for (const [k, v] of Object.entries(set)) { if (n[k] instanceof AudioParam) n[k].value = v; else n[k] = v; } return n; };
  const all = [
    node('createBiquadFilter', { type: 'lowshelf', frequency: 110, gain: -9 }),
    node('createBiquadFilter', { type: 'peaking', frequency: 2400, Q: 0.7, gain: 4 }),
    node('createDynamicsCompressor', { threshold: -30, knee: 10, ratio: 8, attack: 0.004, release: 0.35 }),
    node('createGain', { gain: 0.62 }),
  ];
  all.reduce((a, b) => { a.connect(b); return b; });
  return { input: all[0], output: all.at(-1) };
}

/** Zvuk jedného videa. Keď je raz zapojený, ide cez úpravu vždy, vypnutá len nič nemení. */
export class NightSound {
  #ctx; #from; #chain; #meter; #data;
  /** Ako dlho (ms) film hrá bez jediného zvuku, aj keď by mal hrať. */
  silent = 0; heard = false; isOn = false;
  constructor(video) {
    this.#ctx = new AudioContext({ latencyHint: 'playback' });
    this.#from = this.#ctx.createMediaElementSource(video);
    this.#chain = chain(this.#ctx);
    this.#chain.output.connect(this.#ctx.destination);
    this.#meter = this.#ctx.createAnalyser();
    this.#data = new Float32Array(this.#meter.fftSize);
    this.set(true);
    this.#ctx.resume().catch(() => {});
  }
  set(isOn) {
    this.isOn = isOn;
    this.#from.disconnect();
    this.#from.connect(isOn ? this.#chain.input : this.#ctx.destination);
    this.#from.connect(this.#meter);
  }
  /** Volá sa počas prehrávania každých ms milisekúnd. */
  listen(ms) {
    if (this.#ctx.state === 'suspended') this.#ctx.resume().catch(() => {});
    if (this.heard) return;
    this.#meter.getFloatTimeDomainData(this.#data);
    if (this.#data.some(x => x !== 0)) this.heard = true; else this.silent += ms;
  }
  close() { this.#from.disconnect(); this.#ctx.close().catch(() => {}); }
}
