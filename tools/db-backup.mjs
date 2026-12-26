// النسخة الاحتياطية: the whole Realtime Database to one encrypted file. Run every night by .github/workflows/db-backup.yml.
//   FIREBASE_SA='{...}' OUT=backup.akb node tools/db-backup.mjs
// Big parts are fetched piece by piece (a REST read has a size limit). Prints how many pieces and bytes. Exit 3: no key given.
import fs from 'fs';
import zlib from 'zlib';
import { token, url, backupKey, encrypt } from './db-backup-lib.mjs';

const OUT = process.env.OUT || 'backup.akb';
const t = await token().catch((e) => { console.error(e.message); process.exit(1); });
const key = backupKey();
if (!t || !key) { console.log('::notice::No backup: add the FIREBASE_SERVICE_ACCOUNT secret.'); process.exit(3); }
const H = { Authorization: 'Bearer ' + t };

async function read(path, params) {
    for (let i = 0; ; i++) {
        const r = await fetch(url(path, params), { headers: H }).catch((e) => ({ ok: false, status: 0, text: async () => String(e) }));
        if (r.ok) return { ok: true, v: await r.json() };
        const txt = await r.text();
        if ((r.status === 400 || r.status === 413) && /size|large|exceed/i.test(txt)) return { ok: false, tooBig: true };
        if (i >= 3) throw new Error('reading /' + path + ' failed: ' + r.status + ' ' + txt.slice(0, 200));
        await new Promise((res) => setTimeout(res, 2000 * (i + 1)));
    }
}
const lines = [];
let pieces = 0;
async function take(path, depth) {
    const r = await read(path);
    if (r.ok) { if (r.v !== null) { lines.push(JSON.stringify({ p: path, v: r.v })); pieces++; } return; }
    if (depth >= 4) throw new Error('/' + path + ' is too big even piece by piece');
    const kids = (await read(path, { shallow: 'true' })).v || {};
    for (const k of Object.keys(kids)) await take(path + '/' + k, depth + 1);
}
const top = (await read('', { shallow: 'true' })).v || {};
for (const k of Object.keys(top).sort()) await take(k, 1);
const raw = Buffer.from(lines.join('\n'), 'utf8');
fs.writeFileSync(OUT, encrypt(zlib.gzipSync(raw, { level: 9 }), key));
console.log(`Backed up ${Object.keys(top).length} parts in ${pieces} pieces: ${(raw.length / 1048576).toFixed(1)} MB, ${(fs.statSync(OUT).size / 1048576).toFixed(1)} MB in the file.`);
