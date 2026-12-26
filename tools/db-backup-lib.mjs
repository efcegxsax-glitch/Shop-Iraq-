// Shared by tools/db-backup.mjs and tools/db-restore.mjs: signing in as the service account, the database's REST address,
// and the backup file's encryption. A backup file is "AKB1" + 12-byte IV + AES-256-GCM(gzip(one JSON line per piece: {"p": path, "v": value})) + 16-byte tag.
// The key comes from the service account's private key (the FIREBASE_SERVICE_ACCOUNT secret), so only who holds that secret can open
// a backup, even though the files sit with a public repository's runs. BACKUP_KEY (any text) is used instead when given (the tests).
import crypto from 'crypto';

export const DB_URL = String(process.env.DB_URL || 'https://iraqi-student-platform-9918d-default-rtdb.firebaseio.com').replace(/\/$/, '');
const NS = process.env.DB_NS || '';   // the emulator's namespace

function sa() {
    let raw = String(process.env.FIREBASE_SA || '').trim();
    if (!raw) return null;
    if (raw[0] !== '{') raw = Buffer.from(raw, 'base64').toString('utf8');
    return JSON.parse(raw);
}
export function backupKey() {
    const s = process.env.BACKUP_KEY || (sa() || {}).private_key;
    if (!s) return null;
    return crypto.createHash('sha256').update('akadmy-backup-v1\n' + s).digest();
}
export async function token() {
    if (process.env.RULES_TOKEN) return process.env.RULES_TOKEN;
    const a = sa(); if (!a) return null;
    const b64 = (o) => Buffer.from(typeof o === 'string' ? o : JSON.stringify(o)).toString('base64url');
    const iat = Math.floor(Date.now() / 1000);
    const unsigned = b64({ alg: 'RS256', typ: 'JWT' }) + '.' + b64({ iss: a.client_email, scope: 'https://www.googleapis.com/auth/firebase.database https://www.googleapis.com/auth/userinfo.email', aud: 'https://oauth2.googleapis.com/token', iat, exp: iat + 3000 });
    const sig = crypto.createSign('RSA-SHA256').update(unsigned).sign(a.private_key).toString('base64url');
    const r = await fetch('https://oauth2.googleapis.com/token', { method: 'POST', headers: { 'Content-Type': 'application/x-www-form-urlencoded' }, body: 'grant_type=' + encodeURIComponent('urn:ietf:params:oauth:grant-type:jwt-bearer') + '&assertion=' + unsigned + '.' + sig });
    const j = await r.json().catch(() => ({}));
    if (!r.ok || !j.access_token) throw new Error('could not sign in with the service account (' + r.status + ' ' + (j.error_description || j.error || '') + ')');
    return j.access_token;
}
export function url(path, params = {}) {
    const q = new URLSearchParams(params); if (NS) q.set('ns', NS);
    const p = String(path || '').split('/').filter(Boolean).map(encodeURIComponent).join('/');
    return DB_URL + '/' + p + '.json' + (q.toString() ? '?' + q : '');
}
export function encrypt(buf, key) {
    const iv = crypto.randomBytes(12), c = crypto.createCipheriv('aes-256-gcm', key, iv);
    const body = Buffer.concat([c.update(buf), c.final()]);
    return Buffer.concat([Buffer.from('AKB1'), iv, body, c.getAuthTag()]);
}
export function decrypt(file, key) {
    if (file.subarray(0, 4).toString() !== 'AKB1') throw new Error('not a backup file');
    const iv = file.subarray(4, 16), tag = file.subarray(file.length - 16), d = crypto.createDecipheriv('aes-256-gcm', key, iv);
    d.setAuthTag(tag);
    try { return Buffer.concat([d.update(file.subarray(16, file.length - 16)), d.final()]); } catch (e) { throw new Error('wrong key, or the file is damaged'); }
}
