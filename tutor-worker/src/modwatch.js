// الإيقاف التلقائي للمشرف: every minute the Worker counts what each moderator removed (the panel's recycle bin, trash/{id} with by = their uid)
// and banned (their own lines in the audit log) in the last ten minutes. At the limit (siteConfig/modAutoOff, 15 when not set, 0 = never)
// the moderator is switched off (mods/{uid}/on = false: the database rules then refuse everything they try) and the admin's phones
// (the same list as the cheating alerts, cheatWatch/cfg/to) are told. Switching them back on is the admin's, in the panel.
// Tested in tools/modwatch-test.mjs.
export const MOD_WINDOW = 10 * 60000, MOD_LIMIT = 15, BIN_KEEP = 7 * 86400000;

// deps: { now, push(uids, title, text, key) -> true when sent }
export async function modWatch(db, { now, push }) {
    // the recycle bin keeps 7 days: older lines go, a few at a time
    const old = await db.get('trash', `&orderBy="at"&endAt=${now - BIN_KEEP}&limitToFirst=40`).catch(() => null);
    const drop = Object.keys(old || {}).filter((k) => !(Number((old[k] || {}).at) >= now - BIN_KEEP));
    if (drop.length) {
        const gone = Object.fromEntries(drop.map((k) => ['trash/' + k, null]));
        // a vent post a moderator deleted keeps who wrote it (for the admin, and for putting it back) until its line leaves the bin
        const posts = [...new Set(drop.map((k) => /^vent\/([^/]+)$/.exec((old[k] || {}).p || '')).filter(Boolean).map((m) => m[1]))];
        await Promise.all(posts.map(async (id) => { if ((await db.get('vent/' + id).catch(() => 'x')) === null) for (const n of ['ventOwners', 'ventReplyOwners', 'ventReactOwners', 'ventReports']) gone[n + '/' + id] = null; }));
        await db.update(gone);
    }
    const set = await db.get('siteConfig/modAutoOff').catch(() => null);
    const limit = typeof set === 'number' ? set : MOD_LIMIT;
    if (!(limit > 0)) return { off: [], limit, dropped: drop.length };
    const since = now - MOD_WINDOW;
    const [trash, log, mods] = await Promise.all([db.get('trash', `&orderBy="at"&startAt=${since}`), db.get('auditLog', `&orderBy="at"&startAt=${since}`), db.get('mods')]);
    const n = {};
    for (const t of Object.values(trash || {})) if (t && typeof t.by === 'string' && t.at >= since) n[t.by] = (n[t.by] || 0) + 1;
    for (const l of Object.values(log || {})) if (l && l.by && l.by.t === 'mod' && typeof l.by.u === 'string' && l.at >= since && (l.k === 'ban' || l.k === 'ventBan')) n[l.by.u] = (n[l.by.u] || 0) + 1;
    const off = Object.keys(n).filter((u) => n[u] >= limit && ((mods || {})[u] || {}).on === true).map((u) => ({ u, n: n[u] }));
    if (!off.length) return { off, limit, dropped: drop.length };
    const upd = {};
    for (const o of off) {
        upd['mods/' + o.u + '/on'] = false;
        upd['auditLog/' + now + '_auto_' + o.u.slice(0, 8)] = { at: now, by: { t: 'auto' }, k: 'modAutoOff', uid: o.u, v: o.n };
    }
    await db.update(upd);
    const names = await Promise.all(off.map((o) => db.get('pub/' + o.u + '/n').catch(() => null)));
    const to = Object.keys((((await db.get('cheatWatch/cfg').catch(() => null)) || {}).to) || {}).slice(0, 5);
    let sent = false;
    if (to.length) {
        const who = off.map((o, i) => (names[i] || 'مشرف') + ' (' + o.n + ' عملية)').join('، ');
        sent = await push(to, 'انكفّ مشرف تلقائياً', who + ' سوّى حذف أو حظر هواي خلال 10 دقايق. راجع سلة المحذوفات باللوحة، ورجّعه من «المشرفون» إذا ماكو مشكلة.', 'modoff-' + Math.floor(now / 600000)).catch(() => false);
    }
    return { off, limit, sent };
}
