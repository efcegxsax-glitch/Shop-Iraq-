// Checks the Google sign-in hand-off (tutor-worker/src/ghand.js) with a fake database.
//   node tools/ghand-test.mjs
import { handPut, handGet } from '../tutor-worker/src/ghand.js';
let ok = 0, bad = 0;
const t = (n, c, i) => { if (c) ok++; else { bad++; console.log('FAIL', n, i === undefined ? '' : JSON.stringify(i)); } };
const D = {};
const db = { get: async (p) => (p in D ? D[p] : null), put: async (p, v) => { D[p] = v; }, del: async (p) => { delete D[p]; } };
const CODE = 'abcdefghijklmnopqrstuvwxyz12', TOK = 'eyJhbGciOiJSUzI1NiJ9.eyJzdWIiOiIxMjM0NTYifQ.c2lnbmF0dXJlc2lnbmF0dXJl', NOW = 1_800_000_000_000;
t('nothing yet: wait', (await handGet(db, CODE, NOW)).wait === true);
t('bad code refused', (await handPut(db, 'short', TOK, NOW)).error === 'bad' && (await handGet(db, 'x y', NOW)).error === 'bad');
t('not a token refused', (await handPut(db, CODE, 'hello', NOW)).error === 'bad' && (await handPut(db, CODE, 'a'.repeat(5000), NOW)).error === 'bad' && (await handPut(db, CODE, 5, NOW)).error === 'bad');
t('put', (await handPut(db, CODE, TOK, NOW)).ok === true);
t('a second put for the same code is refused', (await handPut(db, CODE, TOK + 'x', NOW)).error === 'used');
const g = await handGet(db, CODE, NOW + 5000);
t('get once', g.t === TOK, g);
t('then gone', (await handGet(db, CODE, NOW + 6000)).wait === true && !('gHand/' + CODE in D));
await handPut(db, CODE, TOK, NOW);
t('older than 10 minutes: not handed out, deleted', (await handGet(db, CODE, NOW + 11 * 60000)).gone === true && !('gHand/' + CODE in D));
console.log(bad ? `${bad} FAILED, ${ok} passed` : `all ${ok} passed`);
process.exit(bad ? 1 : 0);
