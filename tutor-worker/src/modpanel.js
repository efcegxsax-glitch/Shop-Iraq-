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
