// ترجيع من النسخة الاحتياطية. Run by .github/workflows/db-restore.yml (Actions -> Restore the database -> Run workflow).
//   FIREBASE_SA='{...}' FILE=backup.akb ONLY=news node tools/db-restore.mjs              (only shows what it would put back)
//   FIREBASE_SA='{...}' FILE=backup.akb ONLY=news CONFIRM=RESTORE node tools/db-restore.mjs
// ONLY: the part to put back (news, users/abc123, ...), or "ALL" for everything. What is there now is saved first to BEFORE (an
// encrypted file in the same format), so the restore itself can be undone with that file.
import fs from 'fs';
import zlib from 'zlib';
import { token, url, backupKey, encrypt, decrypt } from './db-backup-lib.mjs';

const FILE = process.env.FILE || 'backup.akb', ONLY = String(process.env.ONLY || '').trim().replace(/^\/+|\/+$/g, ''), GO = process.env.CONFIRM === 'RESTORE';
const BEFORE = process.env.BEFORE || 'before-restore.akb';
if (!ONLY) { console.error('Say which part to put back (ONLY), or ALL.'); process.exit(1); }
if (!/^(ALL|[^.#$\[\]]{1,300})$/.test(ONLY)) { console.error('Not a database path: ' + ONLY); process.exit(1); }
const key = backupKey();
if (!key) { console.error('No key: the FIREBASE_SERVICE_ACCOUNT secret is needed.'); process.exit(1); }
let lines;
try { lines = zlib.gunzipSync(decrypt(fs.readFileSync(FILE), key)).toString('utf8').split('\n').filter(Boolean).map((l) => JSON.parse(l)); }
catch (e) { console.error('The backup could not be opened: ' + e.message); process.exit(1); }
// the pieces to write: each backup piece inside ONLY, or the part of a bigger piece that ONLY names
const want = [];
if (ONLY === 'ALL') for (const l of lines) want.push(l);
else for (const l of lines) {
    if (l.p === ONLY || l.p.startsWith(ONLY + '/')) want.push(l);
    else if (ONLY.startsWith(l.p + '/')) { let v = l.v; for (const k of ONLY.slice(l.p.length + 1).split('/')) v = v && typeof v === 'object' ? v[k] : undefined; want.push({ p: ONLY, v: v === undefined ? null : v }); }
}
const backedUp = new Set(want.map((w) => w.p));
const size = (v) => JSON.stringify(v === undefined ? null : v).length;
console.log(`The backup has ${lines.length} pieces. To put back${ONLY === 'ALL' ? ' (everything)' : ' under /' + ONLY}: ${want.length} pieces, ${(want.reduce((a, w) => a + size(w.v), 0) / 1048576).toFixed(2)} MB.`);
for (const w of want.slice(0, 15)) console.log('  /' + w.p + '  ' + (w.v === null ? '(empty in the backup: will be removed)' : size(w.v) + ' bytes'));
if (want.length > 15) console.log('  ...');
if (!want.length) { console.log('Nothing in the backup for that part.'); process.exit(0); }
if (!GO) { console.log('::notice::Only shown, nothing written. To put it back, run again with confirm = RESTORE.'); process.exit(0); }

const t = await token().catch((e) => { console.error(e.message); process.exit(1); });
const H = { Authorization: 'Bearer ' + t };
// a whole restore also removes parts that are in the database now but were not in the backup
if (ONLY === 'ALL') {
    const top = (await (await fetch(url('', { shallow: 'true' }), { headers: H })).json()) || {};
    for (const k of Object.keys(top)) if (![...backedUp].some((p) => p === k || p.startsWith(k + '/'))) want.push({ p: k, v: null });
}
// what is there now, first, in case the restore has to be undone
const now = [];
for (const w of want) { const r = await fetch(url(w.p), { headers: H }); if (!r.ok) { console.error('reading /' + w.p + ' failed: ' + r.status); process.exit(1); } now.push(JSON.stringify({ p: w.p, v: await r.json() })); }
fs.writeFileSync(BEFORE, encrypt(zlib.gzipSync(Buffer.from(now.join('\n'))), key));
let n = 0;
for (const w of want) {
    const r = await fetch(url(w.p), { method: w.v === null ? 'DELETE' : 'PUT', headers: { ...H, 'Content-Type': 'application/json' }, body: w.v === null ? undefined : JSON.stringify(w.v) });
    if (!r.ok) { console.error('writing /' + w.p + ' failed: ' + r.status + ' ' + (await r.text()).slice(0, 200) + `. ${n} pieces were written before it; the file ${BEFORE} has what was there.`); process.exit(1); }
    n++;
}
console.log(`Put back ${n} pieces. What was there before is in ${BEFORE}.`);
