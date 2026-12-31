// Monthly friends' study duels. Only the Worker creates team rooms and
// computes scores, membership and awards.
const MIN = 60000, DAY = 1440 * MIN, BAGHDAD = 180 * MIN;
const LIMIT = 20, PRIZE = 2000;
// Only pre-upgrade invites start with D. Keep their seat and scheduled
// settlement intact. New T rooms use a separate, private collection, never
// the live quiz collection. Resolve by prefix, without a second DB lookup.
const roomPath = id => (id.startsWith('T') ? 'teamDuelRooms/' : 'duelRooms/') + id;
const queue = r => 'duelDue/' + r.end + '_' + r.id;
const validId = s => typeof s === 'string' && /^[DT][A-F0-9]{8}$/.test(s);
const validUser = s => typeof s === 'string' && /^[a-zA-Z0-9_-]{1,128}$/.test(s) && !Object.hasOwn(Object.prototype, s);
const err = why => ({ error: why });
const sideOK = n => n === 0 || n === 1;
const seats = (r, side) => Object.values(r.members).filter(m => m.side === side).length;
const label = s => typeof s === 'string' ? s.replace(/[\p{Cc}\p{Cf}]/gu, '').trim().replace(/\s+/g, ' ') : '';
const randomId = () => 'T' + crypto.randomUUID().slice(0, 8).toUpperCase();

export function monthEnd(start) {
    const d = new Date(start + BAGHDAD);
    const last = new Date(Date.UTC(d.getUTCFullYear(), d.getUTCMonth() + 2, 0)).getUTCDate();
    d.setUTCMonth(d.getUTCMonth() + 1, Math.min(d.getUTCDate(), last));
    return d.getTime() - BAGHDAD;
}

// StudyLog records the focus duration, not the duration of any pauses.
// Intersect each completed focus span with the match, then merge overlaps.
export function minutes(log, from, through) {
    const spans = [];
    for (const row of Object.values(log || {})) {
        if (!row) continue;
        const { s, e, m } = row;
        if (![s, e, m].every(Number.isSafeInteger) || m < 1 || m > 720 ||
            e > through || e - s < m * MIN || e - s > DAY || e <= from) continue;
        spans.push([Math.max(from, e - m * MIN), e]);
    }
    let last = from, total = 0;
    for (const [s, e] of spans.sort((a, b) => a[0] - b[0])) {
        total += Math.max(0, e - Math.max(s, last));
        last = Math.max(last, e);
    }
    return Math.floor(total / MIN);
}

export function outcome(members) {
    const sums = [0, 0], counts = [0, 0];
    for (const { side, minutes } of Object.values(members)) {
        sums[side] += minutes;
        counts[side]++;
    }
    // Compare the exact fractions, not the rounded times on the screen.
    const diff = sums[0] * counts[1] - sums[1] * counts[0];
    return diff > 0 ? 0 : diff < 0 ? 1 : -1;
}

async function readScores(db, r, until) {
    const ids = Object.keys(r.members);
    const query = '&orderBy=%22e%22&startAt=' + r.start + '&endAt=' + until;
    // Bounded parallel reads; don't reveal the lessons or raw times to other users.
    for (let i = 0; i < ids.length; i += 5) {
        await Promise.all(ids.slice(i, i + 5).map(async uid => {
            const log = await db.get('studyLog/' + uid, query);
            r.members[uid].minutes = minutes(log, r.start, until);
        }));
    }
    r.asOf = until;
}

// Freeze the final standings first. A failed studyLog read never counts as zero.
// A separate pass keeps even a full room within the Worker's subrequest budget.
async function score(db, entry, now) {
    const { v: r, tag } = entry;
    if (r.phase !== 'live') return r;
    const final = now >= r.end;
    if (!final && now - r.asOf < MIN) return r;
    await readScores(db, r, Math.min(r.end, now));
    if (final) {
        r.winner = outcome(r.members);
        r.phase = 'settling';
    }
    if (await db.putIf(roomPath(r.id), r, tag)) return r;
    return db.get(roomPath(r.id));
}

async function settle(db, entry, now) {
    const { v: r, tag } = entry;
    if (r.phase !== 'settling' || (r.lease || 0) > now) return r;
    const path = roomPath(r.id);
    // A conditional lease elects one payer. A crash before the atomic patch
    // leaves the due job in place. A lost response after the patch leaves
    // phase=done, no due job and all balances already incremented.
    r.lease = now + 5 * MIN;
    if (!await db.putIf(path, r, tag)) return db.get(path);
    const changes = { [queue(r)]: null };
    const win = Object.keys(r.members).filter(u => r.members[u].side === r.winner);
    const increment = { '.sv': { increment: PRIZE } };
    for (let i = 0; i < win.length; i += 5) {
        await Promise.all(win.slice(i, i + 5).map(async u => {
            if (!await db.get('users/' + u + '/fullName')) return; // deleted account
            changes['users/' + u + '/points'] = increment;
            changes['leaderboard/' + u + '/points'] = increment;
            changes['honorGain/' + u + '/t'] = increment;   // the lifetime total (honors.js)
            changes['honorGain/' + u + '/w'] = r.end;       // and the day of the win
            r.members[u].paid = true;
        }));
    }
    const locked = await db.get(path);
    if (locked?.phase !== 'settling' || locked.lease !== r.lease) return locked;
    delete r.lease;
    r.phase = 'done';
    changes[path] = r;
    await db.update(changes);
    return r;
}

// The existing Worker scheduler also finishes matches when EVERYONE is offline.
export async function dueDuels(db, now) {
    if (!db.ok) return;
    const due = await db.get('duelDue', '&orderBy=%22%24key%22&endAt=%22' + now + '~%22&limitToFirst=5');
    let budget = 44;
    for (const key of Object.keys(due || {}).sort()) {
        const id = key.split('_')[1];
        if (!validId(id)) continue;
        const entry = await db.getE(roomPath(id)), r = entry.v;
        if (!r || queue(r) !== 'duelDue/' + key || r.phase === 'done') {
            await db.del('duelDue/' + key);
            continue;
        }
        if (now < r.end || (r.lease || 0) > now) continue;
        const cost = r.phase === 'live' ? Object.keys(r.members).length + 2 : 4 + (r.winner < 0 ? 0 : seats(r, r.winner));
        if (cost > budget) break;
        budget -= cost;
        if (r.phase === 'live') await score(db, entry, now);
        else await settle(db, entry, now);
        if (budget < 5) break;
    }
}

function view(r, uid, now) {
    const mine = r.members[uid];
    const players = mine ? Object.entries(r.members).map(([u, p]) =>
        ({ name: p.name, side: p.side, minutes: p.minutes, me: u === uid })) : [];
    return {
        now, room: {
            id: r.id, names: r.names, phase: r.phase, host: r.host === uid,
            side: mine?.side ?? -1, counts: [seats(r, 0), seats(r, 1)], players,
            start: r.start || 0, end: r.end || 0, asOf: r.asOf || 0,
            winner: r.winner ?? -1, reward: mine?.paid ? PRIZE : 0,
        },
    };
}
const open = (r, now) => r && r.phase === 'open' && now < r.created + 7 * DAY;
const current = (r, uid, now) => r?.members?.[uid] && (open(r, now) || ['live', 'settling', 'done'].includes(r.phase));

// One seat per student. Reserve first, then commit roster & counts with one
// room ETag. A failed join releases only its own reservation.
async function reserve(db, uid, id, now) {
    const path = 'duelSeats/' + uid;
    const { v, tag } = await db.getE(path);
    if (v) {
        const old = await db.get(roomPath(v.id));
        if (current(old, uid, now) && old.phase !== 'done') return false;
        if (!old?.members?.[uid] && v.at > now - MIN && (!old || open(old, now))) return false;
    }
    return db.putIf(path, { id, at: now }, tag);
}

async function release(db, uid, id) {
    const path = 'duelSeats/' + uid;
    const { v, tag } = await db.getE(path);
    if (v?.id === id) await db.putIf(path, null, tag);
}

async function home(db, uid, now) {
    const inbox = await db.get('duelInbox/' + uid, '&orderBy=%22%24key%22&limitToLast=20');
    const invites = Object.values(inbox || {}).filter(i => i.expires > now).sort((a, b) => b.at - a.at);
    return { now, room: null, invites };
}

async function blocked(db, a, b) {
    const bans = await Promise.all([db.get('blockedUsers/' + a + '/' + b), db.get('blockedUsers/' + b + '/' + a)]);
    return bans.some(Boolean);
}

export async function teamDuel(db, uid, body, now, newId = randomId) {
    if (!validUser(uid)) return err('signin');
    const ban = await db.get('bannedUsers/' + uid);
    if (ban && (!ban.until || ban.until > now)) return err('banned');
    const { act, side } = body;
    if (act === 'state') {
        const seat = await db.get('duelSeats/' + uid);
        if (!seat) return home(db, uid, now);
        const entry = await db.getE(roomPath(seat.id));
        let r = entry.v;
        if (!current(r, uid, now)) return home(db, uid, now);
        if (r.phase === 'live') r = await score(db, entry, now);
        else if (r.phase === 'settling') r = await settle(db, entry, now);
        return view(r, uid, now);
    }

    const id = act === 'create' ? newId() : body.id;
    if (!validId(id)) return err('code');
    const path = roomPath(id);
    if (act === 'dismiss') {
        await db.del('duelInbox/' + uid + '/' + id);
        return home(db, uid, now);
    }
    let { v: r, tag } = await db.getE(path);
    if (act === 'create') {
        if (r) return err('retry');
        const names = [label(body.green), label(body.red)];
        if (names.some(n => !n || [...n].length > 18) || names[0] === names[1]) return err('names');
        r = { id, phase: 'open', host: uid, names, created: now, members: {} };
    } else if (!r) return err('code');
    const member = r.members[uid];
    if (act === 'leave' && member && r.phase === 'done') {
        await release(db, uid, id);
        return home(db, uid, now);
    }
    if (!open(r, now)) return err('closed');
    if (!member && act !== 'create' && await blocked(db, uid, r.host)) return err('closed');
    if (act === 'preview') return view(r, uid, now);
    if (act === 'invite') {
        const to = body.to;
        if (!member || !validUser(to) || to === uid || r.members[to]) return err('friend');
        if (!await db.get('friends/' + to + '/' + uid) || !await db.get('friends/' + uid + '/' + to) ||
            await blocked(db, uid, to)) return err('friend');
        await db.put('duelInbox/' + to + '/' + id, {
            id, from: member.name, names: r.names, at: now, expires: r.created + 7 * DAY,
        });
        return view(r, uid, now);
    }
    if (act === 'start') {
        if (r.host !== uid) return err('host');
        if (!seats(r, 0) || !seats(r, 1)) return err('empty');
        r.phase = 'live';
        r.start = r.asOf = now;
        r.end = monthEnd(now);
        // Register before starting, so a crash can never strand a live duel.
        // The scheduler discards superseded entries after a lost ETag race.
        await db.put(queue(r), true);
    } else if (act === 'leave') {
        if (!member) return err('member');
        if (r.host === uid) r.phase = 'cancelled';
        else delete r.members[uid];
    } else if (act === 'create' || act === 'join') {
        if (!sideOK(side)) return err('side');
        if (member?.side === side) return view(r, uid, now);
        if (seats(r, side) >= LIMIT) return err('full');
        if (member) member.side = side;
        else {
            const name = label(await db.get('pub/' + uid + '/n')) || label(await db.get('users/' + uid + '/fullName'));
            if (!name) return err('signin');
            if (!await reserve(db, uid, id, now)) return err('busy');
            r.members[uid] = { side, name: [...name].slice(0, 42).join(''), minutes: 0 };
        }
    } else return err('action');
    if (!await db.putIf(path, r, tag)) {
        if (!member && (act === 'create' || act === 'join')) await release(db, uid, id);
        return err('retry');
    }
    if (act === 'leave') {
        await release(db, uid, id);
        return home(db, uid, now);
    }
    if (act === 'join' && !member) await db.del('duelInbox/' + uid + '/' + id);
    return view(r, uid, now);
}
