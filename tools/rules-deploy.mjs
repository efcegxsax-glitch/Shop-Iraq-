// Publishes database.rules.json to the live Realtime Database, so nobody has to paste it into the
// Firebase console by hand. Run by .github/workflows/db-rules.yml after the rules tests pass.
//
//   FIREBASE_SA='{...service account key file...}' node tools/rules-deploy.mjs
//
// Optional: DB_URL (defaults to the app's database), RULES_TOKEN (an access token to use instead of
// the service account; the emulator takes "owner"), OUT_DIR (where the old rules are saved first).
// Exit codes: 0 published or already the same, 1 failed, 3 skipped because no key was given.
import crypto from 'crypto';
import fs from 'fs';

const DB_URL = String(process.env.DB_URL || 'https://iraqi-student-platform-9918d-default-rtdb.firebaseio.com').replace(/\/$/, '');
const rulesPath = new URL('../database.rules.json', import.meta.url);
const text = fs.readFileSync(rulesPath, 'utf8');
try { JSON.parse(text); } catch (e) { console.error('database.rules.json is not valid JSON:', e.message); process.exit(1); }

async function token() {
    if (process.env.RULES_TOKEN) return process.env.RULES_TOKEN;
    let raw = String(process.env.FIREBASE_SA || '').trim();
    if (!raw) return null;
    if (raw[0] !== '{') raw = Buffer.from(raw, 'base64').toString('utf8');
    const sa = JSON.parse(raw);
    const b64 = (o) => Buffer.from(typeof o === 'string' ? o : JSON.stringify(o)).toString('base64url');
    const iat = Math.floor(Date.now() / 1000);
    const unsigned = b64({ alg: 'RS256', typ: 'JWT' }) + '.' + b64({ iss: sa.client_email, scope: 'https://www.googleapis.com/auth/firebase.database https://www.googleapis.com/auth/userinfo.email', aud: 'https://oauth2.googleapis.com/token', iat, exp: iat + 600 });
    const sig = crypto.createSign('RSA-SHA256').update(unsigned).sign(sa.private_key).toString('base64url');
    const r = await fetch('https://oauth2.googleapis.com/token', { method: 'POST', headers: { 'Content-Type': 'application/x-www-form-urlencoded' }, body: 'grant_type=' + encodeURIComponent('urn:ietf:params:oauth:grant-type:jwt-bearer') + '&assertion=' + unsigned + '.' + sig });
    const j = await r.json().catch(() => ({}));
    if (!r.ok || !j.access_token) throw new Error('could not sign in with the service account (' + r.status + ' ' + (j.error_description || j.error || '') + ')');
    return j.access_token;
}

// the same rules, whatever the spacing: compare the parsed objects
const same = (a, b) => { try { return JSON.stringify(JSON.parse(a)) === JSON.stringify(JSON.parse(b)); } catch (e) { return false; } };

const t = await token().catch((e) => { console.error(e.message); process.exit(1); });
if (!t) { console.log('::notice::Rules not published: add the FIREBASE_SERVICE_ACCOUNT secret.'); process.exit(3); }
const H = { Authorization: 'Bearer ' + t };
const url = DB_URL + '/.settings/rules.json' + (process.env.DB_QUERY || ''); // DB_QUERY: '?ns=...' for the emulator

const cur = await fetch(url, { headers: H });
if (!cur.ok) { console.error('reading the live rules failed:', cur.status, (await cur.text()).slice(0, 300)); process.exit(1); }
const live = await cur.text();
if (process.env.OUT_DIR) { fs.mkdirSync(process.env.OUT_DIR, { recursive: true }); fs.writeFileSync(process.env.OUT_DIR + '/rules-before.json', live); }
if (same(live, text)) { console.log('The live rules are already these. Nothing to publish.'); process.exit(0); }

const put = await fetch(url, { method: 'PUT', headers: { ...H, 'Content-Type': 'application/json' }, body: text });
if (!put.ok) { console.error('publishing failed:', put.status, (await put.text()).slice(0, 500)); process.exit(1); }
const after = await (await fetch(url, { headers: H })).text();
if (!same(after, text)) { console.error('published, but reading them back gives something else'); process.exit(1); }
console.log('Published the rules (' + text.length + ' bytes). The old ones are kept in the run\'s files.');
