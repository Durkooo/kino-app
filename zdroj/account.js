// Účet pri zdroji zabudovanom v Kine. Prenesené z BuiltInSource.swift. Prihlásenie príde z iPhonu ako odtlačok hesla, heslo samo sa sem nedostane.
import { plural } from './rules.js';
import { savePlan } from './store.js';

/** isAccount = s účtom sa neprehrá nič; isFile = týka sa jediného súboru, ostatné môžu ísť. */
export class Problem extends Error {
  constructor(note, kind = null) { super(note); this.isAccount = kind === 'account'; this.isFile = kind === 'file'; }
  get sentence() { return this.message[0].toUpperCase() + this.message.slice(1) + '.'; }
}
export const badLogin = () => new Problem('prihlásenie už neplatí, preneste ho z iPhonu znova', 'account');

const REFUSED = 5 * 60_000;
const isSame = (a, b) => !!a && !!b && a.login === b.login && a.key === b.key;

export class Account {
  #last = null; #running = null;
  /** stored = uložený { login, key }; signIn(účet) → { session, isPaid, days, date }; plan = ako sa predplatné volá; unpaid = prečo sa bez neho neprehrá. */
  constructor({ key, name, plan, unpaid, valid, stored, signIn }) { Object.assign(this, { key, name, plan, valid, stored, signIn }); this.unpaid = () => new Problem(unpaid, 'account'); }

  get isReady() { return !!this.stored(); }

  /** isFresh = overiť účet znova, aj keď si ho ešte pamätáme (Nastavenia, zlyhané prehrávanie). */
  async login(isFresh = false) {
    const account = this.stored();
    if (!account) throw new Problem('chýba prihlásenie', 'account');
    const last = this.#last;
    if (!isFresh && isSame(last?.account, account) && Date.now() < last.until) { if (last.problem) throw last.problem; return last.login; }
    if (!isSame(this.#running?.account, account)) this.#running = { account, job: this.signIn(account) };
    const mine = this.#running;
    try {
      const l = await mine.job;
      if (isSame(this.stored(), account)) savePlan(this.key, l);
      // Účet bez predplatného môže byť o chvíľu predĺžený, preto sa nepamätá.
      this.#last = l.isPaid ? { account, login: l, until: Date.now() + this.valid } : null;
      return l;
    } catch (e) {
      // Odmietnuté heslo sa neskúša stále dookola; po výpadku sa môže hneď znova.
      this.#last = e.isAccount ? { account, problem: e, until: Date.now() + REFUSED } : null;
      throw e;
    } finally { if (this.#running === mine) this.#running = null; }
  }
  /** To isté, ale účet bez predplatného je chyba. */
  async paid(isFresh) { const l = await this.login(isFresh); if (!l.isPaid) throw this.unpaid(); return l; }
  /** Prečo sa s účtom neprehrá nič, inak null. Po výpadku sa prihlásenie skúsi znova pri prehrávaní. */
  blocker() { return this.paid().then(() => null, e => e.isAccount ? e.message : null); }
  /** Stav účtu do Nastavení: { ok, text } */
  async status() {
    try { const l = await this.paid(true); return { ok: true, text: l.days > 0 ? `${this.plan} ešte ${plural(l.days, 'deň', 'dni', 'dní')}` : this.plan }; }
    catch (e) { return { ok: false, text: e.sentence ?? `${this.name} neodpovedá.` }; }
  }
}
