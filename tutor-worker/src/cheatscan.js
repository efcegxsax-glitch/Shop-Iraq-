// مراقبة الغش by itself: twice an hour, look at who is studying now (the ones not looked at for longest first), score their last days
// (fair.js) and tell the admin's phone about a high score or a new objection. It punishes nobody: that is the admin's, in the panel.
// Reads are few on purpose: a run may make 50 requests at most, and little work.
import { fairScore, fairCaps } from './fair.js';
export const ALERT_AT = 50, PER_RUN = 13;
const DAY = 86400000;

// -> { n, alerts: [{ uid, s, why, name }], appeals }. deps: { now, push(uids, title, text, key) }
export async function cheatScan(db, { now, push }) {
    const watch = (await db.get('cheatWatch')) || {}, cfg = watch.cfg || {}, scan = watch.scan || {}, okd = watch.ok || {}, told = watch.told || {};
    const upd = {};
    for (const [k, v] of Object.entries(fairCaps(now))) upd['lbCap/' + k] = v;
    // also who added ranking minutes in the last 40 minutes (leaderboard/{uid}/wt), timer or not: the website's plain timer
    // isn't in focusLive, and a script writing minutes by itself wouldn't be either
    const [live, tam, open, wrote] = await Promise.all([db.get('focusLive'), db.get('tamper', `&orderBy="at"&startAt=${now - 7 * DAY}`), db.get('appeals', '&orderBy="st"&equalTo="new"'),
        db.get('leaderboard', `&orderBy="wt"&startAt=${now - 40 * 60000}`).catch(() => null)]);
    const tamper = Object.values(tam || {}).filter((r) => r && typeof r.u === 'string'), hot = new Set(tamper.filter((r) => r.at > (watch.last && watch.last.at || 0)).map((r) => r.u));
    const ids = [...new Set([...hot, ...Object.keys(live || {}).filter((u) => (live[u] || {}).until > now), ...Object.keys(wrote || {})])].filter((u) => /^[A-Za-z0-9_-]{1,128}$/.test(u))
        .sort((a, b) => (hot.has(b) - hot.has(a)) || (scan[a] || 0) - (scan[b] || 0)).slice(0, PER_RUN);
    const alerts = [];
    await Promise.all(ids.map(async (uid) => {
        try {
            const since = Math.max(now - 7 * DAY, Number((okd[uid] || {}).at) || 0);
            const [log, devs] = await Promise.all([db.get('studyLog/' + uid, `&orderBy="e"&startAt=${since}`), db.get('users/' + uid + '/dev')]);
            const r = fairScore({ log, devs, tamper: tamper.filter((x) => x.u === uid), since, now });
            upd['cheatScore/' + uid] = r.s ? { s: r.s, at: now, why: r.why.slice(0, 6) } : null;
            upd['cheatWatch/scan/' + uid] = now;
            const t = told[uid] || {};
            if (r.s >= ALERT_AT && !(t.at > now - 7 * DAY && r.s < (t.s || 0) + 10)) alerts.push({ uid, ...r });
        } catch (e) { upd['cheatWatch/bad'] = { at: now, m: String((e && e.message) || e).slice(0, 80) }; }
    }));
    for (const u of Object.keys(scan)) if (scan[u] < now - 14 * DAY) upd['cheatWatch/scan/' + u] = null;
    for (const u of Object.keys(told)) if ((told[u] || {}).at < now - 14 * DAY) upd['cheatWatch/told/' + u] = null;
    const fresh = Object.values(open || {}).filter((a) => a && a.at > (Number(watch.appealAt) || 0)), to = Object.keys(cfg.to || {}).slice(0, 5);
    alerts.sort((a, b) => b.s - a.s);
    let sent = '';
    if (cfg.on !== false && to.length && (alerts.length || fresh.length)) {
        const parts = [];
        if (alerts.length) {
            const n = await Promise.all(alerts.slice(0, 2).map((a) => db.get('leaderboard/' + a.uid + '/name').catch(() => null)));
            parts.push(alerts.length === 1 ? `${n[0] || 'طالب'}: درجة الشك ${alerts[0].s} من 100. ${alerts[0].why[0]}` : `${alerts.length} طلاب مشكوك بيهم، أعلاهم ${n[0] || 'طالب'} (${alerts[0].s} من 100)`);
        }
        if (fresh.length) parts.push(fresh.length === 1 ? 'وصل اعتراض جديد' : `وصلت ${fresh.length} اعتراضات جديدة`);
        sent = (await push(to, alerts.length ? 'مراقبة الغش: راجع هذا الطالب' : 'اعتراض من طالب', parts.join('. '), 'cheat-' + Math.floor(now / 600000))) ? 'ok' : 'fail';
        // not sent: tried again on the next round
        if (sent === 'ok') { for (const a of alerts) upd['cheatWatch/told/' + a.uid] = { at: now, s: a.s }; if (fresh.length) upd['cheatWatch/appealAt'] = Math.max(...fresh.map((a) => a.at)); }
    }
    upd['cheatWatch/last'] = { at: now, n: ids.length, a: alerts.length, p: sent };
    await db.update(upd);
    return { n: ids.length, alerts, appeals: fresh.length, sent };
}
