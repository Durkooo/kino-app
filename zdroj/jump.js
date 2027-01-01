// „Späť na 1:12:30“: miesto, z ktorého sa odskočilo inam. Prenesené z JumpBack.swift.
/** Kratší skok sa vráti tlačidlom o 10 s. Návrat sa ponúka dve minúty. */
const SHORTEST = 60, OFFERED = 120_000;
/** Hľadanie správneho miesta býva na viac skokov; platí miesto pred prvým. */
const SERIES = 20_000;

export class JumpBack {
  #origin = null; #moved = 0; #at = -Infinity;
  jumped(from, to, now = Date.now()) {
    // Krátky skok na novom mieste návrat na to pôvodné nezruší.
    const isShort = Math.abs(to - from) < SHORTEST && Math.abs(this.#moved) >= SHORTEST;
    if (this.#origin == null || now - this.#at > (isShort ? OFFERED : SERIES)) { this.#origin = from; this.#moved = 0; }
    this.#moved += to - from;
    this.#at = now;
  }
  clear() { this.#origin = null; this.#moved = 0; }
  /** Kam sa dá vrátiť, alebo null. */
  offer(now = Date.now()) { return this.#origin >= 10 && Math.abs(this.#moved) >= SHORTEST && now - this.#at < OFFERED ? this.#origin : null; }
}
