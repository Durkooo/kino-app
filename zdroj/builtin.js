// Zdroje zabudované priamo v Kine, na ktoré treba vlastný účet. V zozname zdrojov sa správajú ako addony.
import * as webshare from './webshare.js';
import * as sosac from './sosac.js';

export const ALL = [webshare, sosac];
export const nameOf = s => s.ADDON.manifest.name;
export const of = addon => ALL.find(s => s.ADDON === addon);
export const ownerOf = url => ALL.find(s => s.owns(url));
export const ready = () => ALL.filter(s => s.account.isReady);
/** Kto pozeral cez addon Webshare alebo Sosáč, pokračuje tým istým súborom aj cez vstavaný zdroj a naopak. */
export const isSameAddon = (a, b) => a === b || ALL.some(s => s.isAddon(a) && s.isAddon(b));
