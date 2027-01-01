// Témy a vek vo webe musia byť rovnaké ako v appke (Topics.swift, AgeLimit.swift).
import { readFileSync } from 'fs';
import * as topics from '../web/zdroj/topics.js';
import { years, best, certifications, label, spoken } from '../web/zdroj/age.js';
let bad = 0, ok = 0; const is = (n, a, b) => { if (JSON.stringify(a) === JSON.stringify(b)) ok++; else { bad++; console.log('   ✗', n, JSON.stringify(a), JSON.stringify(b)); } };
const swift = readFileSync('/home/user/kino-app/Kino/Topics.swift', 'utf8'), nums = s => s.split(',').map(Number);
const own = [...swift.matchAll(/FilmTopic\(id: "([^"]+)", title: "([^"]+)", text: "([^"]+)",\s*cover: "(tt\d+)", keywords: \[([^\]]+)\](?:, genres: \[([^\]]+)\])?(?:, without: (\d+))?\)/g)].map(m => ({ id: m[1], title: m[2], text: m[3], cover: m[4], keywords: nums(m[5]), ...(m[6] ? { genres: nums(m[6]) } : {}), ...(m[7] ? { without: +m[7] } : {}) }));
is('zoznam', topics.ALL, own); is('počet', own.length, 24); is('podľa id', [topics.byId('sk-cz') === topics.LOCAL, topics.byId('mafia').title, topics.byId('nic')], [true, 'Mafia', undefined]);
is('otázka', topics.query(topics.byId('katastrofy'), 'popular'), { with_keywords: '5096|189411', with_genres: '28|12|53|18', without_genres: 35, 'vote_count.gte': 50 });
is('hlasy', ['popular', 'rating', 'newest'].map(s => [topics.query(topics.ALL[0], s)['vote_count.gte'], topics.query(topics.LOCAL, s)['vote_count.gte']]), [[50, 3], [300, 30], [20, 1]]);
is('slovenské a české', topics.query(topics.LOCAL, 'newest'), { without_genres: 99, with_original_language: 'sk|cs', 'with_runtime.gte': 60, 'vote_count.gte': 1 });
is('krajiny', [['12', 'SK'], ['U', 'SK'], ['15+', 'CZ'], ['', 'SK'], [' ', 'SK'], ['0', 'DE'], ['FSK 16', 'DE'], ['12A', 'GB'], ['PG', 'GB'], ['R18', 'GB'], ['TP', 'FR'], ['KN', 'HU'], ['AL', 'NL'], ['99', 'HU']].map(x => years(...x)), [12, 0, 15, null, null, 0, 16, 12, null, 18, 0, 0, 0, null]);
is('amerika', ['PG-13', 'R', 'NC-17', 'PG', 'NR', 'G', 'TV-Y7', 'TV-14', 'TV-MA', 'TV-PG'].map(x => years(x, 'US')), [13, 17, 18, null, null, 0, 7, 14, 17, null]);
is('prednosť', [{ US: ['R'], DE: ['12'], CZ: ['', '15'] }, { US: ['R'], DE: ['12'] }, { SK: [''], US: ['R'] }, { IN: ['18'], US: ['PG'] }, {}].map(best), [15, 12, 17, null, null]);
is('film', certifications({ release_dates: { results: [null, { iso_3166_1: 'SK', release_dates: [{ certification: '18', type: 5 }, { certification: '12', type: 3 }, { type: 1 }] }, { iso_3166_1: 'CZ' }, { x: 1 }] } }), { SK: ['12', '18', undefined], CZ: [] });
is('poškodené', [certifications({ release_dates: 'zle' }), certifications({}), best(certifications({ content_ratings: { results: [{ iso_3166_1: 'GB', rating: '15' }] } }))], [{}, {}, 15]); is('nápis', [label(0), label(12), spoken(12)], ['pre všetkých', '12+', 'Od 12 rokov']);
console.log(`logika témy a vek: ${ok} kontrol v poriadku, ${bad} chýb`); process.exitCode = bad ? 1 : 0;
