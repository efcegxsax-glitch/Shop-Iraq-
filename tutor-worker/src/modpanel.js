// A moderator signed in to the admin panel with their own account: which Worker calls the sections the admin opened for them
// (mods/{uid}/p, read with the moderator's own sign-in) allow. The admin account (ADMIN_EMAIL) may make all of them.
// Tested in tools/modpanel-test.mjs.
export const MOD_MODES = {
    adminpush: ['secComms', 'secStudy', 'secCheat'],
    admincancel: ['secComms'],
    newsrun: ['secNews'], newsact: ['secNews'],
    examread: ['secStudy'], examgen: ['secStudy'],
};
export const MOD_PANEL_PUSH_GAP = 2 * 60000;   // between two pushes of the same moderator

export function modAllowed(mode, m, body) {
    const keys = MOD_MODES[mode];
    if (!keys || !m || m.on !== true || !m.p) return false;
    const has = (k) => m.p[k] === true;
    if (mode === 'adminpush') {
        if (has('secComms') || has('secStudy')) return true;
        // the cheating moderator: a warning to one to five students, never to everybody
        const uids = Array.isArray(body && body.uids) ? body.uids : [];
        const govs = Array.isArray(body && body.govs) ? body.govs : [];
        return has('secCheat') && uids.length >= 1 && uids.length <= 5 && !govs.length;
    }
    return keys.some(has);
}

// ---------- what a moderator sees of the orders, the complaints and the vent alerts ----------
// The database refuses them both to a moderator (tools/rules.py): they hold the student's phone and address. The Worker reads them and gives
// only the fields below, never the phone, the address, the note on the order or the complaint's picture (a screenshot can show an account);
// a phone or an email typed inside the text is covered too. A vent alert comes without its writer: venting is anonymous for moderators.
export const MOD_LISTS = { orders: 'secOrders', complaints: 'secComm', alerts: 'secComm' };
const LATIN = (t) => t.replace(/[\u0660-\u0669]/g, (d) => String(d.charCodeAt(0) - 0x660)).replace(/[\u06F0-\u06F9]/g, (d) => String(d.charCodeAt(0) - 0x6F0));
export function cover(text) {
    const t = String(text == null ? '' : text);
    return t.replace(/[^\s@<>،]+\s?@\s?[^\s@<>،]+\.[^\s@<>،]+/g, '(إيميل مخفي)')
        .replace(/[+(]?[0-9\u0660-\u0669\u06F0-\u06F9](?:[\s().\-_/\u200e\u200f\u202a-\u202e]{0,3}[0-9\u0660-\u0669\u06F0-\u06F9]){7,}/g, (m) => {
            const d = LATIN(m).replace(/\D/g, '');
            return /^(\+|00)?20[0-9]{2}(0[1-9]|1[0-2])[0-3][0-9]$/.test(d) ? m : '(رقم مخفي)';   // a date like 2026/12/30 stays
        });
}
const pickKeys = (o, keys) => Object.fromEntries(keys.filter((k) => o[k] !== undefined && o[k] !== null).map((k) => [k, typeof o[k] === 'string' ? cover(o[k]) : o[k]]));
export function modOrder(id, o) {
    const items = {};
    for (const [k, i] of Object.entries((o && o.items) || {})) if (i && typeof i === 'object') items[k] = { ...pickKeys(i, ['n', 'pd', 'pp']), q: Number(i.q) || 1 };
    return { id, ...pickKeys(o || {}, ['name', 'gov', 'totalD', 'totalP', 'pay', 'st', 'at', 'rate', 'refunded']), items };
}
export function modComplaint(uid, id, x) {
    return { id, uid, ...pickKeys(x || {}, ['k', 't', 'st', 'r', 'n', 's', 'ver', 'dev', 'view', 'at']), ...(x && x.ph ? { hasPh: 1 } : {}), ...(x && x.img ? { hasImg: 1 } : {}) };
}
export const modAlert = (id, a) => ({ id, ...pickKeys(a || {}, ['kind', 'tx', 'w', 'where', 'at']) });
export const modListAllowed = (what, m) => !!m && m.on === true && !!m.p && Object.hasOwn(MOD_LISTS, what) && m.p[MOD_LISTS[what]] === true;
// db: makeDb -> { list }, the newest 300
export async function modList(db, what) {
    const v = (await db.get({ orders: 'shopOrders', complaints: 'complaints', alerts: 'ventAlerts' }[what])) || {};
    const all = what !== 'complaints' ? Object.entries(v) : Object.entries(v).flatMap(([u, l]) => Object.entries(l || {}).map(([id, x]) => [id, x, u]));
    return { list: all.filter((r) => r[1] && typeof r[1] === 'object').sort((a, b) => (Number(b[1].at) || 0) - (Number(a[1].at) || 0)).slice(0, 300).map(([id, x, u]) => (what === 'orders' ? modOrder(id, x) : what === 'alerts' ? modAlert(id, x) : modComplaint(u, id, x))) };
}
