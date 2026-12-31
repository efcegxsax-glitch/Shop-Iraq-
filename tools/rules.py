#!/usr/bin/env python3
"""Writes database.rules.json (Firebase Realtime Database security rules).

    python3 tools/rules.py

The rules are kept here, in Python, because the expressions are long and repeat. Run this,
commit both files, and once merged to main .github/workflows/db-rules.yml tests the JSON on the
emulator (tools/rules-test.mjs) and publishes it to Firebase by itself; nothing is pasted by hand.

Who can do what:
- The admin panel's account (ADMIN_EMAIL) and admins/{uid} = true: full read and write.
- Everyone (even before signing in): the public content (news, polls, forest, ...), a few
  counters that only go up by one, error reports, device pings.
- A signed-in student: their own records, plus the shared ones under conditions (chats only
  between the two people, friend requests only from the sender, ...).
- Points and balance can't be raised freely (see POINTS and BALANCE below); spending is fine.
"""
import json, os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# the admin panel's own account (admin.html signs in to it with the panel password), plus
# anyone listed in admins/{uid}
ADMIN_EMAIL = 'panel.admin@iraqi-student-platform.app'
ADMIN = f"(auth != null && (auth.token.email === '{ADMIN_EMAIL}' || root.child('admins/' + auth.uid).val() === true))"
SIGNED = "auth != null"
OWNER = "(auth != null && auth.uid == $uid)"
NEW = "newData.parent().parent().parent()"  # the database root after the write, from users/$uid/x


def ors(*parts):
    return '(' + ' || '.join(parts) + ')'


def ands(*parts):
    return '(' + ' && '.join(parts) + ')'


def FIRST_PHOTO(n):
    # what a new account may start with: the letters picture the app makes, or the picture of the Google account it came with
    return f"({n}.isString() && {n}.val().length <= 900 && {n}.val().matches(/^https:\\/\\/(ui-avatars[.]com\\/api\\/[?]name=|lh[0-9][.]googleusercontent[.]com\\/)/))"


def NO_BLOCK(a, b):
    """Neither of the two students blocks the other."""
    return f"!root.child('blockedUsers/' + {a} + '/' + {b}).exists() && !root.child('blockedUsers/' + {b} + '/' + {a}).exists()"


def s_max(path, n):
    """newData is a string no longer than n."""
    return f"{path}.isString() && {path}.val().length <= {n}"


def counter(step_max=1):
    """A number that only goes up, by at most step_max per write."""
    return ors(ADMIN, f"newData.isNumber() && newData.val() >= (data.exists() ? data.val() : 0) && newData.val() <= (data.exists() ? data.val() : 0) + {step_max}")


# ---------- متجر الجوائز (study points) ----------
RW_N, RW_O = "newData.child", "data.child"
RW_DAY = ands("newData.child('d').isNumber()", "newData.child('d').val() * 86400000 <= now + 10800000", "now + 10800000 < (newData.child('d').val() + 1) * 86400000")
RW_START = ands("!data.exists()", "newData.child('m').val() == 0", "newData.child('s').val() == 0", "newData.child('dm').val() == 0",
                "newData.child('t').val() == now", "!newData.child('o').exists()", RW_DAY)
RW_EARN = ands("data.exists()", "newData.child('s').val() == data.child('s').val()", "newData.child('o').val() == data.child('o').val()",
               "newData.child('t').val() == now", "newData.child('m').val() > data.child('m').val()",
               "newData.child('m').val() - data.child('m').val() <= (now - data.child('t').val() + 15000) / 60000", RW_DAY,
               ors(ands("newData.child('d').val() == data.child('d').val()", "newData.child('dm').val() == data.child('dm').val() + newData.child('m').val() - data.child('m').val()"),
                   ands("newData.child('d').val() != data.child('d').val()", "newData.child('dm').val() == newData.child('m').val() - data.child('m').val()")),
               "newData.child('dm').val() <= 600")
RW_SPEND = ands("data.exists()", "newData.child('m').val() == data.child('m').val()", "newData.child('t').val() == data.child('t').val()",
                "newData.child('d').val() == data.child('d').val()", "newData.child('dm').val() == data.child('dm').val()",
                "newData.child('s').val() > data.child('s').val()", "newData.child('s').val() <= newData.child('m').val()",
                "newData.child('o').isString()", "newData.child('o').val() != data.child('o').val()",
                "newData.parent().parent().child('rwOrders/' + $uid + '/' + newData.child('o').val() + '/c').val() == newData.child('s').val() - data.child('s').val()",
                "!root.child('rwOrders/' + $uid + '/' + newData.child('o').val()).exists()")

# ---------- points ----------
# users/{uid}/points may: start at 0, go down, go up by at most 200 when users/{uid}/pAt moves on
# by at least 20 seconds (and pAt can't be set in the future or moved back), or go up by an
# auction refund claimed in the same write (users/{uid}/pc names it, and it is marked claimed).
PC = "newData.parent().child('pc').val()"
POINTS_CLAIM = ands(
    "newData.parent().child('pc').isString()",
    PC + ".matches(/^auctionBids\\/[A-Za-z0-9_-]+\\/refunds\\/[A-Za-z0-9_-]+\\/[0-9]+$/)",
    PC + ".contains('/refunds/' + $uid + '/')",
    f"root.child({PC}).exists()",
    f"root.child({PC} + '/c').val() != true",
    f"{NEW}.child({PC} + '/c').val() == true",
    f"newData.val() - (data.exists() ? data.val() : 0) <= root.child({PC} + '/amount').val()",
)
# a points code made in the panel: the student marks it used (usedBy = themselves) and raises their points by at most its value,
# in the same write (users/{uid}/pc names it); a used code pays nothing again
PCODE = "newData.parent().child('pc').val()"
POINTS_CODE = ands(
    "data.exists()", "newData.parent().child('pc').isString()",
    PCODE + ".matches(/^pointCodes\\/[A-Z0-9-]{4,24}$/)",
    f"root.child({PCODE}).exists()",
    f"root.child({PCODE} + '/used').val() != true",
    f"{NEW}.child({PCODE} + '/used').val() == true",
    f"{NEW}.child({PCODE} + '/usedBy').val() == $uid",
    f"newData.val() - data.val() <= root.child({PCODE} + '/points').val()",
)
# a weekly prize made in the panel (prizeClaims/{uid}/{week} = { pts, rank, c }): the winner marks it claimed and raises their points by at most
# its value in the same write (users/{uid}/pc names it); a claimed prize pays nothing again
PRZ = "newData.parent().child('pc').val()"
POINTS_PRIZE = ands(
    "data.exists()", "newData.parent().child('pc').isString()",
    PRZ + ".matches(/^prizeClaims\\/[A-Za-z0-9]+\\/[0-9]{4}-[0-9]{2}-[0-9]{2}$/)",
    PRZ + ".contains('/' + $uid + '/')",
    f"root.child({PRZ}).exists()",
    f"root.child({PRZ} + '/c').val() != true",
    f"{NEW}.child({PRZ} + '/c').val() == true",
    f"newData.val() - data.val() <= root.child({PRZ} + '/pts').val()",
)
# the lucky wheel (عجلة الحظ): the Worker draws the day's prize into wheelSpin/{uid}/{day} = { r, pts, at }; the student marks it
# claimed and raises their points by at most its value in the same write (users/{uid}/pc names it); a claimed spin pays nothing again
WHL = "newData.parent().child('pc').val()"
POINTS_WHEEL = ands(
    "data.exists()", "newData.parent().child('pc').isString()",
    WHL + ".matches(/^wheelSpin\\/[A-Za-z0-9]+\\/[0-9]{4}-[0-9]{2}-[0-9]{2}$/)",
    WHL + ".contains('/' + $uid + '/')",
    f"root.child({WHL}).exists()",
    f"root.child({WHL} + '/c').val() != true",
    f"{NEW}.child({WHL} + '/c').val() == true",
    f"newData.val() - data.val() <= root.child({WHL} + '/pts').val()",
)
# الهدية اليومية: the Worker draws the gift into giftDraw/{uid}/{day} = { pts, s, at }; the student marks it claimed and raises
# their points by at most its value in the same write (users/{uid}/pc names it); a claimed gift pays nothing again
GFT = "newData.parent().child('pc').val()"
POINTS_GIFT = ands(
    "data.exists()", "newData.parent().child('pc').isString()",
    GFT + ".matches(/^giftDraw\\/[A-Za-z0-9]+\\/[0-9]{4}-[0-9]{2}-[0-9]{2}$/)",
    GFT + ".contains('/' + $uid + '/')",
    f"root.child({GFT}).exists()",
    f"root.child({GFT} + '/c').val() != true",
    f"{NEW}.child({GFT} + '/c').val() == true",
    f"newData.val() - data.val() <= root.child({GFT} + '/pts').val()",
)
# خزنة Premium: the Worker writes what an open gave into vaultOpen/{uid}/{id} = { p, n, k, pts, at, ... }; for a points prize the student
# marks it claimed and raises their points by at most its pts in the same write (users/{uid}/pc names it); a claimed one pays nothing again
VLT = "newData.parent().child('pc').val()"
POINTS_VAULT = ands(
    "data.exists()", "newData.parent().child('pc').isString()",
    VLT + ".matches(/^vaultOpen\\/[A-Za-z0-9]+\\/[a-z0-9]{6,20}$/)",
    VLT + ".contains('/' + $uid + '/')",
    f"root.child({VLT}).exists()",
    f"root.child({VLT} + '/k').val() == 'pts'",
    f"root.child({VLT} + '/c').val() != true",
    f"{NEW}.child({VLT} + '/c').val() == true",
    f"newData.val() - data.val() <= root.child({VLT} + '/pts').val()",
)
# study minutes (rw/{uid}: m earned, s spent) left over from when prizes were paid in minutes: returned once as points,
# 1 minute = 1 point, in the same write that sets users/{uid}/rwc = true; no more than m - s, and never twice
RWL = "(root.child('rw/' + $uid + '/m').val() - (root.child('rw/' + $uid + '/s').isNumber() ? root.child('rw/' + $uid + '/s').val() : 0))"
POINTS_RW = ands(
    "root.child('users/' + $uid + '/rwc').val() != true",
    f"{NEW}.child('users/' + $uid + '/rwc').val() == true",
    "root.child('rw/' + $uid + '/m').isNumber()",
    f"newData.val() - (data.exists() ? data.val() : 0) <= {RWL}",
)
# Premium: premium/{uid} = { at, until? }. Active while until is in the future, or for good when the panel gave it without an end date.
def PREM_ON(u):
    return f"(root.child('premium/' + {u} + '/until').isNumber() ? root.child('premium/' + {u} + '/until').val() > now : root.child('premium/' + {u} + '/at').isNumber())"
# Points earned the ordinary way (not prizes, codes or refunds: those have their own checks) count in a 24-hour
# window: users/{uid}/pw = when the window began (server time), pn = points earned in it. At most P_DAY_MAX in a window
# (3x with premium), so a script can't pile up points however long it runs.
P_DAY_MAX = 1500
# Until OLD_APPS_UNTIL (3 Jan 2027, midnight Baghdad) the apps from before 1.0.80, which don't write pw/pn or the ranking
# stamp wt, still get their points and minutes under the old limits, so students have a week to update.
OLD_APPS_UNTIL = 1798923600000
OLD_APP = f"now < {OLD_APPS_UNTIL}"
P_DAY = ands(
    ors(ands("data.parent().child('pw').isNumber()", "now - data.parent().child('pw').val() < 86400000",
             "newData.parent().child('pw').val() == data.parent().child('pw').val()",
             "newData.parent().child('pn').val() == (data.parent().child('pn').isNumber() ? data.parent().child('pn').val() : 0) + (newData.val() - data.val())"),
        ands("(!data.parent().child('pw').isNumber() || now - data.parent().child('pw').val() >= 86400000)",
             "newData.parent().child('pw').val() == now",
             "newData.parent().child('pn').val() == newData.val() - data.val()")),
    "newData.parent().child('pn').val() <= (" + PREM_ON('$uid') + f" ? {3 * P_DAY_MAX} : {P_DAY_MAX})")
# pw only starts a new window (a day after the last); pn only grows inside a window
# and it moves only together with the points, by the same amount: the lifetime total (tutor-worker/src/honors.js) is read from it
PN_STEP = "(newData.parent().child('points').val() - (data.parent().child('points').isNumber() ? data.parent().child('points').val() : 0))"
PW = ors(ADMIN, ands("newData.isNumber()", ors("newData.val() == data.val()",
                     ands("newData.val() == now", "(!data.exists() || now - data.val() >= 86400000)",
                          ors("newData.parent().child('pn').val() == 0", ands(PN_STEP + " > 0", "newData.parent().child('pn').val() == " + PN_STEP))))))
PN = ors(ADMIN, ands("newData.isNumber()", "newData.val() >= 0",
                     ors("newData.val() == 0 && newData.parent().child('pw').val() == now",
                         "data.exists() && newData.val() == data.val() && newData.parent().child('pw').val() == data.parent().child('pw').val()",
                         ands(PN_STEP + " > 0", "newData.val() == " + PN_STEP + " + (newData.parent().child('pw').val() == data.parent().child('pw').val() && data.exists() ? data.val() : 0)")),
                     "(newData.parent().child('pw').val() == data.parent().child('pw').val() && newData.val() >= (data.exists() ? data.val() : 0)) || newData.parent().child('pw').val() == now"))
POINTS = ands(
    "newData.isNumber()", "newData.val() >= 0", "newData.val() <= 1000000000",
    ors(
        ADMIN,
        "!data.exists() && newData.val() <= 200",
        "data.exists() && newData.val() <= data.val()",
        ands("data.exists()", "newData.val() - data.val() <= (" + PREM_ON('$uid') + " ? 600 : 200)",
             "newData.parent().child('pAt').isNumber()",
             "newData.parent().child('pAt').val() >= (data.parent().child('pAt').exists() ? data.parent().child('pAt').val() + 20000 : 0)",
             ors(P_DAY, ands(OLD_APP, "newData.parent().child('pn').val() == data.parent().child('pn').val()",
                             "newData.parent().child('pw').val() == data.parent().child('pw').val()"))),
        POINTS_CLAIM,
        POINTS_CODE,
        POINTS_PRIZE,
        POINTS_WHEEL,
        POINTS_GIFT,
        POINTS_VAULT,
        POINTS_RW,
    ),
)
PAT = ors(ADMIN, "newData.isNumber() && newData.val() <= now + 10000 && (!data.exists() || newData.val() >= data.val())")

# ---------- balance ----------
# users/{uid}/balance may: start at 0, go down, or go up by
# - a top-up code marked used by this account in the same write (bt names the code),
# - an incoming transfer marked claimed in the same write (bi names it),
# - points paid in the same write (shop/rate points = 1 IQD, default 10; 1325 IQD = $1; ps names the spend).
BT = "newData.parent().child('bt').val()"
BI = "newData.parent().child('bi').val()"
BAL_TOPUP = ands(
    "data.exists()", "newData.parent().child('bt').isString()",
    f"root.child('topupCodes/' + {BT}).exists()",
    f"root.child('topupCodes/' + {BT} + '/used').val() != true",
    f"{NEW}.child('topupCodes/' + {BT} + '/used').val() == true",
    f"{NEW}.child('topupCodes/' + {BT} + '/usedBy').val() == $uid",
    f"newData.val() - data.val() <= root.child('topupCodes/' + {BT} + '/value').val() / 1325 + 0.01",
)
BAL_IN = ands(
    "data.exists()", "newData.parent().child('bi').isString()",
    f"root.child('incoming/' + $uid + '/' + {BI} + '/claimed').val() == false",
    f"{NEW}.child('incoming/' + $uid + '/' + {BI} + '/claimed').val() == true",
    f"newData.val() - data.val() <= root.child('incoming/' + $uid + '/' + {BI} + '/amount').val() + 0.001",
)
# points per dinar: the admin sets shop/rate (default 10, so 10,000 points = 1,000 IQD)
PTS_RATE = "(root.child('shop/rate').isNumber() ? root.child('shop/rate').val() : 10)"
P_OLD, P_NEW = "data.parent().child('points').val()", "newData.parent().child('points').val()"
BAL_REDEEM = ands(
    "data.exists()", "data.parent().child('points').isNumber()", "newData.parent().child('points').isNumber()",
    "newData.parent().child('ps').isString()", "newData.parent().child('ps').val().beginsWith('r:')",
    "newData.parent().child('ps').val() != data.parent().child('ps').val()",
    f"{P_OLD} - {P_NEW} >= 1000",
    f"(newData.val() - data.val()) * 1325 * {PTS_RATE} <= ({P_OLD} - {P_NEW}) * 1.02",
)
# the wallet can be made a paid feature: when gemShop/cfg/wallet is a number above 0, money can only come IN once the student has activated it
# (users/{uid}/wa, bought with diamonds) or already has a balance (so nobody loses what he has); with no price set the wallet is free as before
WALLET_OK = ("(!(root.child('gemShop/cfg/wallet').isNumber() && root.child('gemShop/cfg/wallet').val() > 0) || newData.parent().child('wa').isNumber()"
             " || (data.exists() && data.val() > 0))")
BALANCE = ands(
    "newData.isNumber()", "newData.val() >= 0", "newData.val() <= 100000",
    ors(ADMIN, "!data.exists() && newData.val() == 0", "data.exists() && newData.val() <= data.val()", ands(WALLET_OK, ors(BAL_TOPUP, BAL_IN, BAL_REDEEM))),
)

# ---------- diamonds (users/{uid}/gems) ----------
# A student's diamonds start at 0 and may: go down (spending), go up by a diamond code made in the panel (gc names it, marked used by this
# student in the same write). Points can never be turned into diamonds.
G_OLD0 = "(data.exists() ? data.val() : 0)"
GCODE = "newData.parent().child('gc').val()"
GEM_CODE = ands(
    "newData.parent().child('gc').isString()",
    GCODE + ".matches(/^gemCodes\\/[A-Z0-9-]{4,24}$/)",
    f"root.child({GCODE}).exists()",
    f"root.child({GCODE} + '/used').val() != true",
    f"{NEW}.child({GCODE} + '/used').val() == true",
    f"{NEW}.child({GCODE} + '/usedBy').val() == $uid",
    f"newData.val() - {G_OLD0} <= root.child({GCODE} + '/gems').val()",
)
GEMS = ands(
    "newData.isNumber()", "newData.val() >= 0", "newData.val() <= 1000000",
    ors(ADMIN, "!data.exists() && newData.val() == 0", "data.exists() && newData.val() <= data.val()", GEM_CODE),
)
# what a purchase paid, seen from a node two levels under the root (verified/{uid}, numIndex/{n}): my diamonds before minus after, in the same write
G_PAID = "(root.child('users/' + auth.uid + '/gems').isNumber() ? root.child('users/' + auth.uid + '/gems').val() : 0) - newData.parent().parent().child('users/' + auth.uid + '/gems').val()"

# the price of a special ID by its length (gemShop/cfg/idp/{3..8}); a rules expression cannot build a path from a number, so a chain
IDP = "(" + " : ".join(f"($n.length == {n} ? root.child('gemShop/cfg/idp/{n}').val()" for n in range(3, 9)) + " : 1000000" + ")" * 6 + ")"

# points paid by the writer in this write, seen from a node two levels under the root
def paid(amount_expr, spend_expr, up=2):
    new_root = '.'.join(['newData'] + ['parent()'] * up)
    return ands(
        f"root.child('users/' + auth.uid + '/points').isNumber()",
        f"{new_root}.child('users/' + auth.uid + '/points').val() <= root.child('users/' + auth.uid + '/points').val() - ({amount_expr})",
        f"{new_root}.child('users/' + auth.uid + '/ps').val() == {spend_expr}",
        f"root.child('users/' + auth.uid + '/ps').val() != {spend_expr}",
    )


def own_write(extra=None):
    return {".write": ors(OWNER, ADMIN)} if extra is None else {".write": ors(ands(OWNER, extra), ADMIN)}


public_admin = {".read": True, ".write": ADMIN}
# one of the two people in a chat (chat ids are the two uids, sorted, joined by _)
CHAT_MEMBER = "(auth != null && ($chat.beginsWith(auth.uid + '_') || $chat.endsWith('_' + auth.uid)))"
CHAT_OTHER = "$chat.replace(auth.uid, '').replace('_', '')"
_CL_ME = "root.child('privateChats/' + $chat + '/cleared/' + auth.uid).val()"
_CL_OT = "root.child('privateChats/' + $chat + '/cleared/' + " + CHAT_OTHER + ").val()"
CLEARED_BOTH = "(" + _CL_ME + " != null && " + _CL_OT + " != null && data.child('createdAt').isNumber() && data.child('createdAt').val() <= " + _CL_ME + " && data.child('createdAt').val() <= " + _CL_OT + ")"

# the 19 governorates, as a rules regular expression
GOV_RE = "/^(بغداد|البصرة|نينوى|أربيل|السليمانية|دهوك|حلبجة|كركوك|الأنبار|صلاح الدين|ديالى|بابل|كربلاء|النجف|واسط|القادسية|ذي قار|ميسان|المثنى)$/"

# فضفضة: words refused even from a tampered app (the app's own filter is much wider)
VENT_BAD = "/.*(شرموط|قحب|منيوك|منيوج|كسمك|كس امك|كسختك|طيزك|طيزه|سكس|نيكني|نياك|xnxx|porn|fuck|pussy|sharmoot|sharmout).*/i"
VENT_OK_USER = "root.child('ventBan/' + auth.uid).val() != true"

# study minutes in the ranking: at most 14 hours for each day that has passed of the week or month (and one day more). lbCap/{key} is
# when it began (ms), kept by the Worker and the panel for the weeks to come; a key that isn't there has no such limit.
# ...and tied to the clock: a write that adds minutes stamps leaderboard/{uid}/wt with the server time, and may add at most
# the minutes that really passed since the last stamp (no rounding up: a write every second gains nothing). With no stamp yet, at most LB_FIRST minutes.
LB_FIRST = 180
LB_CLOCK = ("(newData.val() <= (data.exists() ? data.val() : 0) || " + OLD_APP + " && newData.parent().parent().child('wt').val() == data.parent().parent().child('wt').val() || (newData.parent().parent().child('wt').val() == now && "
            "newData.val() - (data.exists() ? data.val() : 0) <= (data.parent().parent().child('wt').isNumber() ? "
            f"(now - data.parent().parent().child('wt').val()) / 60000 : {LB_FIRST})))")
LB_CAP = "(!root.child('lbCap/' + $k).isNumber() || (data.exists() && newData.val() <= data.val()) || newData.val() <= 840 + (now - root.child('lbCap/' + $k).val()) / 86400000 * 840)"

# a study place (spots/{id} and spotsPending/{id})
SPOT_OK = "(" + " && ".join([
    "newData.hasChildren(['n', 't', 'g', 'lat', 'lng', 'by', 'at'])",
    "newData.child('lat').isNumber()", "newData.child('lat').val() >= 29", "newData.child('lat').val() <= 37.5",
    "newData.child('lng').isNumber()", "newData.child('lng').val() >= 38.5", "newData.child('lng').val() <= 48.8",
    "newData.child('at').isNumber()",
]) + ")"
SPOT_FIELDS = {
    "n": {".validate": "newData.isString() && newData.val().length > 0 && newData.val().length <= 60"},
    "t": {".validate": "newData.isString() && newData.val().matches(/^(lib|cafe|hall|uni|other)$/)"},
    "g": {".validate": "newData.isString() && newData.val().matches(" + GOV_RE + ")"},
    "addr": {".validate": "newData.isString() && newData.val().length <= 150"},
    "price": {".validate": "newData.isString() && newData.val().length <= 40"},
    "ph": {".validate": "newData.isString() && newData.val().matches(/^[+]?[0-9]{7,15}$/)"},
    "sex": {".validate": "newData.isString() && newData.val().matches(/^(m|f|all)$/)"},
    "img": {".validate": "newData.isString() && newData.val().length <= 80000"},
    "by": {".validate": "newData.isString() && newData.val().length <= 128"},
    "h": {"o": {".validate": "newData.isString() && newData.val().matches(/^[0-2][0-9]:[0-5][0-9]$/)"},
          "c": {".validate": "newData.isString() && newData.val().matches(/^[0-2][0-9]:[0-5][0-9]$/)"},
          "a24": {".validate": "newData.isBoolean()"}, "fri": {".validate": "newData.isBoolean()"},
          "$other": {".validate": False}},
    "f": {"$k": {".validate": "newData.isBoolean() && $k.matches(/^(wifi|power|ac|coffee|free|quiet)$/)"}},
    "feat": {".validate": "newData.isBoolean()"},
}
SPOT = dict({".validate": SPOT_OK}, **SPOT_FIELDS)

# YouTube rooms, from a node under ytRooms/$rid
YR_HOST = "(auth != null && root.child('ytRooms/' + $rid + '/meta/host').val() == auth.uid)"
YR_MEMBER = "root.child('ytRooms/' + $rid + '/members/' + auth.uid).exists()"
YR_MEMBER_NEW = "newData.parent().parent().child('members/' + auth.uid).exists()"
RM_HOST = "(auth != null && root.child('rmRooms/' + $rid + '/meta/host').val() == auth.uid)"
RM_MEMBER = "root.child('rmRooms/' + $rid + '/members/' + auth.uid).exists()"
TR_HOST = "(auth != null && root.child('trains/' + $tid + '/meta/host').val() == auth.uid)"
TR_MEMBER = "root.child('trains/' + $tid + '/members/' + auth.uid).exists()"
SS_HOST = "(auth != null && root.child('shanStreets/' + $sid + '/meta/host').val() == auth.uid)"
RH_HOST = "(auth != null && root.child('roomHalls/' + $hid + '/meta/host').val() == auth.uid)"
RH_MEMBER = "(auth != null && root.child('roomHalls/' + $hid + '/members/' + auth.uid).exists())"
signed_admin = {".read": SIGNED, ".write": ADMIN}
# a moderator (mods/{uid}, set by the admin panel): switched on, and holding this one permission
def MODP(perm):
    return f"(auth != null && root.child('mods/' + auth.uid + '/on').val() === true && root.child('mods/' + auth.uid + '/p/{perm}').val() === true)"
# the moderators' voice room: the admin's room switch is on, and this moderator is on with the "room" permission
MODROOM = "(auth != null && root.child('modRoom/cfg/on').val() === true && root.child('mods/' + auth.uid + '/on').val() === true && root.child('mods/' + auth.uid + '/p/room').val() === true)"
# the room's manager (a moderator who also holds "roomAdmin"): locks the room and seats, mutes, silences and kicks others
ROOMADM = ands(MODROOM, "root.child('mods/' + auth.uid + '/p/roomAdmin').val() === true")
NOT_KICKED = "(!root.child('modRoom/kicked/' + auth.uid).exists() || now - root.child('modRoom/kicked/' + auth.uid).val() > 300000)"
NOT_SILENT = "!root.child('modRoom/silenced/' + auth.uid).exists()"
MOD_ON = "(auth != null && root.child('mods/' + auth.uid + '/on').val() === true)"
# the panel's sections a moderator can be given (they sign in to the panel with their own account; the rules check every request):
# secNews = 4 · الأخبار والإعلانات, secComm = 3 · المجتمع والدعم النفسي, secBan = 2 · البلاغات والحظر
NEWSP = MODP('secNews')
COMMP = MODP('secComm')
BANP = MODP('secBan')
# secCheat = 1 · الغش والتلاعب, secStudy = 5 · المحتوى الدراسي, secOrders = 6 · طلبات المتجر, secComms = 7 · التواصل والتحفيز
CHEATP = MODP('secCheat')
STUDYP = MODP('secStudy')
ORDP = MODP('secOrders')
COMMSP = MODP('secComms')
# a vent post's side records, removed by the community moderator together with the post itself
VENT_GONE = "(" + MODP('secComm') + " && !newData.exists() && !newData.parent().parent().child('vent/' + $pid).exists())"
# a moderator never acts on the admin or on another moderator
def NOT_STAFF(u):
    return f"(root.child('admins/' + {u}).val() !== true && !root.child('mods/' + {u}).exists())"
# a moderator's bans: modCap/{uid} = {d: the day (UTC, days since 1970), n: bans that day}; each ban moves n on by one, at most
# siteConfig/modBanCap (20 when not set) a day; the ban must carry this counter's step in the same write
MOD_BAN_CAP = "(root.child('siteConfig/modBanCap').isNumber() ? root.child('siteConfig/modBanCap').val() : 20)"
CAP_STEP = ("(newData.parent().parent().child('modCap/' + auth.uid + '/n').val() != root.child('modCap/' + auth.uid + '/n').val()"
            " || newData.parent().parent().child('modCap/' + auth.uid + '/d').val() != root.child('modCap/' + auth.uid + '/d').val())")


# ---------- الشعبية (popularity) ----------
# Every day (Baghdad time) a student has POP_DAILY free roses to give to other students; each rose
# raises the receiver's popularity (popScore/{uid}/s) by one. popGive/{giver} = {d: the day's number,
# n: roses given that day, t: who got the last one}. Each write gives exactly one rose: the giver's
# counter moves on by one and the receiver's score by one, in the same write, and n can't pass POP_DAILY.
POP_DAILY = 5
POP_R = "newData.parent().parent()"  # the database root after the write, from popGive/$uid or popScore/$uid
POP_SCORE_UP = lambda who: (f"{POP_R}.child('popScore/' + {who} + '/s').val() == "
                            f"(root.child('popScore/' + {who} + '/s').exists() ? root.child('popScore/' + {who} + '/s').val() : 0) + 1")
POP_GIVE_STEP = ors(
    ands("root.child('popGive/' + auth.uid).exists()",
         f"root.child('popGive/' + auth.uid + '/d').val() == {POP_R}.child('popGive/' + auth.uid + '/d').val()",
         f"{POP_R}.child('popGive/' + auth.uid + '/n').val() == root.child('popGive/' + auth.uid + '/n').val() + 1"),
    ands(ors("!root.child('popGive/' + auth.uid).exists()",
             f"root.child('popGive/' + auth.uid + '/d').val() != {POP_R}.child('popGive/' + auth.uid + '/d').val()"),
         f"{POP_R}.child('popGive/' + auth.uid + '/n').val() == 1"))

rules = {
    ".read": ADMIN,
    ".write": ADMIN,

    "admins": {
        ".read": SIGNED,
        "$uid": {".write": ADMIN},
    },

    # who saw the panel's full-screen videos (siteConfig/reels): each student
    # writes only their own line {n: times seen, d: watched to the end, t: now};
    # only the admin reads the counts
    "reelViews": {
        ".read": ADMIN,
        "$reel": {
            "$uid": {
                ".write": ors(ADMIN, "auth != null && auth.uid == $uid && root.child('siteConfig/reels/' + $reel + '/v').exists()"),
                ".validate": "newData.hasChildren(['n', 't'])",
                "n": {".validate": "newData.isNumber() && newData.val() >= 1 && newData.val() <= 1000 && newData.val() % 1 == 0"},
                "d": {".validate": "newData.isBoolean()"},
                "t": {".validate": "newData.val() == now"},
                "$other": {".validate": False},
            },
        },
    },

    # ----- content published from the admin panel -----
    **{k: {".read": True, ".write": ADMIN, "$id": {".write": NEWSP}} for k in ["ticker", "carousel", "holidays"]},
    # the study content moderator: handouts, exams, the exam table, item by item; the admission calculator whole
    **{k: {".read": True, ".write": ADMIN, "$id": {".write": STUDYP}} for k in ["resources", "examSchedule", "exams"]},
    "admission": {".read": True, ".write": ors(ADMIN, STUDYP)},
    # the communication moderator: motivation messages, the voice note, the forest and war bots
    **{k: {".read": True, ".write": ors(ADMIN, COMMSP)} for k in ["forestConfig", "govWarConfig", "voiceNote", "voiceNoteAudio", "motivPlans", "motivTemplates"]},
    **{k: public_admin for k in ["siteConfig", "settings", "dayStatus", "auctionHistory", "ytChannels", "tgChannels"]},
    # news: the admin does everything; a moderator may publish (own, plain, now-dated) or delete if that permission is on
    "news": {
        ".read": True, ".write": ADMIN,
        "$id": {
            ".write": ors(ADMIN, NEWSP,
                          ands(MODP('pubNews'), "!data.exists()", "newData.child('id').isNumber()",
                               "newData.child('id').val() > now - 600000", "newData.child('id').val() < now + 600000",
                               "newData.child('isPinned').val() !== true", "newData.child('isUrgent').val() !== true",
                               "!newData.child('publishAt').exists()", "!newData.child('auto').exists()"),
                          ands(MODP('delNews'), "data.exists()", "!newData.exists()")),
            ".validate": "!newData.exists() || newData.hasChildren(['id', 'title'])",
        },
    },
    # notifications: the admin writes; a moderator may only remove one together with deleting its news
    "notifications": {
        ".read": True, ".write": ADMIN,
        "$id": {".write": ors(ADMIN, NEWSP, COMMSP, ands(ors(COMMP, STUDYP), "!data.exists()"), ands(MODP('delNews'), "data.exists()", "!newData.exists()"))},
    },
    # a deleted news id stays here, so phones that saved older news drop it too
    "newsGone": {
        ".read": True, ".write": ADMIN,
        "$id": {".write": ors(ADMIN, NEWSP, ands(MODP('delNews'), "!data.exists()", "newData.val() === true")),
                ".validate": "newData.val() === true"},
    },
    # moderators: the admin panel promotes, switches permissions on and off, removes. Signed-in students read it (for the badge).
    "mods": {
        ".read": SIGNED, ".write": ADMIN,
        "$uid": {".validate": "!newData.exists() || newData.hasChildren(['on', 'p', 'at'])",
                 "on": {".validate": "newData.isBoolean()"},
                 "p": {"$k": {".validate": "newData.isBoolean() && $k.matches(/^(pubNews|pushNews|delNews|delVent|room|roomAdmin|secNews|secComm|secBan|secCheat|secStudy|secOrders|secComms)$/)"}},
                 "at": {".validate": "newData.isNumber()"},
                 "by": {".validate": "newData.isString() && newData.val().length < 120"},
                 # إطار العنقاء round the photo: shown unless the panel turns it off (fx = false)
                 "fx": {".validate": "newData.isBoolean()"},
                 "$other": {".validate": False}},
    },
    # غرفة المشرفين: one voice + text room, only for moderators who hold the "room" permission while the admin's switch is on.
    # seats/0..7 {u, n, at, m}: who sits on which mic (at = heartbeat; an old one may be cleared by anyone inside);
    # members/{uid} {n, at}: who is inside; chat/{id} {u, n, tx, at}; sig/{to}/{from}/{k} {t, d, at}: the voice connection messages (read by the receiver only).
    "modRoom": {
        "cfg": {".read": SIGNED, ".write": ADMIN, ".validate": "newData.hasChild('on') && newData.child('on').isBoolean()", "on": {".validate": "newData.isBoolean()"}, "$other": {".validate": False}},
        "seats": {
            ".read": MODROOM,
            "$n": {
                ".write": ors(ADMIN,
                              ands(MODROOM, "$n.matches(/^[0-7]$/)", "!data.exists()", "newData.child('u').val() == auth.uid", "root.child('modRoom/members/' + auth.uid).exists()",
                                   "!root.child('modRoom/lockSeat/' + $n).exists()", NOT_SILENT),
                              ands(MODROOM, "data.exists()", "data.child('u').val() == auth.uid", "(!newData.exists() || newData.child('u').val() == auth.uid)"),
                              ands(ROOMADM, "data.exists()", "!newData.exists()"),
                              ands(MODROOM, "data.exists()", "!newData.exists()", "now - data.child('at').val() > 90000")),
                ".validate": "!newData.exists() || (" + ands("newData.hasChildren(['u', 'n', 'at'])", "newData.child('u').isString()", "newData.child('n').isString() && newData.child('n').val().length <= 40", "newData.child('at').isNumber()") + ")",
                "u": {".validate": "newData.isString()"}, "n": {".validate": "newData.isString()"}, "at": {".validate": "newData.isNumber()"}, "m": {".validate": "newData.isBoolean()"},
                "$other": {".validate": False},
            },
        },
        "members": {
            ".read": MODROOM,
            "$uid": {
                ".write": ors(ADMIN,
                              ands(MODROOM, "$uid == auth.uid", ors("!newData.exists()", ands(NOT_KICKED, "(data.exists() || root.child('modRoom/state/locked').val() !== true || root.child('mods/' + auth.uid + '/p/roomAdmin').val() === true)"))),
                              ands(ROOMADM, "!newData.exists()"),
                              ands(MODROOM, "!newData.exists()", "now - data.child('at').val() > 90000")),
                ".validate": "!newData.exists() || (" + ands("newData.hasChildren(['n', 'at'])", "newData.child('n').isString() && newData.child('n').val().length <= 40", "newData.child('at').isNumber()") + ")",
                "n": {".validate": "newData.isString()"}, "at": {".validate": "newData.isNumber()"}, "s": {".validate": "newData.isNumber()"},
                "$other": {".validate": False},
            },
        },
        # locked room / locked seats / forced mute / silence / kicked-for-5-minutes: set by the room's manager or the admin
        "state": {".read": MODROOM, ".write": ors(ADMIN, ROOMADM), "locked": {".validate": "newData.isBoolean()"}, "$other": {".validate": False}},
        "lockSeat": {".read": MODROOM, "$n": {".write": ors(ADMIN, ROOMADM), ".validate": "$n.matches(/^[0-7]$/) && newData.val() === true"}},
        "muted": {".read": MODROOM, "$uid": {".write": ors(ADMIN, ROOMADM), ".validate": "newData.val() === true"}},
        "silenced": {".read": MODROOM, "$uid": {".write": ors(ADMIN, ROOMADM), ".validate": "newData.val() === true"}},
        "kicked": {".read": MODROOM, "$uid": {".write": ors(ADMIN, ROOMADM), ".validate": "newData.isNumber() && newData.val() == now"}},
        "chat": {
            ".read": MODROOM,
            ".write": ors(ADMIN, ands(MODROOM, "!newData.exists()")),
            "$id": {
                ".write": ors(ADMIN, ands(MODROOM, "!data.exists()", "newData.child('u').val() == auth.uid", "newData.child('at').val() == now", NOT_SILENT)),
                ".validate": "newData.hasChildren(['u', 'n', 'tx', 'at'])",
                "u": {".validate": "newData.isString()"},
                "n": {".validate": "newData.isString() && newData.val().length <= 40"},
                "tx": {".validate": "newData.isString() && newData.val().length >= 1 && newData.val().length <= 300"},
                "at": {".validate": "newData.isNumber()"},
                "$other": {".validate": False},
            },
        },
        "sig": {"$to": {
            ".read": ands(MODROOM, "$to == auth.uid"),
            "$from": {"$k": {
                ".write": ors(ADMIN, ands(MODROOM, "$from == auth.uid", "!data.exists()"), ands(MODROOM, "$to == auth.uid", "!newData.exists()")),
                ".validate": "!newData.exists() || (" + ands("newData.hasChildren(['t', 'd', 'at'])", "newData.child('t').isString() && newData.child('t').val().matches(/^(offer|answer|ice|bye)$/)", "newData.child('d').isString() && newData.child('d').val().length <= 8000", "newData.child('at').isNumber()") + ")",
                "$other": {".validate": "$other == 't' || $other == 'd' || $other == 'at' || $other == 's'"},
            }},
        }},
    },
    # who changed / deleted / published what: the admin panel and moderators write, only the admin reads
    # أخبار تلكرام (worked by the Worker with its own account): the news moderator runs it too
    "newsBot": {".read": NEWSP, ".write": NEWSP},
    # سلة المحذوفات: what a moderator removes through the panel, kept 7 days for the admin to put back (p: where it was,
    # v: what it was, as JSON text; big: too big to keep, only noted). A moderator only adds their own line; only the admin reads,
    # puts back and empties. The Worker counts these lines to switch off a moderator who removes too much at once (src/modwatch.js).
    "trash": {
        ".read": ADMIN, ".write": ADMIN, ".indexOn": ["at"],
        "$id": {
            ".write": ors(ADMIN, ands(MOD_ON, "!data.exists()", "newData.child('by').val() == auth.uid", "newData.child('at').val() == now")),
            ".validate": "newData.hasChildren(['p', 'by', 'at'])",
            "p": {".validate": "newData.isString() && newData.val().length <= 300"},
            "v": {".validate": "newData.isString() && newData.val().length <= 2000000"},
            "big": {".validate": "newData.isBoolean()"},
            "by": {".validate": "newData.isString()"}, "n": {".validate": "newData.isString() && newData.val().length <= 80"},
            "at": {".validate": "newData.isNumber()"},
            "$other": {".validate": False},
        },
    },
    "auditLog": {
        ".read": ADMIN, ".write": ADMIN, ".indexOn": ["at"],
        "$id": {".write": ors(ADMIN, ands(MOD_ON, "!data.exists()", "newData.child('by/u').val() == auth.uid", "newData.child('at').val() == now",
                                         "newData.child('k').isString() && newData.child('k').val().matches(/^[a-zA-Z]{2,24}$/)"))},
    },
    # big files (PDFs) live apart from the lists so opening the app never downloads them
    # a handout is one Base64 string (up to ~7 MB) or, for a big one, pieces resourceFiles/{id}/{0..n-1} of 1 MiB of Base64 each, so there is no size limit
    "resourceFiles": {
        ".read": True, ".write": ADMIN,
        "$id": {
            ".write": STUDYP,
            ".validate": "newData.isString() ? newData.val().length < 10000000 : newData.hasChildren()",
            "$i": {".validate": "newData.isString() && newData.val().length < 1500000"},
        },
    },
    # exam files (past-paper PDFs) in 1 MB pieces, so there is no size limit; the notes read out of a handout are admin-only
    "examFiles": {
        ".read": True, ".write": ADMIN,
        "$id": {".write": STUDYP, "$i": {".validate": "newData.isString() && newData.val().length < 1500000"}},
    },
    "examSrc": {
        ".read": ADMIN, ".write": ADMIN,
        "$id": {".read": STUDYP, ".write": STUDYP, "$i": {".validate": "newData.isString() && newData.val().length < 1500000"}},
    },
    "bannedStudents": signed_admin,
    # bans by account, and the phones that account used (an id the app keeps on the phone); a
    # banned student's own app reports its phone, so a new account there is refused too
    "bannedUsers": {".read": BANP, "$uid": {".read": ors(OWNER, ADMIN),
        ".write": ors(ADMIN, ands(BANP, NOT_STAFF('$uid'), ors("!newData.exists()", ands("newData.child('by').val() == auth.uid", CAP_STEP))))}},
    "modCap": {"$uid": {".read": ors(OWNER, ADMIN),
        ".write": ors(ADMIN, ands(OWNER, BANP, "newData.exists()")),
        ".validate": ors(ADMIN, ands("newData.hasChildren(['d', 'n'])",
            "newData.child('d').isNumber() && newData.child('d').val() % 1 == 0",
            "newData.child('d').val() * 86400000 <= now && newData.child('d').val() * 86400000 + 86400000 > now",
            "newData.child('n').isNumber() && newData.child('n').val() <= " + MOD_BAN_CAP,
            "newData.child('n').val() == (data.child('d').val() == newData.child('d').val() ? data.child('n').val() : 0) + 1")),
        "d": {".validate": "newData.isNumber()"}, "n": {".validate": "newData.isNumber()"}, "$other": {".validate": False}}},
    "bannedDevices": {
        ".read": BANP,
        "$d": {
            ".read": True,
            ".write": ors(ADMIN, ands(BANP, "!newData.exists()"),
                          ands(BANP, NOT_STAFF("newData.child('uid').val()"), "newData.parent().parent().child('bannedUsers/' + newData.child('uid').val()).exists()"),
                          ands(SIGNED, "root.child('bannedUsers/' + auth.uid).exists()", "!data.exists()", "newData.child('uid').val() == auth.uid")),
            ".validate": "!newData.exists() || ($d.matches(/^[a-z0-9]{16,40}$/) && newData.child('uid').isString())",
        },
    },
    # one account per phone: the first account signed in on a phone owns it (the panel can free it)
    # phones the panel freed to take more than one account (فك ربط الجهاز): deviceMulti/{id} = true
    "deviceMulti": {".read": BANP, "$d": {".read": True, ".write": BANP, ".validate": "$d.matches(/^[a-z0-9]{16,40}$/) && newData.val() === true"}},
    "deviceOwners": {
        "$d": {
            ".read": True,
            ".write": ors(ADMIN, ands(SIGNED, "!data.exists()", "newData.val() == auth.uid"),
                          # freed by its owner only once their account is deleted (حذف حسابي)
                          ands(SIGNED, "!newData.exists()", "data.val() == auth.uid", "!root.child('users/' + auth.uid).exists()")),
            ".validate": "!newData.exists() || ($d.matches(/^[a-z0-9]{16,40}$/) && newData.isString())",
        },
    },
    # voice note counters (anyone, one step at a time) and who listened (signed-in, own row; admin reads)
    "voiceNoteStats": {".read": True, "$id": {".write": ands(COMMSP, "!newData.exists()"), "plays": {".write": True, ".validate": counter()}, "done": {".write": True, ".validate": counter()}}},
    "voiceListeners": {".read": ADMIN, "$id": {".read": COMMSP, ".write": ands(COMMSP, "!newData.exists()"), "$uid": {".write": OWNER, ".validate": s_max("newData.child('n')", 60) + " && newData.child('at').isNumber()"}}},

    # ----- students -----
    # a student's full record (email, phone, balance, grades, phones used) is theirs and the
    # panel's only; others find them through pub and numIndex below
    "users": {
        # the honors watch asks who earned points lately
        ".indexOn": ["pAt"],
        "$uid": {
            ".read": OWNER,
            # a student's record always has a name: the sign-up pages write it first (with the rest), so a record
            # made outside them, or a lost one rebuilt bare by a later write (points, a phone id), is refused; the
            # app and the website ask for the details when it is missing. Deleting the whole record stays allowed.
            ".validate": ors(ADMIN, "!newData.exists()", ands("newData.child('fullName').isString()", "newData.child('fullName').val().length > 0")),
            # deleting the whole account (حذف حسابي); single fields keep their own rules below
            ".write": ands(OWNER, "!newData.exists()"),
            # each field is written on its own (update), so a student can't delete points/balance
            "points": {".write": ors(ands(OWNER, "newData.exists()"), ADMIN), ".validate": POINTS},
            "balance": {".write": ors(ands(OWNER, "newData.exists()"), ADMIN), ".validate": BALANCE},
            "pAt": {".write": ors(ands(OWNER, "newData.exists()"), ADMIN), ".validate": PAT},
            "pw": {".write": ors(ands(OWNER, "newData.exists()"), ADMIN), ".validate": PW},
            "pn": {".write": ors(ands(OWNER, "newData.exists()"), ADMIN), ".validate": PN},
            "gems": {".write": ors(ands(OWNER, "newData.exists()"), ADMIN), ".validate": GEMS},
            # the wallet's activation: once, and only with the diamonds of the price in the same write
            "wa": {".write": ors(ands(OWNER, "newData.exists()", "!data.exists()"), ADMIN),
                   ".validate": ors(ADMIN, ands("newData.isNumber()", "root.child('gemShop/cfg/wallet').isNumber()", "root.child('gemShop/cfg/wallet').val() > 0",
                                              "(root.child('users/' + $uid + '/gems').isNumber() ? root.child('users/' + $uid + '/gems').val() : 0) - newData.parent().child('gems').val() >= root.child('gemShop/cfg/wallet').val()")) },
            "gc": {".write": ors(OWNER, ADMIN), ".validate": "newData.isString() && newData.val().matches(/^gemCodes\\/[A-Z0-9-]{4,24}$/)"},
            # the leftover study minutes were returned as points (once; see POINTS_RW)
            "rwc": {".write": ors(ands(OWNER, "!data.exists()"), ADMIN), ".validate": ors(ADMIN, "newData.val() == true")},
            "pc": {".write": ors(OWNER, ADMIN), ".validate": s_max('newData', 200)},
            "ps": {".write": ors(OWNER, ADMIN), ".validate": s_max('newData', 120)},
            "bs": {".write": ors(OWNER, ADMIN), ".validate": s_max('newData', 60)},
            "bt": {".write": ors(OWNER, ADMIN), ".validate": "newData.isString() && newData.val().matches(/^[A-Z0-9-]{4,24}$/)"},
            "bi": {".write": ors(OWNER, ADMIN), ".validate": "newData.isString() && newData.val().matches(/^tr_[0-9]+_[0-9]+$/)"},
            "dev": {".read": ors(BANP, CHEATP), ".write": ors(OWNER, ADMIN)},
            # the photo is published by the server only, after its check (tutor-worker/src/photos.js). A student's own write may keep
            # it as it is; a record being made (no name yet) starts with the letters picture or the Google account's own one.
            "avatar": {".write": ors(ands(OWNER, "newData.exists()"), ADMIN),
                       ".validate": ors(ADMIN, "newData.val() === data.val()", "(!data.exists() && newData.val() == '')",
                                        ands("!root.child('users/' + $uid + '/fullName').exists()", FIRST_PHOTO("newData")))},
            "$field": {".write": ors(OWNER, ADMIN)},
        },
    },
    # the public directory: name, student number, governorate (for search, friends, transfers)
    "pub": {
        ".read": SIGNED,
        "$uid": {
            ".write": ors(OWNER, ADMIN),
            ".validate": "!newData.exists() || (" + ands(s_max("newData.child('n')", 80), "(!newData.child('s').exists() || " + s_max("newData.child('s')", 12) + ")", "(!newData.child('g').exists() || " + s_max("newData.child('g')", 30) + ")", "(!newData.child('p').exists() || (" + s_max("newData.child('p')", 600) + " && newData.child('p').val().beginsWith('https://')))") + ")",
        },
    },
    # قاعة الهمّة: who is in the hall now (name, governorate, a small photo, when they came in)
    # تجمع دراسي: a room a student makes and shares by its number and a 6-digit secret code (gatherKey/{id}, read only by
    # its owner). Only members read the room; a student becomes a member by writing their seat with the right code (k).
    # meta {n, o, at}; m/{uid} {n, c, s, at, k, st?, mins?}; ch/{key} chat {u, n, t, at}; rx/{key} {u, e, at}; tm {end, dur, by, run}
    "gather": {
        "$id": {
            ".read": ors(ADMIN, "auth != null && root.child('gather/' + $id + '/m/' + auth.uid).exists()"),
            # the owner deletes the whole room
            ".write": ors(ADMIN, ands("auth != null", "!newData.exists()", "data.child('meta/o').val() == auth.uid")),
            ".validate": "$id.matches(/^[0-9]{6}$/)",
            "meta": {
                ".write": ors(ADMIN, ands("auth != null", "newData.exists()", "(!data.exists() || data.child('o').val() == auth.uid)")),
                ".validate": ands("newData.hasChildren(['n', 'o', 'at'])", s_max("newData.child('n')", 40), "newData.child('o').val() == auth.uid", "newData.child('at').isNumber()",
                                  "newData.parent().parent().parent().child('gatherKey/' + $id).exists()"),
                "$other": {".validate": "$other == 'n' || $other == 'o' || $other == 'at'"},
            },
            "m": {
                "$uid": {
                    # yourself: join with the code, then update / leave; the owner may remove anyone
                    ".write": ors(ADMIN, ands("auth != null", "auth.uid == $uid", "(data.exists() || !newData.exists() || newData.child('k').val() == newData.parent().parent().parent().parent().child('gatherKey/' + $id).val())"),
                                  ands("auth != null", "!newData.exists()", "root.child('gather/' + $id + '/meta/o').val() == auth.uid")),
                    ".validate": ands("newData.hasChildren(['n', 'c', 's', 'at'])", s_max("newData.child('n')", 60), "newData.child('c').isString()", "newData.child('c').val().matches(/^[A-Za-z_]{2,30}$/)",
                                      "newData.child('s').isNumber()", "newData.child('s').val() >= 0", "newData.child('s').val() <= 5", "newData.child('at').isNumber()"),
                    "k": {".validate": "newData.isString() && newData.val().matches(/^[0-9]{6}$/)"},
                    "st": {".validate": "newData.isString() && newData.val().matches(/^(s|r)$/)"},
                    "mins": {".validate": "newData.isNumber() && newData.val() >= 0 && newData.val() <= 1440"},
                    "$other": {".validate": "$other == 'n' || $other == 'c' || $other == 's' || $other == 'at'"},
                },
            },
            "ch": {
                "$k": {
                    ".write": ors(ADMIN, ands("auth != null", "!data.exists()", "root.child('gather/' + $id + '/m/' + auth.uid).exists()"),
                                  ands("auth != null", "!newData.exists()", "root.child('gather/' + $id + '/meta/o').val() == auth.uid")),
                    ".validate": ands("newData.hasChildren(['u', 't', 'at'])", "newData.child('u').val() == auth.uid", s_max("newData.child('t')", 300), "newData.child('t').val().length > 0",
                                      "newData.child('at').isNumber()", "newData.child('at').val() <= now + 60000", "(!newData.child('n').exists() || " + s_max("newData.child('n')", 60) + ")"),
                    "$other": {".validate": "$other == 'u' || $other == 't' || $other == 'at' || $other == 'n'"},
                },
            },
            "rx": {
                "$k": {
                    ".write": ors(ADMIN, ands("auth != null", "root.child('gather/' + $id + '/m/' + auth.uid).exists()", "(!data.exists() || !newData.exists())")),
                    ".validate": ands("newData.hasChildren(['u', 'e', 'at'])", "newData.child('u').val() == auth.uid", "newData.child('e').isString()", "newData.child('e').val().matches(/^(heart|fire|clap|book|tea|star)$/)", "newData.child('at').isNumber()"),
                    "$other": {".validate": "$other == 'u' || $other == 'e' || $other == 'at'"},
                },
            },
            "tm": {
                ".write": ors(ADMIN, "auth != null && root.child('gather/' + $id + '/m/' + auth.uid).exists()"),
                ".validate": ands("newData.hasChildren(['end', 'dur', 'by', 'run'])", "newData.child('end').isNumber()", "newData.child('dur').isNumber()", "newData.child('dur').val() >= 60000", "newData.child('dur').val() <= 14400000",
                                  "newData.child('by').val() == auth.uid", "newData.child('run').isBoolean()"),
                "$other": {".validate": "$other == 'end' || $other == 'dur' || $other == 'by' || $other == 'run'"},
            },
            "$other": {".validate": False},
        },
    },
    # the secret code of each gathering: made once with the room, read only by its owner (members prove they know it)
    "gatherKey": {
        "$id": {
            ".read": "auth != null && root.child('gather/' + $id + '/meta/o').val() == auth.uid",
            ".write": ors(ADMIN, ands("auth != null", "!data.exists()", "newData.exists()", "newData.parent().parent().child('gather/' + $id + '/meta/o').val() == auth.uid"),
                          ands("auth != null", "!newData.exists()", "root.child('gather/' + $id + '/meta/o').val() == auth.uid")),
            ".validate": "newData.isString() && newData.val().matches(/^[0-9]{6}$/) && $id.matches(/^[0-9]{6}$/)",
        },
    },
    # each student's own list of gatherings (to go back with one tap)
    "gatherMine": {
        "$uid": {
            ".read": OWNER, ".write": ors(OWNER, ADMIN),
            "$id": {".validate": ands("$id.matches(/^[0-9]{6}$/)", "newData.hasChildren(['n', 'at'])", s_max("newData.child('n')", 40), "newData.child('at').isNumber()")},
        },
    },
    "hall": {
        ".read": SIGNED,
        "$uid": {
            ".write": ors(OWNER, ADMIN),
            ".validate": "!newData.exists() || (" + ands("newData.hasChildren(['n', 'at'])", s_max("newData.child('n')", 80), "(!newData.child('g').exists() || " + s_max("newData.child('g')", 30) + ")", "(!newData.child('a').exists() || " + s_max("newData.child('a')", 8000) + ")", "newData.child('at').isNumber()", "newData.child('at').val() <= now + 60000", "newData.child('at').val() >= now - 86400000", "!newData.child('x').exists()") + ")",
        },
    },
    # student number -> uid, claimed once by its owner
    "numIndex": {
        "$n": {
            ".read": SIGNED,
            # a number is claimed once by its owner: the one his own record already has (sign-up), or a number he buys with diamonds (a "special ID":
            # his record takes it and his diamonds go down by the price of that length, all in the same write)
            ".write": ors(ADMIN, ands(SIGNED, "(!data.exists() || data.val() == auth.uid)", "(!newData.exists() || newData.val() == auth.uid)",
                                      ors("!newData.exists()", "data.exists()", "root.child('users/' + auth.uid + '/studentNumber').val() == $n",
                                          # sign-up: a regular 5-digit number for an account that has none yet
                                          ands("$n.length == 5", "!root.child('users/' + auth.uid + '/studentNumber').exists()"),
                                          ands("$n.length >= 3 && $n.length <= 8", "newData.parent().parent().child('users/' + auth.uid + '/studentNumber').val() == $n",
                                               G_PAID + " >= " + IDP)))),
            ".validate": "!newData.exists() || ($n.matches(/^[0-9]{1,12}$/) && newData.isString())",
        },
    },
    "leaderboard": {
        ".read": True,
        # the cheat scan asks who added study minutes lately (wt, see LB_CLOCK)
        ".indexOn": ["wt"],
        "$uid": {
            ".write": ors(OWNER, ADMIN),
            "points": {".validate": ors(ADMIN, "newData.isNumber() && newData.val() == newData.parent().parent().parent().child('users/' + $uid + '/points').val()")},
            # the small copy of the photo: as it is, or the (short) one the student's own record holds; a new one comes from the server
            "avatar": {".validate": ors(ADMIN, "newData.val() === data.val()", "(!data.exists() && newData.val() == '')",
                                        ands("newData.isString()", "newData.val().length <= 9000", "newData.val() == newData.parent().parent().parent().child('users/' + $uid + '/avatar').val()"))},
            # study minutes per week (key = the week's Saturday) and per season (key = year-month): public, only the owner
            # writes them, and a number can only grow by 300 minutes per write
            "wm": {"$k": {".validate": ors(ADMIN, "$k.matches(/^[0-9]{4}-[0-9]{2}-[0-9]{2}$/) && newData.isNumber() && newData.val() >= 0 && newData.val() <= 6000 && newData.val() <= (data.exists() ? data.val() : 0) + 300 && " + LB_CAP + " && " + LB_CLOCK)}},
            "sm": {"$k": {".validate": ors(ADMIN, "$k.matches(/^[0-9]{4}-[0-9]{2}$/) && newData.isNumber() && newData.val() >= 0 && newData.val() <= 25000 && newData.val() <= (data.exists() ? data.val() : 0) + 300 && " + LB_CAP + " && " + LB_CLOCK)}},
            # the server time of the last write that added minutes (see LB_CLOCK)
            "wt": {".validate": ors(ADMIN, "newData.isNumber() && newData.val() == now")},
        },
    },
    "popGive": {
        "$uid": {
            ".read": ors(OWNER, ADMIN),
            # never deleted by the student (that would hand out the day's roses again)
            ".write": ors(ands(OWNER, "newData.exists()"), ADMIN),
            ".validate": ors(ADMIN, ands(
                "newData.hasChildren(['d', 'n', 't'])",
                "newData.child('t').isString()", "newData.child('t').val() != $uid",
                "newData.child('d').isNumber()", "newData.child('d').val() * 86400000 <= now + 10800000",
                "now + 10800000 < (newData.child('d').val() + 1) * 86400000",
                "newData.child('n').isNumber()", f"newData.child('n').val() <= {POP_DAILY}",
                ors(ands("data.exists()", "data.child('d').val() == newData.child('d').val()", "newData.child('n').val() == data.child('n').val() + 1"),
                    ands(ors("!data.exists()", "data.child('d').val() != newData.child('d').val()"), "newData.child('n').val() == 1")),
                POP_SCORE_UP("newData.child('t').val()"))),
            "$x": {".validate": "$x == 'd' || $x == 'n' || $x == 't'"},
        },
    },
    "popScore": {
        ".read": True,
        "$uid": {
            ".write": ors(ands(SIGNED, "auth.uid != $uid", "newData.exists()"), ADMIN),
            ".validate": ors(ADMIN, ands(
                "newData.child('s').isNumber()",
                "newData.child('s').val() == (data.child('s').exists() ? data.child('s').val() : 0) + 1",
                "root.child('pub/' + $uid).exists()",
                f"{POP_R}.child('popGive/' + auth.uid + '/t').val() == $uid",
                POP_GIVE_STEP)),
            "$x": {".validate": "$x == 's'"},
        },
    },
    # who gave me a rose: written by the giver with the rose itself, read and cleared by the receiver
    "popLog": {
        "$uid": {
            ".read": ors(OWNER, ADMIN),
            ".indexOn": ["at"],
            ".write": ors(ands(OWNER, "!newData.exists()"), ADMIN),
            "$k": {
                ".write": ands(SIGNED, "auth.uid != $uid", "!data.exists()", "newData.exists()"),
                ".validate": ors(ADMIN, ands(
                    "$k.matches(/^[A-Za-z0-9_-]{6,40}$/)",
                    "newData.hasChildren(['f', 'at'])", "newData.child('f').val() == auth.uid", "newData.child('at').val() == now",
                    "newData.parent().parent().parent().child('popScore/' + $uid + '/s').val() == "
                    "(root.child('popScore/' + $uid + '/s').exists() ? root.child('popScore/' + $uid + '/s').val() : 0) + 1")),
                "$x": {".validate": "$x == 'f' || $x == 'at'"},
            },
        },
    },
    # phone -> email is looked up by the Worker (service account); the record is readable only by its owner and the admin
    "phoneIndex": {
        "$p": {
            ".read": ors(ands(SIGNED, "data.child('u').val() == auth.uid"), ADMIN),
            ".write": ors(ands(SIGNED, "(!data.exists() || data.child('u').val() == auth.uid)", "(!newData.exists() || newData.child('u').val() == auth.uid)"), ADMIN),
            ".validate": "newData.hasChildren(['e', 'u']) && newData.child('e').isString() && newData.child('e').val().length <= 120",
        },
    },
    **{k: {"$uid": {".read": OWNER, ".write": ors(OWNER, ADMIN)}} for k in
       ["userNewsState", "userTasks", "userActivity", "tokens", "walletTransactions", "chatClearedAt", "userCards"]},
    # reactions on news: each student keeps their own choice, and the public counters may only move by one,
    # together with that student's own choice changing (the same update), so nobody can inflate a number
    "userNewsReact": {"$uid": {".read": OWNER, "$n": {
        ".write": ors(OWNER, ADMIN),
        ".validate": "!newData.exists() || (newData.isString() && newData.val().matches(/^(like|love|laugh|sad|angry)$/))",
    }}},
    "newsReactCounts": {
        ".read": True,
        "$n": {"$t": {
            ".write": ors(ADMIN, ands(SIGNED, ors(
                ands("newData.val() == (data.exists() ? data.val() : 0) + 1",
                     "newData.parent().parent().parent().child('userNewsReact').child(auth.uid).child($n).val() == $t",
                     "root.child('userNewsReact').child(auth.uid).child($n).val() != $t",
                     # switching from another reaction: that one's counter goes down by one in the same update
                     "(!root.child('userNewsReact').child(auth.uid).child($n).exists() || newData.parent().child(root.child('userNewsReact').child(auth.uid).child($n).val()).val() == root.child('newsReactCounts').child($n).child(root.child('userNewsReact').child(auth.uid).child($n).val()).val() - 1)"),
                ands("data.exists()", "newData.val() == data.val() - 1",
                     "root.child('userNewsReact').child(auth.uid).child($n).val() == $t",
                     "newData.parent().parent().parent().child('userNewsReact').child(auth.uid).child($n).val() != $t")))),
            ".validate": "$t.matches(/^(like|love|laugh|sad|angry)$/) && newData.isNumber() && newData.val() >= 0",
        }},
    },
    # مصاريفي: a copy of the student's money notebook (one JSON text), only theirs
    "userMoney": {"$uid": {".read": OWNER, ".write": ors(OWNER, ADMIN), ".validate": "!newData.exists() || (newData.isString() && newData.val().length <= 900000)"}},
    "presence": {".read": SIGNED, "$uid": {".write": ors(OWNER, ADMIN)}},
    # which chat a student has open right now: only the person they are chatting with (and they themselves) can read it,
    # so the server can skip the phone notification for a message that is being read live
    "chatNow": {"$uid": {".read": "auth != null && (auth.uid == $uid || data.child('c').val() == auth.uid)", ".write": ors(OWNER, ADMIN), ".validate": "!newData.exists() || (newData.hasChildren(['c', 'at']) && " + s_max("newData.child('c')", 40) + " && newData.child('at').isNumber())"}},
    # which phone notifications a student switched off (msg / call): the server reads it before it pushes a message or a call
    # msg / call = switched off; mu = friends whose messages are muted (no phone notification); qh = quiet hours for messages (Iraq time, from hour f to hour t)
    "pushPrefs": {".read": SIGNED, "$uid": {".write": ors(OWNER, ADMIN),
        "msg": {".validate": "newData.isBoolean()"}, "call": {".validate": "newData.isBoolean()"}, "shan": {".validate": "newData.isBoolean()"},
        "mu": {"$o": {".validate": "$o.matches(/^[A-Za-z0-9]{2,40}$/) && newData.val() === true"}},
        "qh": {".validate": "newData.hasChildren(['f', 't'])", "f": {".validate": "newData.isNumber() && newData.val() >= 0 && newData.val() <= 23"}, "t": {".validate": "newData.isNumber() && newData.val() >= 0 && newData.val() <= 23"}, "$o": {".validate": False}},
        "$other": {".validate": False}}},
    # the notification switches of the account (so every phone / the website agree): only the owner
    "npref": {"$uid": {
        ".read": OWNER, ".write": ors(OWNER, ADMIN),
        ".validate": "newData.hasChild('at')",
        "p": {"$k": {".validate": "$k.matches(/^(urgent|motiv|holiday|announcement|tgnews|weather|res|tube|tg|general|lec|msg|call)$/) && newData.val() === false"}},
        "tm": {".validate": "newData.isString() && newData.val().length <= 1500"},
        "th": {".validate": "newData.isString() && newData.val().length <= 3000"},
        "ts": {".validate": "newData.val() === true"},
        "at": {".validate": "newData.isNumber()"},
        "$other": {".validate": False},
    }},
    # listened to from the start, before signing in
    "studyRoom": {".read": True, "$uid": {".write": ors(OWNER, ADMIN)}},
    # marks/{uid} = {b: banned until (0 = for good), c: true = marked a cheater}: what every student sees on the name (the reason stays in bannedUsers)
    "marks": {".read": SIGNED, ".write": ADMIN, "$uid": {
        "b": {".write": ands(BANP, NOT_STAFF('$uid')), ".validate": "newData.isNumber()"},
        "c": {".write": ands(CHEATP, NOT_STAFF('$uid')), ".validate": "newData.val() === true"}, "$other": {".validate": False}}},
    # timerStop/{uid} = {at, m, done}: the panel ends the student's running timer with a message; the app writes done once
    "timerStop": {".read": CHEATP, ".write": ADMIN, "$uid": {
        ".read": OWNER, ".write": ands(CHEATP, NOT_STAFF('$uid')), ".validate": "newData.hasChildren(['at', 'm'])",
        "at": {".validate": "newData.isNumber()"}, "m": {".validate": s_max("newData", 200)},
        "done": {".write": ands(OWNER, "data.parent().child('at').exists()", "!data.exists()", "newData.exists()"), ".validate": "newData.val() == now"},
        "$other": {".validate": False}}},
    # ----- fair play -----
    "lbCap": {".read": ADMIN, ".write": ADMIN, "$k": {".validate": "newData.isNumber()"}},
    # the Worker's rounds (src/cheatscan.js) and the panel's settings for them; the suspicion scores
    "cheatWatch": {".read": CHEATP, ".write": ADMIN, "ok": {"$uid": {".write": CHEATP}}},
    "cheatScore": {".read": CHEATP, ".write": ADMIN, "$uid": {".write": CHEATP}},
    # warns/{uid} = {at, k, m, n, u, seen}: the last penalty; the app shows it and writes seen once
    # the cheating moderator gives a warning or the cheater badge (or takes one back); zeroing a day is the admin's
    "warns": {".read": CHEATP, ".write": ADMIN, "$uid": {
        ".read": OWNER, ".write": ands(CHEATP, NOT_STAFF('$uid'), "(!newData.exists() || newData.child('k').val() == 'warn' || newData.child('k').val() == 'cheat')"), ".validate": "newData.hasChildren(['at', 'k'])",
        "at": {".validate": "newData.isNumber()"}, "k": {".validate": "newData.isString() && newData.val().matches(/^(warn|zero|cheat|ban)$/)"},
        "m": {".validate": s_max("newData", 300)}, "n": {".validate": "newData.isNumber()"},
        "u": {".validate": True},
        "seen": {".write": ands(OWNER, "data.parent().child('at').exists()", "!data.exists()", "newData.exists()"), ".validate": "newData.val() == now"},
        "$other": {".validate": False}}},
    # appeals/{uid}, or appeals/{phone} from the ban screen (signed out there): the student's objection, one a day; the panel answers in st, re
    "appeals": {".read": CHEATP, ".write": ADMIN, ".indexOn": ["st"], "$id": {
        ".read": "auth != null && auth.uid == $id",
        ".write": ands("newData.exists()", ors(ands("auth != null", "auth.uid == $id", "newData.child('uid').val() == auth.uid"),
                       ands("$id.matches(/^[a-z0-9]{16,40}$/)", "root.child('bannedDevices/' + $id).exists()", "newData.child('uid').val() == root.child('bannedDevices/' + $id + '/uid').val()")),
                       "newData.child('st').val() == 'new'", "newData.child('at').val() == now", "!newData.child('re').exists()",
                       "(!data.exists() || data.child('at').val() < now - 86400000)"),
        ".validate": "newData.hasChildren(['uid', 'at', 'k', 't', 'st'])",
        "uid": {".validate": "newData.isString()"}, "at": {".validate": "newData.isNumber()"},
        "k": {".validate": "newData.isString() && newData.val().matches(/^(stop|warn|zero|cheat|ban)$/)"},
        "t": {".validate": "newData.isString() && newData.val().length >= 5 && newData.val().length <= 500"},
        "st": {".write": ands(CHEATP, "data.exists()", "newData.exists()"), ".validate": "newData.isString() && newData.val().matches(/^(new|ok|no)$/)"},
        "re": {".write": ands(CHEATP, "data.parent().exists()"), ".validate": s_max("newData", 300)},
        "$other": {".validate": False}}},
    "focusLive": {".read": True, "$uid": {".read": True, ".write": ors(OWNER, ADMIN)}},
    "blockedUsers": {"$uid": {".read": OWNER, ".write": ors(OWNER, ADMIN), "$other": {".read": "auth != null && auth.uid == $other"}}},

    # ----- money -----
    # scheduled pushes (their OneSignal ids, to cancel them) are for the panel only
    "pushSchedule": {".read": ors(ADMIN, COMMSP), ".write": ors(ADMIN, COMMSP)},
    # weekly prizes: the winners of each week are public; each winner's own prize claim is theirs to read and to mark claimed
    "weeklyPrizes": {".read": True, ".write": ADMIN, "$wk": {".validate": "$wk.matches(/^[0-9]{4}-[0-9]{2}-[0-9]{2}$/)"}},
    # ----- عجلة الحظ (js/wheel.js, the Worker's "spin") -----
    # wheel/cfg = { on, min, w10, w100, w1000, wCard, cards }: the panel's settings (weights, the study minutes needed, cards a month).
    # wheelSpin/{uid}/{day} = { r, pts, at, c?, net?, phone?, st? } is written by the Worker only (it checks the day's study and draws
    # the prize). The student may then mark it claimed (c), or, for a phone-credit prize, give the network and number once.
    # wheelCards/{id} = { u, day, at } lists the credit prizes for the panel; wheelStat/{yyyy-mm} = { cards } counts them per month.
    "wheel": {".read": True, ".write": ADMIN, "cfg": {
        "on": {".validate": "newData.isBoolean()"},
        "min": {".validate": "newData.isNumber() && newData.val() >= 1 && newData.val() <= 600"},
        "w10": {".validate": "newData.isNumber() && newData.val() >= 0"}, "w100": {".validate": "newData.isNumber() && newData.val() >= 0"},
        "w1000": {".validate": "newData.isNumber() && newData.val() >= 0"}, "wCard": {".validate": "newData.isNumber() && newData.val() >= 0"},
        "cards": {".validate": "newData.isNumber() && newData.val() >= 0 && newData.val() <= 1000"},
        "$other": {".validate": False},
    }},
    # ----- الهدية اليومية (the app's gift button, the Worker's "gift") -----
    # gift/cfg = { on, auto, x7, p: [{ n, w }] }: the panel's settings (on, opens by itself once a day, double on the 7th day, prizes).
    # giftDraw/{uid}/{day} = { pts, s, at, c? } and giftLast/{uid} = { at, s } are written by the Worker only; the student may only mark
    # their draw claimed (c), once. giftStat/{day} = { n, pts } counts the draws for the panel.
    "gift": {".read": True, ".write": ADMIN, "cfg": {
        "on": {".validate": "newData.isBoolean()"}, "auto": {".validate": "newData.isBoolean()"}, "x7": {".validate": "newData.isBoolean()"},
        "p": {"$i": {
            "n": {".validate": "newData.isNumber() && newData.val() >= 1 && newData.val() <= 1000"},
            "w": {".validate": "newData.isNumber() && newData.val() > 0 && newData.val() <= 100000"},
            "$other": {".validate": False},
        }},
        "$other": {".validate": False},
    }},
    "giftDraw": {
        "$uid": {
            ".read": ors(OWNER, ADMIN),
            "$day": {
                ".validate": "$day.matches(/^[0-9]{4}-[0-9]{2}-[0-9]{2}$/) && newData.hasChildren(['pts', 's', 'at'])",
                ".write": ors(ADMIN, ands(OWNER, "data.exists()", "newData.exists()", "data.child('c').val() != true", "newData.child('c').val() == true",
                    "newData.child('pts').val() == data.child('pts').val()", "newData.child('s').val() == data.child('s').val()",
                    "newData.child('at').val() == data.child('at').val()")),
                "pts": {".validate": "newData.isNumber() && newData.val() >= 0 && newData.val() <= 2000"},
                "s": {".validate": "newData.isNumber()"}, "at": {".validate": "newData.isNumber()"}, "c": {".validate": "newData.isBoolean()"},
                "$other": {".validate": False},
            },
        },
    },
    "giftLast": {"$uid": {".read": ors(OWNER, ADMIN), ".write": ADMIN}},
    "giftStat": {".read": ADMIN, ".write": ADMIN},
    "wheelSpin": {
        "$uid": {
            ".read": ors(OWNER, ADMIN),
            "$day": {
                ".validate": "$day.matches(/^[0-9]{4}-[0-9]{2}-[0-9]{2}$/) && newData.hasChildren(['r', 'pts', 'at'])",
                ".write": ors(ADMIN, ands(OWNER, "data.exists()", "newData.exists()",
                    "newData.child('r').val() == data.child('r').val()", "newData.child('pts').val() == data.child('pts').val()",
                    "newData.child('at').val() == data.child('at').val()", "newData.child('st').val() == data.child('st').val()",
                    ors(
                        # claim the points once
                        ands("data.child('c').val() != true", "newData.child('c').val() == true", "newData.child('net').val() == data.child('net').val()", "newData.child('phone').val() == data.child('phone').val()"),
                        # a credit prize: say the network and the number, once
                        ands("data.child('r').val() == 'card'", "!data.child('net').exists()", "newData.child('net').exists()", "newData.child('phone').exists()", "newData.child('c').val() == data.child('c').val()"),
                    ))),
                "r": {".validate": "newData.isString() && newData.val().matches(/^(10|100|1000|card)$/)"},
                "pts": {".validate": "newData.isNumber() && newData.val() >= 0 && newData.val() <= 100000"},
                "at": {".validate": "newData.isNumber()"},
                "c": {".validate": "newData.isBoolean()"},
                "net": {".validate": "newData.isString() && newData.val().matches(/^(zain|asia)$/)"},
                "phone": {".validate": "newData.isString() && newData.val().matches(/^07[0-9]{9}$/)"},
                "st": {".validate": "newData.isString() && newData.val().matches(/^(new|sent)$/)"},
                "$other": {".validate": False},
            },
        },
    },
    "wheelCards": {".read": ADMIN, ".write": ADMIN},
    "wheelStat": {".read": ADMIN, ".write": ADMIN},
    "prizeClaims": {
        "$uid": {
            ".read": ors(OWNER, ADMIN),
            "$wk": {
                ".validate": "$wk.matches(/^[0-9]{4}-[0-9]{2}-[0-9]{2}$/)",
                ".write": ors(ADMIN, ands(OWNER, "data.exists()", "data.child('c').val() != true", "newData.child('c').val() == true",
                                          "newData.child('pts').val() == data.child('pts').val()")),
                "pts": {".validate": "newData.isNumber() && newData.val() >= 1 && newData.val() <= 100000"},
                "rank": {".validate": "newData.isNumber() && newData.val() >= 1 && newData.val() <= 20"},
                "c": {".validate": "newData.isBoolean()"},
                "at": {".validate": "newData.isNumber()"},
                "$other": {".validate": False},
            },
        },
    },
    # ----- the diamond store: the prices (the panel writes them), the codes that give diamonds, the purchases, and the verified accounts -----
    # verified/{uid} = { at, name } (set by the panel, no end) or { at, name, until } (bought: it ends at `until`; a renewal adds the days to what is left)
    "gemShop": {".read": True, ".write": ADMIN},
    "gemCodes": {
        "$code": {
            ".read": SIGNED,
            ".validate": "$code.matches(/^[A-Z0-9-]{4,24}$/)",
            ".write": ors(ADMIN, ands(SIGNED, "data.exists()", "data.child('used').val() != true", "newData.child('used').val() == true",
                                      "newData.child('usedBy').val() == auth.uid", "newData.child('gems').val() == data.child('gems').val()")),
            "gems": {".validate": "newData.isNumber() && newData.val() >= 1 && newData.val() <= 100000"},
            "used": {".validate": "newData.isBoolean()"},
            "usedBy": {".validate": "newData.isString() && newData.val().length <= 40"},
            "usedAt": {".validate": "newData.isNumber()"},
            "createdAt": {".validate": "newData.isNumber()"},
            "$other": {".validate": False},
        },
    },
    "gemLog": {
        "$uid": {
            ".read": ors(OWNER, ADMIN),
            "$id": {".write": ors(ADMIN, ands(OWNER, "!data.exists()")),
                    ".validate": "!newData.exists() || (" + ands("newData.hasChildren(['k', 'g', 'at'])", "newData.child('k').isString() && newData.child('k').val().matches(/^(verify|id|wallet|prem)$/)", "newData.child('g').isNumber()", "newData.child('at').isNumber()", "(!newData.child('x').exists() || " + s_max("newData.child('x')", 40) + ")") + ")"},
        },
    },
    "verified": {
        ".read": True,
        ".write": ADMIN,
        "$uid": {
            ".write": ors(ADMIN, ands(OWNER, "newData.exists()", "newData.child('until').isNumber()", "(!data.exists() || data.child('until').isNumber())",
                                      "newData.child('until').val() > now",
                                      "newData.child('until').val() <= (data.child('until').isNumber() && data.child('until').val() > now ? data.child('until').val() : now) + (root.child('gemShop/cfg/vdays').isNumber() ? root.child('gemShop/cfg/vdays').val() : 30) * 86400000 + 120000",
                                      "root.child('gemShop/cfg/verify').isNumber()",
                                      G_PAID + " >= root.child('gemShop/cfg/verify').val()")),
            ".validate": "!newData.exists() || (newData.hasChildren(['at']) && newData.child('at').isNumber() && (!newData.child('name').exists() || " + s_max("newData.child('name')", 80) + ") && (!newData.child('until').exists() || newData.child('until').isNumber()))",
        },
    },
    # Premium subscription, bought with diamonds like the verification: the price and days are the panel's (premCfg), the diamonds go down in the same write
    "premCfg": {".read": True, ".write": ADMIN},
    "premium": {
        ".read": SIGNED,
        "$uid": {
            ".write": ors(ADMIN, ands(OWNER, "newData.exists()", "newData.child('until').isNumber()", "(!data.exists() || data.child('until').isNumber())",
                                      "newData.child('until').val() > now",
                                      "newData.child('until').val() <= (data.child('until').isNumber() && data.child('until').val() > now ? data.child('until').val() : now) + (root.child('premCfg/days').isNumber() ? root.child('premCfg/days').val() : 30) * 86400000 + 120000",
                                      "root.child('premCfg/price').isNumber()",
                                      G_PAID + " >= root.child('premCfg/price').val()")),
            ".validate": "!newData.exists() || (newData.hasChildren(['at']) && newData.child('at').isNumber() && (!newData.child('until').exists() || newData.child('until').isNumber()) && (!newData.child('name').exists() || " + s_max("newData.child('name')", 80) + "))",
        },
    },
    # a student's app reports something that only a tampered app would do (a refused write to a protected place, a fake premium flag); the panel shows it live
    "tamper": {
        ".read": CHEATP, ".write": ADMIN, ".indexOn": ["at"],
        "$id": {
            ".write": ors(ADMIN, ands(CHEATP, "!newData.exists()"), ands(SIGNED, "!data.exists()", "newData.child('u').val() == auth.uid", "newData.parent().parent().child('tamperLast/' + auth.uid).val() == now")),
            ".validate": "!newData.exists() || (" + ands("newData.hasChildren(['u', 'k', 'at'])", "newData.child('k').isString() && newData.child('k').val().matches(/^[a-z_]{2,24}$/)",
                                                         "newData.child('at').val() == now", "(!newData.child('d').exists() || " + s_max("newData.child('d')", 300) + ")") + ")",
            "u": {".validate": "newData.isString()"}, "k": {".validate": "true"}, "at": {".validate": "true"}, "d": {".validate": "true"},
            "$other": {".validate": False},
        },
    },
    "tamperLast": {"$uid": {".write": OWNER, ".validate": "newData.val() == now && (!data.exists() || now - data.val() >= 20000)"}},
    "pointCodes": {
        ".indexOn": ["usedBy"],
        "$code": {
            ".read": SIGNED,
            ".validate": "$code.matches(/^[A-Z0-9-]{4,24}$/)",
            ".write": ors(ADMIN, ands(SIGNED, "data.exists()", "data.child('used').val() != true", "newData.child('used').val() == true",
                                      "newData.child('usedBy').val() == auth.uid", "newData.child('points').val() == data.child('points').val()",
                                      "newData.child('createdAt').val() === data.child('createdAt').val()", "newData.child('g').val() === data.child('g').val()", "newData.child('i').val() === data.child('i').val()",
                                      # marked used only together with its points, in the same write: never a code burnt with nothing given
                                      "newData.parent().parent().child('users/' + auth.uid + '/pc').val() == 'pointCodes/' + $code",
                                      "newData.parent().parent().child('users/' + auth.uid + '/points').val() == (root.child('users/' + auth.uid + '/points').isNumber() ? root.child('users/' + auth.uid + '/points').val() : 0) + data.child('points').val()")),
            "points": {".validate": "newData.isNumber() && newData.val() >= 1 && newData.val() <= 100000"},
            "used": {".validate": "newData.isBoolean()"},
            "usedBy": {".validate": "newData.isString() && newData.val().length <= 40"},
            "usedAt": {".validate": "newData.isNumber()"},
            "createdAt": {".validate": "newData.isNumber()"},
            # باركود هدية: the group (giftBatches) and the order in it
            "g": {".validate": "newData.isString() && newData.parent().parent().parent().child('giftBatches/' + newData.val() + '/p').val() == newData.parent().child('points').val()"},
            "i": {".validate": "newData.isNumber() && newData.val() >= 1 && newData.val() <= 200"},
            "$other": {".validate": False},
        },
    },
    "giftBatches": {
        ".read": ADMIN, ".write": ADMIN,
        "$id": {".validate": ands("$id.matches(/^[a-z0-9]{8,30}$/)", s_max("newData.child('n')", 60), "newData.child('n').val().length > 0", "newData.child('p').isNumber()", "newData.child('p').val() >= 1", "newData.child('p').val() <= 100000",
                                  "newData.child('c').isNumber()", "newData.child('c').val() >= 1", "newData.child('c').val() <= 200", "newData.child('at').isNumber()"),
                "$other": {".validate": "$other == 'n' || $other == 'p' || $other == 'c' || $other == 'at'"}},
    },
    "topupCodes": {
        "$code": {
            ".read": SIGNED,
            ".write": ors(ADMIN, ands(SIGNED, "data.exists()", "data.child('used').val() != true", "newData.child('used').val() == true",
                                      "newData.child('usedBy').val() == auth.uid", "newData.child('value').val() == data.child('value').val()")),
        },
    },
    "incoming": {
        "$to": {
            ".read": "auth != null && auth.uid == $to",
            "$tid": {
                ".write": ors(
                    ADMIN,
                    # the sender: new, from them, and their own balance goes down by the amount in the same write
                    ands(SIGNED, "!data.exists()", "$tid.matches(/^tr_[0-9]+_[0-9]+$/)", "auth.uid != $to",
                         "newData.child('from').val() == auth.uid", "newData.child('claimed').val() == false",
                         "newData.child('amount').isNumber()", "newData.child('amount').val() >= 0.01", "newData.child('amount').val() <= 100000",
                         "root.child('users/' + auth.uid + '/balance').isNumber()",
                         "newData.parent().parent().parent().child('users/' + auth.uid + '/balance').val() <= root.child('users/' + auth.uid + '/balance').val() - newData.child('amount').val() + 0.001",
                         "newData.parent().parent().parent().child('users/' + auth.uid + '/bs').val() == $tid"),
                    # the receiver: only marks it claimed (balance rule checks the credit)
                    ands("auth != null && auth.uid == $to", "data.exists()", "data.child('claimed').val() == false", "newData.child('claimed').val() == true",
                         "newData.child('amount').val() == data.child('amount').val()", "newData.child('from').val() == data.child('from').val()"),
                ),
            },
        },
    },
    "transfers": {"$tid": {".write": ors(ADMIN, "auth != null && !data.exists() && newData.child('from').val() == auth.uid")}},

    # ----- auction -----
    "auction": {".read": True, ".write": ADMIN,
                "current": {"endsAt": {".write": ors(ADMIN, ands(
                    SIGNED, "data.exists()", "newData.isNumber()", "newData.val() >= data.val()", "newData.val() <= now + 125000",
                    "root.child('auctionBids/' + root.child('auction/current/id').val() + '/top/uid').val() == auth.uid"))}}},
    "auctionBids": {
        ".read": True,
        "$id": {
            "top": {
                ".write": ors(ADMIN, ands(
                    SIGNED, "newData.child('uid').val() == auth.uid",
                    "root.child('auction/current/id').val() == $id", "now < root.child('auction/current/endsAt').val() + 5000",
                    "newData.child('amount').isNumber()", "newData.child('amount').val() % 1 === 0",
                    "newData.child('amount').val() >= (data.exists() ? data.child('amount').val() + 1 : 1)",
                    paid("newData.child('amount').val() - (data.child('uid').val() == auth.uid ? data.child('amount').val() : 0)",
                         "'a:' + $id + ':' + newData.child('amount').val()", up=3),
                    # whoever held the top bid gets their points back through a refund record
                    "(!data.exists() || data.child('uid').val() == auth.uid || newData.parent().child('refunds/' + data.child('uid').val() + '/' + data.child('amount').val() + '/amount').val() == data.child('amount').val())",
                )),
            },
            "refunds": {
                "$u": {
                    ".write": ors(ADMIN, "auth != null && auth.uid == $u && !newData.exists()"),
                    "$k": {
                        ".write": ors(
                            # created by the new top bidder for the one they replaced
                            ands(SIGNED, "!data.exists()", "auth.uid != $u",
                                 "root.child('auctionBids/' + $id + '/top/uid').val() == $u",
                                 "root.child('auctionBids/' + $id + '/top/amount').val() == newData.child('amount').val()",
                                 "$k == '' + newData.child('amount').val()",
                                 "newData.parent().parent().parent().child('top/uid').val() == auth.uid"),
                            # claimed once by its owner
                            ands("auth != null && auth.uid == $u", "data.exists()", "data.child('c').val() != true", "newData.child('c').val() == true",
                                 "newData.child('amount').val() == data.child('amount').val()"),
                        ),
                    },
                },
            },
            "log": {"$k": {".write": ors(ADMIN, "auth != null && !data.exists() && newData.child('uid').val() == auth.uid")}},
        },
    },

    # ----- the store: categories and products the admin publishes from the panel. A product's
    # small picture is inside it (shop/items); the full one is in shop/imgs, read when opened.
    "shop": {
        ".read": True,
        ".write": ADMIN,
        "cats": {"$id": {".validate": ands("newData.hasChildren(['n'])", s_max("newData.child('n')", 40), "newData.child('n').val().length > 0")}},
        "items": {"$id": {
            ".validate": ands("newData.hasChildren(['n', 'cat', 'img'])", s_max("newData.child('n')", 80), "newData.child('n').val().length > 0",
                              s_max("newData.child('cat')", 40), s_max("newData.child('img')", 400000)),
            "d": {".validate": s_max("newData", 800)},
            "price": {".validate": s_max("newData", 40)},
            "pd": {".validate": "newData.isNumber() && newData.val() >= 0 && newData.val() <= 100000000"},
            "tt": {".validate": s_max("newData", 300) + " && newData.val().matches(/^https:\\/\\/([a-z0-9-]+\\.)?tiktok\\.com\\//)"},
            "buy": {".validate": s_max("newData", 300) + " && newData.val().matches(/^https:\\/\\//)"},
        }},
        "imgs": {"$id": {".validate": s_max("newData", 3000000)}},
        # points per dinar, for prices in points
        "rate": {".validate": "newData.isNumber() && newData.val() > 0 && newData.val() <= 1000"},
        # initiatives (the مبادرات tab): the admin posts them; students join in shopInitJoin
        "inits": {"$id": {
            ".validate": ands("newData.hasChildren(['t', 'at'])", s_max("newData.child('t')", 80), "newData.child('t').val().length > 0",
                              "newData.child('at').isNumber()"),
            "d": {".validate": s_max("newData", 1500)},
            "img": {".validate": s_max("newData", 400000)},
            "place": {".validate": s_max("newData", 120)},
            "end": {".validate": "newData.isNumber() && newData.val() > 0"},
            "goal": {".validate": "newData.isNumber() && newData.val() >= 1 && newData.val() <= 100000"},
            "link": {".validate": s_max("newData", 300) + " && newData.val().matches(/^https:\\/\\//)"},
            "h": {".validate": "newData.val() === true"},
            "o": {".validate": "newData.isNumber()"},
            # photos of the giveaways being delivered (shown to students), at most a few, small
            "proof": {"$k": {".validate": s_max("newData", 400000) + " && newData.val().beginsWith('data:image/')"}},
        }},
        # requests and deliveries that happened outside the app (WhatsApp, by hand), added by the admin to the public numbers
        "initExtra": {"$id": {
            "n": {".validate": "newData.isNumber() && newData.val() >= 0 && newData.val() <= 1000000"},
            "done": {".validate": "newData.isNumber() && newData.val() >= 0 && newData.val() <= 1000000"},
            "prog": {".validate": "newData.isNumber() && newData.val() >= 0 && newData.val() <= 1000000"},
            "$other": {".validate": False},
        }},
        # public numbers per giveaway, kept by the panel from the private requests: n asked, done delivered, prog on the way
        "initStats": {"$id": {
            ".validate": "newData.hasChildren(['n', 'done', 'prog'])",
            "n": {".validate": "newData.isNumber() && newData.val() >= 0"},
            "done": {".validate": "newData.isNumber() && newData.val() >= 0"},
            "prog": {".validate": "newData.isNumber() && newData.val() >= 0"},
            "at": {".validate": "newData.isNumber()"},
            "$other": {".validate": False},
        }},
        # the message students see after asking (e.g. "with so many requests a few days' wait is normal")
        "initNote": {".validate": s_max("newData", 300)},
        # donations (the "تبرّع" line on the مبادرات tab): which kinds are open and where money goes
        "donCfg": {
            "books": {".validate": "newData.isBoolean()"}, "money": {".validate": "newData.isBoolean()"},
            "pay": {"$i": {".validate": ands("$i.matches(/^[0-3]$/)", "newData.hasChildren(['n', 'v'])", s_max("newData.child('n')", 30), s_max("newData.child('v')", 40))}},
            "$other": {".validate": False},
        },
        # the channel check for the giveaways: { on, ch (channel name), bot (bot name) }, set by the panel
        "initTg": {
            "on": {".validate": "newData.isBoolean()"},
            "ch": {".validate": s_max("newData", 40) + " && newData.val().matches(/^[A-Za-z][A-Za-z0-9_]{3,31}$/)"},
            "bot": {".validate": s_max("newData", 40) + " && newData.val().matches(/^[A-Za-z][A-Za-z0-9_]{3,31}$/)"},
            "$other": {".validate": False},
        },
    },
    # what the channel bot found for an app account: { id, u, n, ok, at }. Only the Worker (service account) and the
    # admin write it; the student reads their own. tgLink (one-time codes) and tgUsers (Telegram id -> account) stay closed.
    "tgMember": {"$uid": {".read": OWNER}},
    # the bot's token, pasted once in the panel (read by the admin and the Worker's service account only)
    "tgBotKey": {".validate": "newData.isString() && newData.val().matches(/^[0-9]{5,15}:[A-Za-z0-9_-]{30,60}$/)"},
    # free giveaways (the مبادرات tab). A student's request, with where to deliver it, is private:
    # shopInitReq/{initiative}/{uid} = { at, n, phone, gov, dist, near, st }, read by its owner and the admin.
    # shopInitJoin/{initiative}/{uid} = { at } is the public mark used for the count; it is written in the
    # same update as the request and removed with it. A request is sent only while the initiative is up,
    # not hidden and not over; the student can take it back while it is still new.
    "shopInitReq": {
        "$id": {"$uid": {
            ".read": OWNER,
            ".write": ors(ADMIN, ands(OWNER, ors(
                ands("!newData.exists()", "data.child('st').val() == 'new'"),
                ands("!data.exists()", "root.child('shop/inits/' + $id + '/t').exists()",
                     "root.child('shop/inits/' + $id + '/h').val() != true",
                     "(!root.child('shop/inits/' + $id + '/end').exists() || root.child('shop/inits/' + $id + '/end').val() > now)",
                     "newData.parent().parent().parent().child('shopInitJoin/' + $id + '/' + $uid).exists()",
                     # when the panel turns the channel check on: the bot found the student in the channel in the last 30 minutes
                     ors("root.child('shop/initTg/on').val() !== true",
                         ands("root.child('tgMember/' + $uid + '/ok').val() === true", "root.child('tgMember/' + $uid + '/at').val() > now - 1800000")))))),
            ".validate": ors("data.exists()", ands(
                "newData.hasChildren(['at', 'n', 'phone', 'gov', 'dist', 'near', 'st'])",
                "newData.child('at').val() == now", "newData.child('st').val() == 'new'")),
            "n": {".validate": s_max("newData", 60)},
            "phone": {".validate": "newData.isString() && newData.val().matches(/^07[0-9]{9}$/)"},
            "gov": {".validate": "newData.isString() && newData.val().matches(" + GOV_RE + ")"},
            "dist": {".validate": s_max("newData", 60) + " && newData.val().length >= 2"},
            "near": {".validate": s_max("newData", 150) + " && newData.val().length >= 3"},
            "st": {".validate": "newData.isString() && newData.val().matches(/^(new|processing|approved|sent|done|rejected|cancel)$/)"},
            # a note from the admin to the student (e.g. why it was refused)
            "msg": {".validate": s_max("newData", 200)},
            "at": {".validate": "newData.isNumber()"},
            "$other": {".validate": False},
        }},
    },
    # ----- التحديات: study challenges with prizes (js/chal.js, admin.html "التحديات") -----
    # chal/{id} = { t, d?, p, img?, k: streak|days|hours, n, m?, s, e?, q?, h?, o?, at } is posted by the admin.
    # chalJoin/{id}/{uid} = { at, g?, w? } marks who joined (count, live list); w = claimed the prize, written
    # together with the claim. chalClaim/{id}/{uid} = { at, n, phone, gov, dist, near, st, msg?, v?, x? } is the
    # prize request, read by its owner and the admin; the admin checks the student's study record (userActivity)
    # before approving. chalWins/{key} = { n, t, p, g?, at } is the public winners' ticker, written by the admin.
    "chal": {
        ".read": True, ".write": ADMIN,
        "$id": {
            ".validate": ands("newData.hasChildren(['t', 'p', 'k', 'n', 's', 'at'])", s_max("newData.child('t')", 80), "newData.child('t').val().length > 0",
                              s_max("newData.child('p')", 120), "newData.child('k').val().matches(/^(streak|days|hours)$/)",
                              "newData.child('n').isNumber()", "newData.child('n').val() >= 1", "newData.child('n').val() <= 1000",
                              "newData.child('s').isNumber()", "newData.child('at').isNumber()"),
            "d": {".validate": s_max("newData", 1500)},
            "img": {".validate": s_max("newData", 400000)},
            "m": {".validate": "newData.isNumber() && newData.val() >= 1 && newData.val() <= 1440"},
            "e": {".validate": "newData.isNumber()"}, "q": {".validate": "newData.isNumber() && newData.val() >= 1"},
            "h": {".validate": "newData.isBoolean()"}, "o": {".validate": "newData.isNumber()"},
            "c": {".validate": "newData.isString() && newData.val().matches(/^(fire|ocean|grape|mint|sun)$/)"},
            "t": {".validate": True}, "p": {".validate": True}, "k": {".validate": True}, "n": {".validate": True}, "s": {".validate": True}, "at": {".validate": True},
            "$other": {".validate": False},
        },
    },
    "chalJoin": {
        ".read": SIGNED,
        ".write": ADMIN,
        "$id": {"$uid": {
            ".write": ors(ADMIN, ands(OWNER, ors(
                # join while the challenge is up
                ands("!data.exists()", "newData.exists()", "root.child('chal/' + $id + '/t').exists()", "root.child('chal/' + $id + '/h').val() != true",
                     ors("!root.child('chal/' + $id + '/e').exists()", "root.child('chal/' + $id + '/e').val() > now")),
                # w set together with the claim, or taken away together with taking the claim back
                ands("data.exists()", "newData.exists()", "newData.child('at').val() == data.child('at').val()",
                     ors(ands("newData.child('w').val() == true", "newData.parent().parent().parent().child('chalClaim/' + $id + '/' + $uid).exists()"),
                         ands("!newData.child('w').exists()", "!newData.parent().parent().parent().child('chalClaim/' + $id + '/' + $uid).exists()"))),
                # leave (not after asking for the prize)
                ands("!newData.exists()", "!root.child('chalClaim/' + $id + '/' + $uid).exists()")))),
            ".validate": ands("newData.hasChildren(['at'])", "newData.child('at').isNumber()", ors("data.exists()", "newData.child('at').val() == now")),
            "at": {".validate": True},
            "g": {".validate": "newData.isString() && newData.val().matches(" + GOV_RE + ")"},
            "w": {".validate": "newData.val() == true"},
            "$other": {".validate": False},
        }},
    },
    "chalClaim": {
        "$id": {"$uid": {
            ".read": OWNER,
            ".write": ors(ADMIN, ands(OWNER, ors(
                ands("!newData.exists()", "data.child('st').val() == 'new'"),
                ands("!data.exists()", "root.child('chal/' + $id + '/t').exists()", "root.child('chal/' + $id + '/h').val() != true",
                     "root.child('chalJoin/' + $id + '/' + $uid).exists()",
                     # up to a week after the end, for a student who finished in time
                     ors("!root.child('chal/' + $id + '/e').exists()", "root.child('chal/' + $id + '/e').val() > now - 604800000"))))),
            ".validate": ors("data.exists()", ands(
                "newData.hasChildren(['at', 'n', 'phone', 'gov', 'dist', 'near', 'st'])",
                "newData.child('at').val() == now", "newData.child('st').val() == 'new'")),
            "at": {".validate": "newData.isNumber()"},
            "n": {".validate": s_max("newData", 60)},
            "phone": {".validate": "newData.isString() && newData.val().matches(/^07[0-9]{9}$/)"},
            "gov": {".validate": "newData.isString() && newData.val().matches(" + GOV_RE + ")"},
            "dist": {".validate": s_max("newData", 60)},
            "near": {".validate": s_max("newData", 150)},
            "st": {".validate": "newData.isString() && newData.val().matches(/^(new|approved|sent|done|rejected)$/)"},
            "msg": {".validate": s_max("newData", 300)},
            "v": {".validate": "newData.isNumber() && newData.val() >= 0 && newData.val() <= 100000000"},
            "x": {".validate": "newData.val() == true"},
            "$other": {".validate": False},
        }},
    },
    "chalWins": {
        ".read": True, ".write": ADMIN,
        "$k": {
            ".validate": ands("newData.hasChildren(['n', 't', 'p', 'at'])", s_max("newData.child('n')", 40), s_max("newData.child('t')", 80),
                              s_max("newData.child('p')", 120), "newData.child('at').isNumber()"),
            "g": {".validate": s_max("newData", 30)},
            "n": {".validate": True}, "t": {".validate": True}, "p": {".validate": True}, "at": {".validate": True},
            "$other": {".validate": False},
        },
    },
    # ----- خزنة Premium (the app's vault page, the Worker's "vault", "vaultopen" and "vaultreq"; tutor-worker/src/vault.js) -----
    # vault/cfg = { on, hrs, cost, wk, p: { id: { n, k, w, r, a, pts?, left?, v? } } }: the panel's settings, read by everyone (visitors see
    # the prizes); the Worker counts the stock (left) down. vaultImg/{id} = a prize's photo (data URL), from the panel.
    # vaultTk, vaultWk, vaultOpen, vaultReq, vaultWins and vaultStat are written by the Worker (it checks Premium and the day's study);
    # a student reads their own tickets and opens and may only mark a points prize claimed (c), once; the winners list is public.
    "vault": {".read": True, ".write": ADMIN},
    "vaultImg": {".read": True, ".write": ADMIN, "$id": {".validate": ands("newData.isString()", "newData.val().beginsWith('data:image/')", "newData.val().length < 400000")}},
    "vaultTk": {"$uid": {".read": ors(OWNER, ADMIN), ".write": ADMIN}},
    "vaultWk": {"$uid": {".read": ors(OWNER, ADMIN), ".write": ADMIN}},
    "vaultOpen": {
        "$uid": {
            ".read": ors(OWNER, ADMIN),
            "$id": {
                ".validate": "$id.matches(/^[a-z0-9]{6,20}$/) && newData.hasChildren(['p', 'n', 'k', 'pts', 'at'])",
                ".write": ors(ADMIN, ands(OWNER, "data.exists()", "newData.exists()", "data.child('k').val() == 'pts'",
                    "data.child('c').val() != true", "newData.child('c').val() == true", "newData.child('p').val() == data.child('p').val()", "newData.child('n').val() == data.child('n').val()", "newData.child('k').val() == data.child('k').val()", "newData.child('r').val() == data.child('r').val()", "newData.child('a').val() == data.child('a').val()", "newData.child('v').val() == data.child('v').val()", "newData.child('pts').val() == data.child('pts').val()", "newData.child('at').val() == data.child('at').val()", "newData.child('st').val() == data.child('st').val()", "newData.child('rq').val() == data.child('rq').val()")),
            },
        },
    },
    "vaultReq": {".read": ADMIN, ".write": ADMIN},
    "vaultWins": {".read": True, ".write": ADMIN, ".indexOn": ["at"]},
    "vaultStat": {".read": ADMIN, ".write": ADMIN},
    # ----- متجر الجوائز: prizes bought with the student's points (js/rewards.js, admin.html "الجوائز") -----
    # An order (rwOrders/{uid}/{id}) pays its price from users/{uid}/points in the same write, named by users/{uid}/ps = 'w:<id>'.
    # rw/{uid} below still counts study minutes (the lucky wheel opens after an hour of study a day); it no longer pays for prizes.
    # rw/{uid} = { m, s, t, d, dm, o? }: m = study minutes earned (1 minute = 1 point), s = points spent, t = the server time of
    # the last write, d = the Baghdad day number, dm = minutes earned that day, o = the last order. A student's own write is one of:
    #  - start: all zero, t = now;
    #  - earn: m goes up by no more than the minutes since t (+15 s of slack), t = now, at most 600 minutes a day, s and o kept;
    #    so a second phone or a script can't count faster than the clock;
    #  - spend: s goes up by exactly the price of a new order written in the same update (rwOrders/{uid}/{o}), never past m.
    # rwItems/{id} = { n, c, gap, d?, img?, left?, h?, o?, at }: the admin's prizes (c = price, gap = days between two of the same
    # prize for one student, left = stock). rwOrders/{uid}/{id} = { it, c, n, phone, gov, dist, near, st, at, msg? }: written once by
    # the student, then moved along by the admin. rwMine/{uid}/{it} = when the student last ordered that prize.
    "rw": {"$uid": {
        ".read": OWNER,
        ".write": ors(ADMIN, ands(OWNER, "newData.exists()", ors(RW_START, RW_EARN, RW_SPEND))),
        "m": {".validate": "newData.isNumber() && newData.val() >= 0"},
        "s": {".validate": "newData.isNumber() && newData.val() >= 0"},
        "t": {".validate": "newData.isNumber()"},
        "d": {".validate": "newData.isNumber()"},
        "dm": {".validate": "newData.isNumber() && newData.val() >= 0"},
        "o": {".validate": "newData.isString() && newData.val().length <= 40"},
        "$other": {".validate": False},
    }},
    "rwItems": {
        ".read": True, ".write": ADMIN,
        "$it": {
            ".validate": ands("newData.hasChildren(['n', 'c', 'gap', 'at'])", s_max("newData.child('n')", 80), "newData.child('n').val().length > 0"),
            "n": {".validate": True},
            "c": {".validate": "newData.isNumber() && newData.val() >= 1 && newData.val() <= 1000000"},
            "gap": {".validate": "newData.isNumber() && newData.val() >= 0 && newData.val() <= 365"},
            "d": {".validate": s_max("newData", 1500)},
            "img": {".validate": s_max("newData", 400000)},
            # stock: the admin sets it; a student takes one with the order that buys it
            "left": {
                ".write": ands(SIGNED, "data.isNumber()", "data.val() > 0", "newData.val() == data.val() - 1",
                               "newData.parent().parent().parent().child('users/' + auth.uid + '/ps').val().beginsWith('w:')",
                               "newData.parent().parent().parent().child('rwOrders/' + auth.uid + '/' + newData.parent().parent().parent().child('users/' + auth.uid + '/ps').val().replace('w:', '') + '/it').val() == $it",
                               "!root.child('rwOrders/' + auth.uid + '/' + newData.parent().parent().parent().child('users/' + auth.uid + '/ps').val().replace('w:', '')).exists()"),
                ".validate": "newData.isNumber() && newData.val() >= 0"},
            "h": {".validate": "newData.isBoolean()"}, "o": {".validate": "newData.isNumber()"},
            "at": {".validate": "newData.isNumber()"},
            "$other": {".validate": False},
        },
    },
    "rwOrders": {"$uid": {
        ".read": OWNER,
        "$id": {
            ".write": ors(ADMIN, ands(OWNER, "!data.exists()", "newData.exists()")),
            ".validate": ors("data.exists()", ands(
                "newData.hasChildren(['it', 'c', 'n', 'phone', 'gov', 'dist', 'near', 'st', 'at'])",
                "newData.child('at').val() == now", "newData.child('st').val() == 'new'",
                "root.child('rwItems/' + newData.child('it').val() + '/n').exists()",
                "root.child('rwItems/' + newData.child('it').val() + '/h').val() != true",
                "newData.child('c').val() == root.child('rwItems/' + newData.child('it').val() + '/c').val()",
                # paid with the student's points in the same write (users/{uid}/ps = 'w:<order>')
                "$uid == auth.uid",
                paid("newData.child('c').val()", "'w:' + $id", up=3),
                # not the same prize again too soon
                "newData.parent().parent().parent().child('rwMine/' + $uid + '/' + newData.child('it').val()).val() == now",
                ors("!root.child('rwMine/' + $uid + '/' + newData.child('it').val()).exists()",
                    "now - root.child('rwMine/' + $uid + '/' + newData.child('it').val()).val() >= root.child('rwItems/' + newData.child('it').val() + '/gap').val() * 86400000"),
                # one of the stock, when there is a stock
                ors("!root.child('rwItems/' + newData.child('it').val() + '/left').exists()",
                    "newData.parent().parent().parent().child('rwItems/' + newData.child('it').val() + '/left').val() == root.child('rwItems/' + newData.child('it').val() + '/left').val() - 1"))),
            "it": {".validate": "newData.isString() && newData.val().length <= 40"},
            "c": {".validate": "newData.isNumber()"},
            "n": {".validate": s_max("newData", 60)},
            "phone": {".validate": "newData.isString() && newData.val().matches(/^07[0-9]{9}$/)"},
            "gov": {".validate": "newData.isString() && newData.val().matches(" + GOV_RE + ")"},
            "dist": {".validate": s_max("newData", 60)},
            "near": {".validate": s_max("newData", 150)},
            "st": {".validate": "newData.isString() && newData.val().matches(/^(new|prep|sent|done|rejected)$/)"},
            "msg": {".validate": s_max("newData", 300)},
            "at": {".validate": "newData.isNumber()"},
            "$other": {".validate": False},
        },
    }},
    "rwMine": {"$uid": {
        ".read": OWNER,
        "$it": {
            # set with the order that the same write pays for (users/{uid}/ps = 'w:<order>')
            ".write": ors(ADMIN, ands(OWNER, "newData.val() == now",
                                      "newData.parent().parent().parent().child('users/' + $uid + '/ps').val().beginsWith('w:')",
                                      "newData.parent().parent().parent().child('rwOrders/' + $uid + '/' + newData.parent().parent().parent().child('users/' + $uid + '/ps').val().replace('w:', '') + '/it').val() == $it",
                                      "!root.child('rwOrders/' + $uid + '/' + newData.parent().parent().parent().child('users/' + $uid + '/ps').val().replace('w:', '')).exists()")),
            ".validate": "newData.isNumber()",
        },
    }},
    # donations/{uid}/{id}: a student offers handouts / books (k book) or says they sent money (k money); read by its owner and
    # the admin, who moves it along (st) and may add a note (msg). The student can take it back while it is still new.
    "donations": {"$uid": {
        ".read": OWNER,
        "$id": {
            ".write": ors(ADMIN, ands(OWNER, ors(
                ands("!data.exists()", "$id.matches(/^[A-Za-z0-9_-]{6,30}$/)",
                     ors(ands("newData.child('k').val() == 'book'", "root.child('shop/donCfg/books').val() != false"),
                         ands("newData.child('k').val() == 'money'", "root.child('shop/donCfg/money').val() == true"))),
                ands("!newData.exists()", "data.child('st').val() == 'new'")))),
            ".validate": ors("data.exists()", ands("newData.hasChildren(['at', 'k', 'n', 'phone', 'st'])", "newData.child('at').val() == now", "newData.child('st').val() == 'new'")),
            "at": {".validate": "newData.isNumber()"},
            "k": {".validate": "newData.isString() && newData.val().matches(/^(book|money)$/)"},
            "n": {".validate": s_max("newData", 60) + " && newData.val().length > 0"},
            "phone": {".validate": "newData.isString() && newData.val().matches(/^07[0-9]{9}$/)"},
            "gov": {".validate": "newData.isString() && newData.val().matches(" + GOV_RE + ")"},
            "what": {".validate": "newData.isString() && newData.val().matches(/^(m|b|mb)$/)"},
            "stage": {".validate": s_max("newData", 30)},
            "d": {".validate": s_max("newData", 300)},
            "cond": {".validate": "newData.isString() && newData.val().matches(/^(new|used|written)$/)"},
            "how": {".validate": "newData.isString() && newData.val().matches(/^(pick|drop)$/)"},
            "amt": {".validate": "newData.isNumber() && newData.val() >= 250 && newData.val() <= 100000000"},
            "pay": {".validate": s_max("newData", 30)},
            "img": {".validate": "newData.isString() && newData.val().length <= 300000 && newData.val().beginsWith('data:image/')"},
            "st": {".validate": "newData.isString() && newData.val().matches(/^(new|got|done|rejected)$/)"},
            "msg": {".validate": s_max("newData", 300)},
            "$other": {".validate": False},
        },
    }},
    "shopInitJoin": {
        ".read": SIGNED,
        ".write": ADMIN,
        "$id": {"$uid": {
            ".write": ors(ADMIN, ands(OWNER, ors(
                ands("!newData.exists()", "!newData.parent().parent().parent().child('shopInitReq/' + $id + '/' + $uid).exists()"),
                ands("!data.exists()", "newData.parent().parent().parent().child('shopInitReq/' + $id + '/' + $uid).exists()",
                     "!root.child('shopInitReq/' + $id + '/' + $uid).exists()")))),
            # at: the time of asking (kept when the panel adds s); s: the panel took the request out of the queue (on its way,
            # delivered, refused), so every student can count the requests still ahead of theirs (the queue number)
            ".validate": ands("newData.hasChildren(['at'])", ors("newData.child('at').val() == now", "data.exists() && newData.child('at').val() == data.child('at').val()")),
            "at": {".validate": True},
            "s": {".validate": "newData.val() == true"},
            # the governorate, for the live list ("a student from Basra asked...", no name)
            "g": {".validate": "newData.isString() && newData.val().matches(" + GOV_RE + ")"},
            "$other": {".validate": False},
        }},
    },
    # orders from the store's cart: the student writes a new one (paying in points in the same
    # write, or cash on delivery) and reads their own; only the admin changes them after that.
    # shopMine/{uid} lists a student's order ids. An order holds a phone and an address, so the orders moderator can't read them here:
    # the Worker gives the list without them (mode modlist, tutor-worker/src/modpanel.js), and the moderator only moves st on.
    "shopOrders": {
        "$id": {
            ".read": ors(ADMIN, "auth != null && data.child('u').val() == auth.uid"),
            ".write": ors(ADMIN, ands(SIGNED, "!data.exists()", "newData.child('u').val() == auth.uid")),
            ".validate": ors("data.exists()", ands(
                "newData.hasChildren(['u', 'name', 'phone', 'gov', 'addr', 'items', 'totalD', 'totalP', 'pay', 'st', 'at'])",
                "newData.child('st').val() == 'new'", "newData.child('at').val() == now",
                s_max("newData.child('name')", 60), s_max("newData.child('addr')", 300),
                "newData.child('phone').isString() && newData.child('phone').val().matches(/^[+]?[0-9]{10,15}$/)",
                "newData.child('gov').isString() && newData.child('gov').val().matches(" + GOV_RE + ")",
                "newData.child('totalD').isNumber() && newData.child('totalD').val() >= 0",
                "newData.child('totalP').isNumber() && newData.child('totalP').val() >= 0",
                ors(ands("newData.child('pay').val() == 'points'", "newData.child('totalP').val() > 0",
                         paid("newData.child('totalP').val()", "'s:' + $id")),
                    "newData.child('pay').val() == 'cash'"))),
            "st": {".write": ands(ORDP, "data.exists()", "(newData.val() != 'cancel' || data.parent().child('pay').val() != 'points')"),
                   ".validate": "newData.isString() && newData.val().matches(/^(new|prep|sent|done|cancel)$/)"},
            "note": {".validate": s_max("newData", 300)},
        },
    },
    "shopMine": {"$uid": {".read": OWNER, ".write": ands(OWNER, "!newData.exists()"), "$id": {".write": ors(ADMIN, ands(OWNER, "!data.exists()")), ".validate": "newData.val() === true"}}},

    # ----- store -----
    "stores": {".read": True, "$uid": {".write": ors(OWNER, ADMIN)}},
    "storeProducts": {
        ".read": True,
        "$id": {
            ".write": ors(ADMIN, "auth != null && (data.exists() ? data.child('ownerUid').val() == auth.uid : newData.child('ownerUid').val() == auth.uid)"),
            "likes": {"$uid": {".write": OWNER}},
        },
    },
    "storeOrders": {
        "$id": {".write": ors(ADMIN, ands(SIGNED, "!data.exists()", "newData.child('buyerUid').val() == auth.uid",
                                           "newData.child('totalPoints').isNumber()", "newData.child('totalPoints').val() > 0",
                                           paid("newData.child('totalPoints').val()", "'o:' + $id")))},
    },

    # ----- رتب الطالب وشاراته -----
    # Everything here is written by the Worker (tutor-worker/src/honors.js). honorIndex/{uid} = the points ever earned, for the badge
    # beside a name; only public accounts are in it. studentHonors/{uid}: the student reads their own, others when it is public and
    # neither of the two blocks the other. The student writes one thing, the three badges to show (pins): earned ones, no repeats.
    # صور ملف الطالب (tutor-worker/src/photos.js): the published cards and the proven strikes. Written by the server alone, and read
    # through it too: others never see the owner's review.
    "profileMedia": {".read": ADMIN, "$uid": {".read": OWNER}},
    "photoStrikes": {".read": ADMIN},
    "honorIndex": {".read": SIGNED},
    "honorState": {".read": ADMIN},
    "honorGain": {".read": ADMIN},
    "honorScan": {".read": ADMIN},
    "studentHonors": {
        "$uid": {
            ".read": ors(OWNER, ADMIN, ands(SIGNED, "root.child('honorIndex/' + $uid).exists()", NO_BLOCK('$uid', 'auth.uid'))),
            "pins": {
                ".write": ands(OWNER, "data.parent().child('v').val() == 1"),
                ".validate": ands("newData.child('0').exists()", "(!newData.child('2').exists() || newData.child('1').exists())",
                                  "newData.child('0').val() != newData.child('1').val()", "newData.child('0').val() != newData.child('2').val()",
                                  "(!newData.child('2').exists() || newData.child('1').val() != newData.child('2').val())"),
                "$i": {".validate": ands("$i.matches(/^[0-2]$/)", "newData.isString()", "newData.val().matches(/^[a-z0-9]{2,12}$/)",
                                         "root.child('studentHonors/' + $uid + '/awards/' + newData.val()).isNumber()")},
            },
        },
    },

    # ----- friends and chats -----
    "friendRequests": {
        "$to": {
            ".read": "auth != null && auth.uid == $to",
            "$from": {".write": ors(ADMIN, ands("auth != null && auth.uid == $from", ors("!newData.exists()", NO_BLOCK('$from', '$to'))), "auth != null && auth.uid == $to && !newData.exists()")},
        },
    },
    "sentFriendRequests": {
        "$uid": {".read": OWNER, ".write": ands(OWNER, "!newData.exists()"), "$other": {".write": ors(ands(OWNER, ors("!newData.exists()", NO_BLOCK('$uid', '$other'))), ADMIN, "auth != null && auth.uid == $other && !newData.exists()")}},
    },
    # a friendship is made by accepting a request: each side is written only when the other one asked (the request is still there, or
    # their side is in already), and never while one of the two blocks the other
    "friends": {
        "$uid": {
            ".read": OWNER,
            ".write": ands(OWNER, "!newData.exists()"),
            "$other": {".write": ors(ands(OWNER, ors("!newData.exists()", "data.exists()", ands(NO_BLOCK('$uid', '$other'),
                                         ors("root.child('friendRequests/' + $uid + '/' + $other).exists()", "root.child('friends/' + $other + '/' + $uid).exists()")))), ADMIN,
                                    "auth != null && auth.uid == $other && !newData.exists()",
                                    "auth != null && auth.uid == $other && " + NO_BLOCK('$uid', '$other') + " && root.child('friendRequests/' + auth.uid + '/' + $uid).exists()")},
        },
    },
    "userChats": {
        "$uid": {".read": OWNER, ".write": ands(OWNER, "!newData.exists()"), "$other": {".write": ors(OWNER, ADMIN, "auth != null && auth.uid == $other")}},
    },
    # each of the two writes, edits and deletes only their own messages (no message in the other's
    # name), and only their own read receipt and "deleted for me" list
    "privateChats": {
        "$chat": {
            ".read": CHAT_MEMBER,
            ".write": ADMIN,
            "messages": {
                "$m": {
                    ".write": ors(ands(CHAT_MEMBER, "(data.exists() ? data.child('from').val() == auth.uid : newData.child('from').val() == auth.uid)"),
                                  # once both have cleared the conversation past a message, either of them may remove it for good
                                  ands(CHAT_MEMBER, "!newData.exists()", CLEARED_BOTH)),
                    ".validate": "!newData.exists() || (" + ands(
                        "(newData.child('from').val() == auth.uid || " + ADMIN + ")",
                        "(!newData.child('text').exists() || " + s_max("newData.child('text')", 4000) + ")",
                        "(!newData.child('type').exists() || newData.child('type').val().matches(/^(text|image|voice|file|call|room)$/))",
                        # a reply keeps the id of the message it answers, who wrote it, its kind and a short snippet
                        "(!newData.child('rep').exists() || (newData.child('rep').hasChildren(['i', 'f']) && newData.child('rep').child('i').isNumber() && "
                        "newData.child('rep').child('f').isString() && (!newData.child('rep').child('x').exists() || " + s_max("newData.child('rep').child('x')", 160) + ")"
                        " && (!newData.child('rep').child('t').exists() || newData.child('rep').child('t').val().matches(/^(text|image|voice|file|call)$/))))") + ")",
                },
            },
            "deletedFor": {"$uid": {".write": ands(CHAT_MEMBER, OWNER)}},
            "readReceipts": {"$uid": {".write": ands(CHAT_MEMBER, OWNER)}},
            # "I cleared this conversation at this time": each writes only their own; both can read both
            "cleared": {"$uid": {".write": ands(CHAT_MEMBER, OWNER), ".validate": "newData.isNumber()"}},
            "$other": {".write": CHAT_MEMBER},
        },
    },
    # who is typing / recording a voice message right now in a chat: each writes only their own, the two read
    "chatTyping": {"$chat": {".read": CHAT_MEMBER, "$uid": {".write": ands(CHAT_MEMBER, OWNER),
                                                              ".validate": "!newData.exists() || (newData.hasChildren(['s', 'at']) && newData.child('s').val().matches(/^(t|r)$/) && newData.child('at').isNumber())"}}},
    # reports of content or students: one new record per report, written by the reporter; only the admin reads them
    "reports": {".read": BANP, "$id": {
        ".write": ors(ADMIN, ands(BANP, "data.exists()"), "auth != null && !data.exists() && newData.child('reporterUid').val() == auth.uid"),
        ".validate": "!newData.exists() || (" + ands(
            "newData.hasChildren(['reporterUid', 'reason', 'createdAt'])",
            "newData.child('reporterUid').isString()", s_max("newData.child('reason')", 400), "newData.child('createdAt').isNumber()",
            "(!newData.child('note').exists() || " + s_max("newData.child('note')", 400) + ")",
            "(!newData.child('snippet').exists() || " + s_max("newData.child('snippet')", 300) + ")",
            "(!newData.child('ref').exists() || (newData.child('ref').isString() && newData.child('ref').val().matches(/^[A-Za-z0-9_\\/-]{1,120}$/)))",
            "(!newData.child('type').exists() || newData.child('type').val().matches(/^(user|message|thread|answer|dream|idea|vent|room)$/))",
            "(!newData.child('targetUid').exists() || " + s_max("newData.child('targetUid')", 80) + ")",
            "(!newData.child('status').exists() || newData.child('status').val().matches(/^(open|done)$/))") + ")",
    }},

    # ----- live duel: rooms, the waiting queue, match notices and invites -----
    # The host creates duelRooms/{rid} with the questions. The second player writes only guest/gn (first come, once),
    # the host sets startAt once, and each player writes only their own answers p/{uid}/ans/{k} (once each).
    "duelRooms": {"$rid": {
        ".read": SIGNED,
        ".write": ors(ADMIN, ands("auth != null", "!data.exists()", "newData.child('host').val() == auth.uid", "$rid.matches(/^[a-z0-9]{6}$/)",
                                  # a room is made empty: nobody can write a finished match with the other's answers in it
                                  "!newData.child('guest').exists()", "!newData.child('startAt').exists()", "!newData.child('p').exists()"),
                      ands("auth != null", "data.child('host').val() == auth.uid", "!newData.exists()")),
        ".validate": "!newData.exists() || (" + ands(
            "newData.hasChildren(['host', 'hn', 'subj', 'qs', 'at'])", "newData.child('host').isString()", s_max("newData.child('hn')", 40),
            "newData.child('subj').val().matches(/^[a-z]{3,8}$/)", "newData.child('at').isNumber()",
            "newData.child('qs').child('6').exists()", "!newData.child('qs').child('7').exists()") + ")",
        "qs": {"$k": {".validate": ands("newData.child('q').isString()", s_max("newData.child('q')", 300), "newData.child('o').child('3').exists()", "!newData.child('o').child('4').exists()",
                                         "newData.child('o').child('0').isString()", "newData.child('o').child('3').isString()", "newData.child('c').isNumber()", "newData.child('c').val() >= 0", "newData.child('c').val() <= 3")}},
        "guest": {".write": "auth != null && !data.exists() && newData.val() == auth.uid && newData.parent().child('host').val() != auth.uid", ".validate": "newData.isString()"},
        "gn": {".write": "auth != null && newData.parent().child('guest').val() == auth.uid", ".validate": s_max("newData", 40)},
        "startAt": {".write": "auth != null && newData.parent().child('host').val() == auth.uid && !data.exists()",
                    ".validate": "newData.isNumber() && newData.val() > now - 5000 && newData.val() < now + 20000 && newData.parent().child('guest').exists()"},
        "p": {"$uid": {
            ".validate": "$uid == newData.parent().parent().child('host').val() || $uid == newData.parent().parent().child('guest').val()",
            "ans": {"$k": {".write": "auth != null && auth.uid == $uid && !data.exists()",
                           ".validate": ands("$k.matches(/^[0-6]$/)", "newData.hasChildren(['i', 't'])", "newData.child('i').isNumber()", "newData.child('i').val() >= 0", "newData.child('i').val() <= 3",
                                            "newData.child('t').isNumber()", "newData.child('t').val() >= 0", "newData.child('t').val() <= 12500")}},
            "left": {".write": "auth != null && auth.uid == $uid", ".validate": "newData.isNumber()"},
        }},
    }},
    "duelQueue": {"$s": {".read": SIGNED, "$uid": {
        ".write": "auth != null && $s.matches(/^[a-z]{3,8}$/) && (auth.uid == $uid || !newData.exists())",
        ".validate": "!newData.exists() || (" + ands("newData.hasChildren(['n', 'at'])", s_max("newData.child('n')", 40), "newData.child('at').isNumber()") + ")",
    }}},
    "duelMatch": {"$uid": {".read": OWNER, ".write": "auth != null", ".validate": "!newData.exists() || (newData.isString() && newData.val().matches(/^[a-z0-9]{6}$/))"}},
    "duelInv": {"$to": {".read": "auth != null && auth.uid == $to", "$rid": {
        ".write": ors(ADMIN, "auth != null && auth.uid == $to && !newData.exists()",
                      ands(SIGNED, "newData.child('from').val() == auth.uid", "root.child('duelRooms/' + $rid + '/host').val() == auth.uid")),
        ".validate": "!newData.exists() || (" + ands("newData.hasChildren(['from', 'fn', 'subj', 'at'])", s_max("newData.child('fn')", 40), "newData.child('subj').val().matches(/^[a-z]{3,8}$/)", "newData.child('at').isNumber()") + ")",
    }}},

    # ----- twins -----
    "twinQueue": {
        ".read": SIGNED,
        "$stage": {
            "$uid": {
                ".write": ors(OWNER, ADMIN, "auth != null && !newData.exists() && data.child('claimedBy').val() == auth.uid"),
                "claimedBy": {".write": "auth != null && (!data.exists() || data.val() == auth.uid) && (!newData.exists() || newData.val() == auth.uid)"},
            },
        },
    },
    "twinOf": {
        ".read": SIGNED,
        "$uid": {".write": ors(OWNER, ADMIN,
                              "auth != null && !data.exists() && newData.isString() && newData.parent().parent().child('twins/' + newData.val() + '/members/' + auth.uid).exists() && newData.parent().parent().child('twins/' + newData.val() + '/members/' + $uid).exists()",
                              "auth != null && !newData.exists() && root.child('twins/' + data.val() + '/members/' + auth.uid).exists()")},
    },
    "twins": {
        ".read": SIGNED,
        "$pid": {".write": ors(ADMIN, "auth != null && (data.exists() ? data.child('members/' + auth.uid).exists() : newData.child('members/' + auth.uid).exists())")},
    },
    # ----- YouTube study rooms: the host runs the room, each student writes only their own rows -----
    "ytRooms": {
        "$rid": {
            ".read": SIGNED,
            ".write": ors(ADMIN, ands(SIGNED, "!data.exists()", "newData.child('meta/host').val() == auth.uid",
                                      "newData.child('members/' + auth.uid).exists()"), ands(YR_HOST, "!newData.exists()")),
            "meta": {
                ".write": YR_HOST,
                ".validate": ands("newData.child('host').val() == (data.exists() ? data.child('host').val() : auth.uid)",
                                  s_max("newData.child('title')", 60), "newData.child('at').isNumber()"),
                "cur": {".validate": "newData.isString() && newData.val().length <= 20"},
                # more seats (cap), a password room (pv, the password's hash is in ytRoomPw) and a pinned lesson video (pin)
                "cap": {".validate": "newData.isNumber() && newData.val() >= 2 && newData.val() <= 40"},
                "pv": {".validate": "newData.val() === true && newData.parent().parent().parent().parent().child('ytRoomPw/' + $rid).exists()"},
                "pin": {".validate": ands("newData.hasChildren(['v'])", s_max("newData.child('v')", 11), "(!newData.child('t').exists() || " + s_max("newData.child('t')", 100) + ")"),
                        "v": {".validate": "true"}, "t": {".validate": "true"}, "$other": {".validate": False}},
            },
            "queue": {"$k": {".write": ors(YR_HOST, ands(SIGNED, YR_MEMBER, "!data.exists()", "newData.child('by').val() == auth.uid"), ands(SIGNED, "!newData.exists()", "data.child('by').val() == auth.uid")), ".validate": "!newData.exists() || (" + s_max("newData.child('v')", 11) + " && newData.child('v').val().matches(/^[A-Za-z0-9_-]{11}$/))",
                             "t": {".validate": s_max("newData", 100)}}},
            "members": {"$uid": {
                ".write": ors(ADMIN, ands(OWNER, "root.child('ytRooms/' + $rid + '/meta').exists()", "!root.child('ytRooms/' + $rid + '/kicked/' + $uid).exists()",
                                          # a password room: joining needs ytRoomJoin/{rid}/{me} (written in the same update) to equal the room's password hash; leaving and staying in are free
                                          ors("!root.child('ytRoomPw/' + $rid).exists()", "data.exists()", "!newData.exists()",
                                              "newData.parent().parent().parent().parent().child('ytRoomJoin/' + $rid + '/' + $uid).val() == root.child('ytRoomPw/' + $rid).val()")),
                              ands(YR_HOST, "!newData.exists()")),
                ".validate": "!newData.exists() || (" + s_max("newData.child('n')", 60) + ")",
            }},
            "kicked": {"$uid": {".write": YR_HOST}},
            "prog": {"$uid": {
                ".write": ors(ands(OWNER, YR_MEMBER_NEW), ands(YR_HOST, "!newData.exists()"), ands(OWNER, "!newData.exists()")),
                ".validate": "!newData.exists() || (newData.child('t').isNumber() && newData.child('d').isNumber() && newData.child('at').isNumber())",
            }},
            "done": {"$uid": {"$k": {".write": ands(OWNER, YR_MEMBER), ".validate": "newData.val() === true"}}},
            "react": {"$uid": {".write": ors(ands(OWNER, YR_MEMBER), ands(OWNER, "!newData.exists()"), ands(YR_HOST, "!newData.exists()")),
                               ".validate": "!newData.exists() || (" + s_max("newData.child('r')", 8) + " && newData.child('at').isNumber())"}},
            "chat": {"$id": {
                ".write": ors(ands(SIGNED, "!data.exists()", "newData.child('u').val() == auth.uid", YR_MEMBER),
                              ands(SIGNED, "!newData.exists()", ors("data.child('u').val() == auth.uid", YR_HOST))),
                ".validate": "!newData.exists() || (" + s_max("newData.child('m')", 200) + " && newData.child('at').isNumber())",
            }},
            # saved marks and notes: صعب / مهم / فهمت / ما فهمت هنا / ملاحظة, each at a second of a video (k = the room's video key, v = the video id).
            # A member writes his own; he (or the host) deletes it.
            "notes": {"$id": {
                ".write": ors(ands(SIGNED, "!data.exists()", "newData.child('u').val() == auth.uid", YR_MEMBER),
                              ands(SIGNED, "!newData.exists()", ors("data.child('u').val() == auth.uid", YR_HOST))),
                ".validate": "!newData.exists() || (" + ands(
                    "newData.hasChildren(['u', 'n', 'k', 's', 'c', 'at'])",
                    "newData.child('c').isString() && newData.child('c').val().matches(/^(q|hard|imp|ok|note|ask|ans)$/)",
                    "newData.child('s').isNumber() && newData.child('s').val() >= 0 && newData.child('s').val() <= 100000",
                    "newData.child('at').isNumber()") + ")",
                "u": {".validate": "newData.isString() && newData.val().length <= 40"},
                "n": {".validate": s_max("newData", 60)},
                "k": {".validate": s_max("newData", 20)},
                "v": {".validate": "newData.isString() && newData.val().matches(/^[A-Za-z0-9_-]{11}$/)"},
                "s": {".validate": "newData.isNumber()"},
                "c": {".validate": "newData.isString()"},
                "x": {".validate": s_max("newData", 300)},
                "p": {".validate": s_max("newData", 20)},
                "at": {".validate": "newData.isNumber()"},
                "$other": {".validate": False},
            }},
            # shared review checklist: a member adds an item, any member ticks it (only d/dn change), the author or host deletes it
            "todo": {"$id": {
                ".write": ors(ands(SIGNED, "!data.exists()", "newData.child('u').val() == auth.uid", YR_MEMBER),
                              ands(SIGNED, YR_MEMBER, "data.exists()", "newData.exists()", "newData.child('x').val() == data.child('x').val()", "newData.child('u').val() == data.child('u').val()"),
                              ands(SIGNED, "!newData.exists()", ors("data.child('u').val() == auth.uid", YR_HOST))),
                ".validate": "!newData.exists() || (" + ands(
                    "newData.hasChildren(['x', 'u', 'n', 'at'])",
                    "newData.child('x').isString() && newData.child('x').val().length >= 1 && newData.child('x').val().length <= 100",
                    "newData.child('at').isNumber()") + ")",
                "u": {".validate": "newData.isString() && newData.val().length <= 40"},
                "n": {".validate": s_max("newData", 60)},
                "d": {".validate": "newData.isBoolean()"},
                "dn": {".validate": s_max("newData", 60)},
                "at": {".validate": "newData.isNumber()"},
                "$other": {".validate": "$other == 'x'"},
            }},
            # who is on the room's voice line: only my own row
            "voice": {"$uid": {
                ".write": ors(ands(OWNER, YR_MEMBER_NEW), ands(OWNER, "!newData.exists()"), ands(YR_HOST, "!newData.exists()")),
                ".validate": "!newData.exists() || (" + ands("newData.hasChildren(['n', 'at'])", s_max("newData.child('n')", 60), "newData.child('at').isNumber()") + ")",
                "n": {".validate": "newData.isString()"}, "s": {".validate": s_max("newData", 30)}, "m": {".validate": "newData.isBoolean()"}, "at": {".validate": "newData.isNumber()"},
                "$other": {".validate": False},
            }},
        },
    },
    # the room voice line's connection messages (read by the receiver only, like the moderators' room)
    "ytSig": {"$rid": {"$to": {
        ".read": "auth != null && $to == auth.uid",
        "$from": {"$k": {
            ".write": ors(ands(SIGNED, "$from == auth.uid", "!data.exists()", "root.child('ytRooms/' + $rid + '/members/' + auth.uid).exists()", "root.child('ytRooms/' + $rid + '/members/' + $to).exists()"),
                          ands(SIGNED, "$to == auth.uid", "!newData.exists()")),
            ".validate": "!newData.exists() || (" + ands("newData.hasChildren(['t', 'd', 'at'])", "newData.child('t').isString() && newData.child('t').val().matches(/^(offer|answer|ice|bye)$/)", "newData.child('d').isString() && newData.child('d').val().length <= 8000", "newData.child('at').isNumber()") + ")",
            "$other": {".validate": "$other == 't' || $other == 'd' || $other == 'at' || $other == 's'"},
        }},
    }}},
    # ----- غرفتنا: the shared 3D study room; the host runs the room, each student writes only their own rows -----
    "rmRooms": {
        "$rid": {
            ".read": SIGNED,
            ".write": ors(ADMIN, ands(SIGNED, "!data.exists()", "newData.child('meta/host').val() == auth.uid", "newData.child('members/' + auth.uid).exists()"), ands(RM_HOST, "!newData.exists()")),
            "meta": {
                ".write": RM_HOST,
                ".validate": ands("newData.child('host').val() == (data.exists() ? data.child('host').val() : auth.uid)", s_max("newData.child('title')", 40), "newData.child('at').isNumber()"),
                "pm": {".validate": "newData.hasChildren(['k', 'e']) && newData.child('k').isString() && newData.child('k').val().matches(/^(f|b)$/) && newData.child('e').isNumber()"},
            },
            "members": {"$uid": {
                ".write": ors(ADMIN, ands(OWNER, "root.child('rmRooms/' + $rid + '/meta').exists()", "!root.child('rmRooms/' + $rid + '/kicked/' + $uid).exists()"), ands(RM_HOST, "!newData.exists()"), ands(OWNER, "!newData.exists()")),
                ".validate": "!newData.exists() || (" + ands("newData.hasChildren(['n', 'c', 's'])", s_max("newData.child('n')", 40), "newData.child('c').isString() && newData.child('c').val().matches(/^[a-z0-9]{2,12}$/)",
                                                            "newData.child('s').isNumber() && newData.child('s').val() >= 0 && newData.child('s').val() <= 7",
                                                            "(!newData.child('st').exists() || (newData.child('st').isString() && newData.child('st').val().matches(/^(s|r|z)$/)))",
                                                            "(!newData.child('at').exists() || newData.child('at').isNumber())",
                                                            "(!newData.child('m').exists() || (newData.child('m').isNumber() && newData.child('m').val() >= 0 && newData.child('m').val() <= 100000))",
                                                            "(!newData.child('j').exists() || newData.child('j').isNumber())",
                                                            "(!newData.child('y').exists() || newData.child('y').val() === true)") + ")",
                "$other": {".validate": "$other == 'n' || $other == 'c' || $other == 's' || $other == 'st' || $other == 'at' || $other == 'm' || $other == 'j' || $other == 'y'"},
            }},
            "kicked": {"$uid": {".write": RM_HOST}},
            "ev": {"$id": {
                ".write": ors(ands(SIGNED, "!data.exists()", "newData.child('u').val() == auth.uid", RM_MEMBER), ands(SIGNED, "!newData.exists()", ors("data.child('u').val() == auth.uid", RM_HOST, "data.child('at').val() < now - 120000"))),
                ".validate": "!newData.exists() || (" + ands("newData.hasChildren(['u', 't', 'at'])", "newData.child('t').isString() && newData.child('t').val().matches(/^(poke|pet|shake|hi|cheer)$/)",
                                                            "newData.child('at').isNumber() && newData.child('at').val() <= now + 60000", "(!newData.child('to').exists() || " + s_max("newData.child('to')", 40) + ")") + ")",
            }},
            "chat": {"$id": {
                ".write": ors(ands(SIGNED, "!data.exists()", "newData.child('u').val() == auth.uid", RM_MEMBER), ands(SIGNED, "!newData.exists()", ors("data.child('u').val() == auth.uid", RM_HOST))),
                ".validate": "!newData.exists() || (" + s_max("newData.child('m')", 160) + " && newData.child('at').isNumber())",
            }},
        },
    },
    "rmInvites": {
        "$to": {
            ".read": "auth != null && auth.uid == $to",
            "$rid": {".write": ors(ADMIN, "auth != null && auth.uid == $to && !newData.exists()",
                                   ands(SIGNED, "newData.child('from').val() == auth.uid", "root.child('rmRooms/' + $rid + '/members/' + auth.uid).exists()"))},
        },
    },
    # minutes studied in the rooms and the chosen character: only the student's own
    "rmMe": {"$uid": {".read": OWNER, ".write": ors(OWNER, ADMIN), ".validate": "!newData.exists() || (" + ands("newData.child('min').isNumber() && newData.child('min').val() >= 0 && newData.child('min').val() <= 10000000", "(!newData.child('c').exists() || (newData.child('c').isString() && newData.child('c').val().matches(/^[a-z0-9]{2,12}$/)))") + ")"}},
    # ----- قطار الدراسة: friends ride one train that moves only while they all study. The host makes it and sets off;
    # each rider writes only their own row; whoever drives moves run/km on, at most 1 km a second (server time) -----
    "trains": {
        "$tid": {
            ".read": SIGNED,
            ".validate": "$tid.matches(/^[0-9]{6}$/)",
            ".write": ors(ADMIN, ands(SIGNED, "!data.exists()", "newData.child('meta/host').val() == auth.uid", "newData.child('members/' + auth.uid).exists()", "!newData.child('run').exists()"),
                          ands(TR_HOST, "!newData.exists()"), ands(SIGNED, "data.exists()", "!newData.exists()", "data.child('meta/at').val() < now - 86400000")),
            "meta": {
                ".write": TR_HOST,
                ".validate": ands("newData.child('host').val() == (data.exists() ? data.child('host').val() : auth.uid)",
                                  "newData.child('r').isString() && newData.child('r').val().matches(/^[a-z]{2,12}$/)",
                                  "newData.child('mins').isNumber() && newData.child('mins').val() >= 10 && newData.child('mins').val() <= 180",
                                  "newData.child('at').isNumber()", "(!newData.child('go').exists() || newData.child('go').isNumber())"),
                "$other": {".validate": "$other == 'host' || $other == 'r' || $other == 'mins' || $other == 'at' || $other == 'go'"},
            },
            "run": {
                ".write": ands(SIGNED, TR_MEMBER, "root.child('trains/' + $tid + '/meta/go').exists()"),
                ".validate": ands("newData.hasChildren(['km', 'at', 'by'])", "newData.child('by').val() == auth.uid", "newData.child('at').val() == now",
                                  "newData.child('km').isNumber() && newData.child('km').val() >= 0 && newData.child('km').val() <= 3000",
                                  "(!data.exists() || (newData.child('km').val() >= data.child('km').val() && newData.child('km').val() <= data.child('km').val() + (now - data.child('at').val()) / 1000 + 1))"),
                "$other": {".validate": "$other == 'km' || $other == 'at' || $other == 'by'"},
            },
            "members": {"$uid": {
                ".write": ors(ADMIN, ands(OWNER, "root.child('trains/' + $tid + '/meta').exists()"), ands(TR_HOST, "!newData.exists()")),
                ".validate": "!newData.exists() || (" + ands("newData.hasChildren(['n', 'car', 'st', 'at'])", s_max("newData.child('n')", 40),
                                                            "newData.child('car').isNumber() && newData.child('car').val() >= 0 && newData.child('car').val() <= 7",
                                                            "newData.child('st').isString() && newData.child('st').val().matches(/^(w|s|p)$/)",
                                                            "newData.child('at').isNumber() && newData.child('at').val() <= now + 60000",
                                                            "(!newData.child('m').exists() || (newData.child('m').isNumber() && newData.child('m').val() >= 0 && newData.child('m').val() <= 1000))") + ")",
                "$other": {".validate": "$other == 'n' || $other == 'car' || $other == 'st' || $other == 'at' || $other == 'm'"},
            }},
        },
    },
    # ----- شارع الشناشيل: friends build their houses side by side. The host makes the street; each neighbour writes
    # only their own row (name, bricks, building now); an empty street can be taken away by anyone (the app keeps
    # a street to 8 people) -----
    "shanStreets": {
        "$sid": {
            ".read": SIGNED,
            ".validate": "$sid.matches(/^[0-9]{6}$/)",
            ".write": ors(ADMIN, ands(SIGNED, "!data.exists()", "newData.child('meta/host').val() == auth.uid", "newData.child('members/' + auth.uid).exists()"),
                          ands(SS_HOST, "!newData.exists()"),
                          ands(SIGNED, "data.exists()", "!newData.exists()", "!data.child('members').exists()")),
            "meta": {
                ".write": SS_HOST,
                ".validate": ands("newData.child('host').val() == (data.exists() ? data.child('host').val() : auth.uid)",
                                  "newData.child('name').isString() && newData.child('name').val().length >= 1 && newData.child('name').val().length <= 30",
                                  "newData.child('at').isNumber()"),
                "$other": {".validate": "$other == 'host' || $other == 'name' || $other == 'at'"},
            },
            "members": {"$uid": {
                ".write": ors(ADMIN, ands(OWNER, "root.child('shanStreets/' + $sid + '/meta').exists()"),
                              ands(SS_HOST, "!newData.exists()")),
                ".validate": "!newData.exists() || (" + ands("newData.hasChildren(['n', 'all', 'on', 'at'])", s_max("newData.child('n')", 40),
                                                            "newData.child('all').isNumber() && newData.child('all').val() >= 0 && newData.child('all').val() <= 1000000",
                                                            "newData.child('on').isBoolean()",
                                                            "newData.child('at').isNumber() && newData.child('at').val() <= now + 60000",
                                                            "(!newData.child('w').exists() || (newData.child('w').isNumber() && newData.child('w').val() >= 0 && newData.child('w').val() <= 100000))",
                                                            "(!newData.child('wb').exists() || (newData.child('wb').isNumber() && newData.child('wb').val() >= 0 && newData.child('wb').val() <= 100000))") + ")",
                "$other": {".validate": "$other == 'n' || $other == 'all' || $other == 'on' || $other == 'at' || $other == 'w' || $other == 'wb'"},
            }},
        },
    },
    # غرفتي's big room: friends study together at one table and write to each other. Anyone signed in
    # may see who is in a room (to join it); only the people inside read its chat. Each writes his own row
    # and his own words; the host takes someone out; the last one out deletes the room.
    "roomHalls": {
        "$hid": {
            ".validate": "$hid.matches(/^[0-9]{6}$/)",
            ".write": ors(ADMIN, ands(SIGNED, "!data.exists()", "newData.child('meta/host').val() == auth.uid", "newData.child('members/' + auth.uid).exists()"),
                          ands(RH_HOST, "!newData.exists()"),
                          ands(SIGNED, "data.exists()", "!newData.exists()", "!data.child('members').exists()")),
            "meta": {
                ".read": SIGNED,
                ".write": RH_HOST,
                ".validate": ands("newData.child('host').val() == (data.exists() ? data.child('host').val() : auth.uid)",
                                  "newData.child('at').isNumber()"),
                "$other": {".validate": "$other == 'host' || $other == 'at'"},
            },
            "members": {
                ".read": SIGNED,
                "$uid": {
                    ".write": ors(ADMIN, ands(OWNER, "root.child('roomHalls/' + $hid + '/meta').exists()"),
                                  ands(RH_HOST, "!newData.exists()")),
                    ".validate": "!newData.exists() || (" + ands("newData.hasChildren(['n', 'k', 'on', 'at'])", s_max("newData.child('n')", 40),
                                                                "newData.child('k').isString() && (newData.child('k').val() == '' || newData.child('k').val().matches(/^[bg][0-9]-[0-9]-[0-9]-[0-9]$/))",
                                                                "newData.child('on').isBoolean()",
                                                                "newData.child('at').isNumber() && newData.child('at').val() <= now + 60000") + ")",
                    "$other": {".validate": "$other == 'n' || $other == 'k' || $other == 'on' || $other == 'at'"},
                },
            },
            "chat": {
                ".read": ors(ADMIN, RH_MEMBER),
                "$id": {
                    ".write": ors(ADMIN,
                                  ands(SIGNED, "!data.exists()", "newData.child('u').val() == auth.uid", RH_MEMBER),
                                  ands(SIGNED, "data.exists()", "!newData.exists()",
                                       ors("data.child('u').val() == auth.uid", RH_HOST, ands(RH_MEMBER, "data.child('at').val() < now - 86400000")))),
                    ".validate": "!newData.exists() || (" + ands("newData.hasChildren(['u', 'n', 'm', 'at'])",
                                                                "newData.child('u').val() == auth.uid", s_max("newData.child('n')", 40),
                                                                s_max("newData.child('m')", 200), "newData.child('m').val().length >= 1",
                                                                "newData.child('at').isNumber() && newData.child('at').val() <= now + 60000 && newData.child('at').val() >= now - 60000") + ")",
                    "$other": {".validate": "$other == 'u' || $other == 'n' || $other == 'm' || $other == 'at'"},
                },
            },
            "$other": {".validate": False},
        },
    },
    # a password room: ytRoomPw/{rid} = the SHA-256 (hex) of "rid:password", readable only by the members; ytRoomJoin/{rid}/{uid} = the proof a joiner brings
    "ytRoomPw": {"$rid": {
        ".read": ors(ADMIN, ands(SIGNED, "root.child('ytRooms/' + $rid + '/members/' + auth.uid).exists()")),
        ".write": ors(ADMIN,
                      ands(SIGNED, "newData.exists()", "!data.exists()", "newData.parent().parent().child('ytRooms/' + $rid + '/meta/host').val() == auth.uid",
                           "newData.parent().parent().child('ytRooms/' + $rid + '/meta/pv').val() === true"),
                      ands(SIGNED, "root.child('ytRooms/' + $rid + '/meta/host').val() == auth.uid", "!newData.exists()")),
        ".validate": "!newData.exists() || (newData.isString() && newData.val().matches(/^[a-f0-9]{64}$/))",
    }},
    "ytRoomJoin": {"$rid": {"$uid": {".read": OWNER, ".write": OWNER, ".validate": "!newData.exists() || (newData.isString() && newData.val().matches(/^[a-f0-9]{64}$/))"}}},
    "ytInvites": {
        "$to": {
            ".read": "auth != null && auth.uid == $to",
            "$rid": {".write": ors(ADMIN, "auth != null && auth.uid == $to && !newData.exists()",
                                   ands(SIGNED, "newData.child('from').val() == auth.uid", "root.child('ytRooms/' + $rid + '/members/' + auth.uid).exists()"))},
        },
    },
    # ----- voice calls in messages: the ring goes to the callee's box, the call's signalling
    # (offer/answer/network candidates, never the audio itself) sits under the pair's chat id -----
    "callRing": {
        "$to": {
            ".read": "auth != null && auth.uid == $to",
            "$from": {
                ".write": ors(ADMIN, ands("auth != null && auth.uid == $from", "$from != $to",
                                          "(!newData.exists() || !root.child('blockedUsers/' + $to + '/' + $from).exists())"),
                              "auth != null && auth.uid == $to && !newData.exists()"),
                ".validate": "!newData.exists() || (" + ands(s_max("newData.child('id')", 40), s_max("newData.child('n')", 60),
                                                            "newData.child('at').isNumber()", "newData.child('at').val() <= now + 60000") + ")",
                "a": {".validate": s_max("newData", 600)},
            },
        },
    },
    "calls": {
        "$chat": {
            ".read": "auth != null && ($chat.beginsWith(auth.uid + '_') || $chat.endsWith('_' + auth.uid))",
            ".write": ors(ADMIN, "auth != null && ($chat.beginsWith(auth.uid + '_') || $chat.endsWith('_' + auth.uid))"),
            ".validate": "!newData.exists() || (" + ands(s_max("newData.child('id')", 40), "newData.child('from').isString()", "newData.child('to').isString()",
                                                        "$chat == newData.child('from').val() + '_' + newData.child('to').val() || $chat == newData.child('to').val() + '_' + newData.child('from').val()") + ")",
            "offer": {"sdp": {".validate": s_max("newData", 20000)}},
            "answer": {"sdp": {".validate": s_max("newData", 20000)}},
            "oc": {"$k": {"candidate": {".validate": s_max("newData", 1000)}}},
            "ac": {"$k": {"candidate": {".validate": s_max("newData", 1000)}}},
        },
    },

    # ----- forum -----
    "forumThreads": {
        ".read": True,
        "$id": {
            ".write": ors(ADMIN, ands(BANP, "!newData.exists()"), "auth != null && (data.exists() ? data.child('authorUid').val() == auth.uid : newData.child('authorUid').val() == auth.uid)"),
            ".validate": "!newData.exists() || (" + ands(
                "(!newData.child('body').exists() || " + s_max("newData.child('body')", 3000) + ")",
                "(!newData.child('title').exists() || " + s_max("newData.child('title')", 150) + ")",
                "(!newData.child('imageUrl').exists() || " + s_max("newData.child('imageUrl')", 600000) + ")",
                "(!newData.child('subject').exists() || " + s_max("newData.child('subject')", 20) + ")",
                "(!newData.child('kind').exists() || newData.child('kind').val() == 'q' || newData.child('kind').val() == 'chat' || newData.child('kind').val() == 'tip')",
                "(!newData.child('authorGov').exists() || " + s_max("newData.child('authorGov')", 30) + ")",
                "(!newData.child('best').exists() || newData.child('best').isNumber())") + ")",
            "answersCount": {".write": SIGNED, ".validate": counter()},
            "likes": {"$uid": {".write": OWNER}},
        },
    },
    "forumAnswers": {
        ".read": True,
        "$t": {".write": ands(BANP, "!newData.exists()"), "$id": {
            ".write": ors(ADMIN, ands(BANP, "!newData.exists()"), "auth != null && (data.exists() ? data.child('authorUid').val() == auth.uid : newData.child('authorUid').val() == auth.uid)"),
            ".validate": "!newData.exists() || (" + ands(s_max("newData.child('body')", 2000), "(!newData.child('authorGov').exists() || " + s_max("newData.child('authorGov')", 30) + ")") + ")",
            # a "helpful" vote on someone's answer: each student writes only their own mark
            "likes": {"$uid": {".write": OWNER}},
        }},
    },

    # ----- forest, governorate war, golden hour, dreams, polls -----
    "forest": {
        ".read": True,
        "govs": {"$g": {".write": SIGNED, ".validate": ors(ADMIN, COMMSP, ands(
            "newData.child('t').isNumber()", "newData.child('t').val() == (data.child('t').exists() ? data.child('t').val() : 0) + 1",
            "newData.child('m').isNumber()", "newData.child('m').val() >= (data.child('m').exists() ? data.child('m').val() : 0)",
            "newData.child('m').val() <= (data.child('m').exists() ? data.child('m').val() : 0) + 90"))}},
        "gold": {"$g": {"$i": {".write": SIGNED, ".validate": ors(ADMIN, "newData.val() === true")}}},
        "last": {".write": SIGNED, ".validate": ors(ADMIN, "newData.hasChildren(['g', 'm', 'at']) && newData.child('m').isNumber() && newData.child('m').val() <= 90 && newData.child('u').val() == auth.uid")},
    },
    "govWar": {
        ".read": True,
        "$wk": {"$g": {".write": SIGNED, ".validate": ors(ADMIN, COMMSP, ands(
            "newData.child('sessions').val() == (data.child('sessions').exists() ? data.child('sessions').val() : 0) + 1",
            "newData.child('minutes').isNumber()", "newData.child('minutes').val() >= (data.child('minutes').exists() ? data.child('minutes').val() : 0)",
            "newData.child('minutes').val() <= (data.child('minutes').exists() ? data.child('minutes').val() : 0) + 90"))}},
    },
    "golden": {".read": True, "$day": {"n": {".write": SIGNED, ".validate": counter()}}},
    "dreams": {
        ".read": True,
        "$id": {
            ".write": ors(ADMIN, ands(ors(COMMP, BANP), "data.exists()", "!newData.exists()"), "auth != null && (data.exists() ? data.child('o').val() == auth.uid && !newData.exists() : newData.child('o').val() == auth.uid)"),
            ".validate": "!newData.exists() || (newData.child('t').isString() && newData.child('t').val().length <= 120)",
            "amen": {".write": True, ".validate": counter()},
        },
    },
    "polls": {".read": True, ".write": ADMIN, "$pid": {".write": COMMP, "counts": {"$i": {".write": True, ".validate": counter()}}}},
    "pollVotes": {"$pid": {"$voter": {".read": True, ".write": "!data.exists() && ($voter.beginsWith('d_') || (auth != null && auth.uid == $voter))", ".validate": "newData.isNumber()"}}},

    # ----- invites: a new student who came through a friend's link writes refJoin/{friend}/{me} once
    # (can't name themselves); only the friend (and the admin) can read the list, to count who joined.
    "refJoin": {"$ref": {".read": ors("auth != null && auth.uid == $ref", ADMIN),
                         "$me": {".write": "auth != null && auth.uid == $me && $ref != $me && !data.exists()", ".validate": "newData.isNumber()"}}},

    # ----- the students' map: each student's governorate and today's mood, and reactions that
    # float up from a governorate for a moment. A reaction comes from the sender's own
    # governorate, at most one every 2.5 seconds (studentMap/{uid}/r moves on in the same write),
    # and anyone may clear reactions older than a minute.
    "studentMap": {
        ".read": SIGNED,
        "$uid": {
            ".write": ors(OWNER, ADMIN),
            ".validate": "newData.hasChildren(['g', 't'])",
            "g": {".validate": "newData.isString() && newData.val().matches(" + GOV_RE + ")"},
            "t": {".validate": "newData.isNumber() && newData.val() <= now + 60000"},
            "m": {".validate": "newData.isString() && newData.val().matches(/^(happy|ok|tired|stress)$/)"},
            "d": {".validate": "newData.isString() && newData.val().matches(/^[0-9]{4}-[0-9]{2}-[0-9]{2}$/)"},
            "r": {".validate": "newData.val() === now && (!data.exists() || now - data.val() >= 2500)"},
            "$other": {".validate": False},
        },
    },
    "mapReacts": {
        ".read": SIGNED,
        ".indexOn": ["t"],
        "$k": {
            ".write": ors(ADMIN, ands(SIGNED, "!data.exists()", "newData.child('u').val() == auth.uid"),
                          ands(SIGNED, "!newData.exists()", "data.child('t').val() < now - 60000")),
            ".validate": "!newData.exists() || (" + ands(
                "newData.hasChildren(['u', 'g', 'e', 't'])",
                "newData.child('t').val() === now",
                "newData.child('e').isString() && newData.child('e').val().matches(/^(heart|laugh|fire|party|sad|angry|tired|support)$/)",
                "newData.child('g').val() === newData.parent().parent().child('studentMap/' + auth.uid + '/g').val()",
                "newData.parent().parent().child('studentMap/' + auth.uid + '/r').val() === now") + ")",
            "$other": {".validate": "$other == 'u' || $other == 'g' || $other == 'e' || $other == 't'"},
        },
    },

    # ----- study places: students suggest (spotsPending), the admin approves into spots; ratings,
    # and who is studying at a place now (each student writes only their own row) -----
    "spots": {".read": True, ".write": ADMIN, ".indexOn": ["g"], "$id": dict(SPOT, **{".write": STUDYP})},
    "spotImgs": {".read": True, ".write": ADMIN, "$id": {".write": STUDYP, ".validate": s_max("newData", 400000)}},
    "spotsPending": {
        ".read": STUDYP,
        "$id": {
            ".read": ors(ADMIN, "auth != null && data.child('by').val() == auth.uid"),
            ".write": ors(ADMIN, ands(STUDYP, "!newData.exists()"), ands(SIGNED, "!data.exists()", "newData.child('by').val() == auth.uid")),
            ".validate": "!newData.exists() || " + SPOT_OK,
            **SPOT_FIELDS,
        },
    },
    "spotsPendingImgs": {"$id": {
        ".read": ors(ADMIN, STUDYP),
        ".write": ors(ADMIN, ands(STUDYP, "!newData.exists()"), ands(SIGNED, "!data.exists()", "newData.parent().parent().child('spotsPending/' + $id + '/by').val() == auth.uid")),
        ".validate": "!newData.exists() || (" + s_max("newData", 400000) + ")",
    }},
    "spotRates": {".read": True, "$sid": {".write": ands(STUDYP, "!newData.exists()"), "$uid": {
        ".write": ors(OWNER, ADMIN),
        ".validate": "!newData.exists() || (" + ands("root.child('spots/' + $sid).exists()", "newData.child('s').isNumber()",
                                                      "newData.child('s').val() >= 1", "newData.child('s').val() <= 5",
                                                      "newData.child('at').val() == now", s_max("newData.child('n')", 40)) + ")",
        "c": {".validate": s_max("newData", 200)},
    }}},
    "spotHere": {".read": True, "$sid": {".write": ands(STUDYP, "!newData.exists()"), "$uid": {
        ".write": ors(OWNER, ADMIN),
        ".validate": "!newData.exists() || (" + ands("root.child('spots/' + $sid).exists()", "newData.child('t').val() == now", s_max("newData.child('n')", 40)) + ")",
    }}},

    # ----- فضفضة: anonymous venting. Posts and replies carry no name or governorate; who wrote
    # them is kept apart (ventOwners, ventReplyOwners), readable by the admin only: the community moderator
    # deletes posts without ever learning who wrote one (the alerts come from the Worker without the writer, mode
    # modlist), and can't remove those records either. One post
    # every 5 minutes and one reply every 15 seconds; the worst words are refused here too.
    "vent": {".read": SIGNED, ".indexOn": ["at"], "$id": {
        ".write": ors(ADMIN,
                      ands(SIGNED, "!data.exists()", VENT_OK_USER,
                           "newData.parent().parent().child('ventOwners/' + $id).val() == auth.uid",
                           "newData.parent().parent().child('ventLast/' + auth.uid).val() == now"),
                      ands(SIGNED, "!newData.exists()", "root.child('ventOwners/' + $id).val() == auth.uid"),
                      ands(ors(MODP('delVent'), COMMP), "data.exists()", "!newData.exists()")),
        ".validate": "!newData.exists() || (" + ands("newData.hasChildren(['tx', 'm', 'at'])", "newData.child('at').val() == now") + ")",
        "tx": {".validate": "newData.isString() && newData.val().length >= 3 && newData.val().length <= 400 && !newData.val().matches(" + VENT_BAD + ")"},
        "m": {".validate": "newData.isString() && newData.val().matches(/^(sad|worry|tired|upset|hope|lost)$/)"},
        "at": {".validate": "newData.isNumber()"},
        "$other": {".validate": False},
    }},
    "ventOwners": {"$id": {".write": ors(ADMIN, ands(SIGNED, "!data.exists()", "newData.val() == auth.uid"),
                                                          ands(SIGNED, "!newData.exists()", "data.val() == auth.uid"))}},
    "ventLast": {"$uid": {".read": ors(OWNER, ADMIN), ".write": OWNER, ".validate": "newData.val() == now && (!data.exists() || now - data.val() >= 300000)"}},
    "ventReplies": {".read": SIGNED, "$pid": {".write": ors(ADMIN, ands(ors(MODP('delVent'), COMMP), "!newData.exists()")), "$rid": {
        ".write": ors(ADMIN, ands(ors(MODP('delVent'), COMMP), "data.exists()", "!newData.exists()"), ands(SIGNED, "!data.exists()", VENT_OK_USER, "root.child('vent/' + $pid).exists()",
                                  "newData.parent().parent().parent().child('ventReplyOwners/' + $pid + '/' + $rid).val() == auth.uid",
                                  "newData.parent().parent().parent().child('ventLastR/' + auth.uid).val() == now")),
        ".validate": "!newData.exists() || (" + ands("newData.child('at').val() == now",
                                                      ors("newData.child('k').isString() && newData.child('k').val().matches(/^[smd][1-9]$/)",
                                                          "newData.child('tx').isString() && newData.child('tx').val().length >= 2 && newData.child('tx').val().length <= 200 && !newData.child('tx').val().matches(" + VENT_BAD + ")")) + ")",
        "$other": {".validate": "$other == 'k' || $other == 'tx' || $other == 'at'"},
    }}},
    "ventReplyOwners": {"$pid": {"$rid": {".read": ADMIN, ".write": ors(ADMIN, ands(SIGNED, "!data.exists()", "newData.val() == auth.uid"))}}},
    "ventLastR": {"$uid": {".read": ors(OWNER, ADMIN), ".write": OWNER, ".validate": "newData.val() == now && (!data.exists() || now - data.val() >= 15000)"}},
    # one reaction and one report per student per post; the counters move by one with them
    "ventReactOwners": {"$pid": {"$uid": {".read": ors(OWNER, ADMIN), ".write": ors(ADMIN, ands(OWNER, "!data.exists()")),
                                          ".validate": "newData.isString() && newData.val().matches(/^(hug|power|pray)$/)"}}},
    "ventReports": {"$pid": {".write": ors(ADMIN, ands(COMMP, "!newData.exists()")), "$uid": {".read": ors(OWNER, ADMIN), ".write": ors(ADMIN, ands(OWNER, "!data.exists()")), ".validate": "newData.val() === true"}}},
    "ventCount": {".read": SIGNED, "$pid": {".write": ors(ADMIN, VENT_GONE, ands(COMMP, "newData.exists()", "!newData.child('rep').exists()")), "$k": {
        ".write": SIGNED,
        ".validate": ors(ADMIN, ands("newData.isNumber()", "newData.val() == (data.exists() ? data.val() : 0) + 1", ors(
            ands("$k.matches(/^(hug|power|pray)$/)", "!root.child('ventReactOwners/' + $pid + '/' + auth.uid).exists()",
                 "newData.parent().parent().parent().child('ventReactOwners/' + $pid + '/' + auth.uid).val() == $k"),
            ands("$k == 'rep'", "!root.child('ventReports/' + $pid + '/' + auth.uid).exists()",
                 "newData.parent().parent().parent().child('ventReports/' + $pid + '/' + auth.uid).val() === true"),
            ands("$k == 'rc'", "newData.parent().parent().parent().child('ventLastR/' + auth.uid).val() == now")))),
    }}},
    # what the filter stopped (or a post that sounds like the student may hurt themselves)
    "ventAlerts": {"$id": {
        ".write": ors(ADMIN, ands(COMMP, "!newData.exists()"), ands(SIGNED, "!data.exists()", "newData.child('u').val() == auth.uid")),
        ".validate": "!newData.exists() || (" + ands("newData.child('at').val() == now", s_max("newData.child('tx')", 500),
                                                      "newData.child('kind').isString() && newData.child('kind').val().matches(/^(bad|sex|danger)$/)") + ")",
    }},
    "ventBan": {"$uid": {".read": ors(OWNER, ADMIN), ".write": ADMIN}},

    # ----- صندوق الأفكار: students suggest features and vote; the admin sets the status and
    # answers. One idea every 10 minutes; one vote per student, the count moves with it. -----
    "ideas": {".read": SIGNED, ".indexOn": ["v", "at"], "$id": {
        ".write": ors(ADMIN,
                      ands(SIGNED, "!data.exists()", "newData.child('by').val() == auth.uid",
                           "newData.parent().parent().child('ideaLast/' + auth.uid).val() == now"),
                      ands(SIGNED, "!newData.exists()", "data.child('by').val() == auth.uid", "data.child('st').val() == 'new'"),
                      ands(ors(COMMP, BANP), "data.exists()", "!newData.exists()")),
        ".validate": "!newData.exists() || data.exists() || (" + ands(
            "newData.hasChildren(['t', 'c', 'by', 'n', 'st', 'v', 'at'])", "newData.child('st').val() == 'new'",
            "newData.child('v').val() == 0", "newData.child('at').val() == now") + ")",
        "t": {".validate": "newData.isString() && newData.val().length >= 5 && newData.val().length <= 80 && !newData.val().matches(" + VENT_BAD + ")"},
        "d": {".validate": "newData.isString() && newData.val().length <= 400 && !newData.val().matches(" + VENT_BAD + ")"},
        "c": {".validate": "newData.isString() && newData.val().matches(/^(study|play|look|store|other)$/)"},
        "n": {".validate": "newData.isString() && newData.val().length <= 30"},
        "by": {".validate": "newData.isString()"},
        "st": {".write": ands(COMMP, "root.child('ideas/' + $id).exists()", "newData.exists()"), ".validate": "newData.isString() && newData.val().matches(/^(new|review|doing|done|no)$/)"},
        "r": {".write": ands(COMMP, "root.child('ideas/' + $id).exists()"), ".validate": "newData.isString() && newData.val().length <= 300"},
        "paid": {".validate": "newData.isBoolean()"},
        "at": {".validate": "newData.isNumber()"},
        "v": {
            ".write": SIGNED,
            ".validate": ors(ADMIN, ands("newData.isNumber()", ors(
                ands("!root.child('ideas/' + $id).exists()", "newData.val() == 0"),
                ands("newData.val() == (data.exists() ? data.val() : 0) + 1",
                     "!root.child('ideaVotes/' + $id + '/' + auth.uid).exists()",
                     "newData.parent().parent().parent().child('ideaVotes/' + $id + '/' + auth.uid).val() === true"),
                ands("data.exists()", "newData.val() == data.val() - 1",
                     "root.child('ideaVotes/' + $id + '/' + auth.uid).exists()",
                     "!newData.parent().parent().parent().child('ideaVotes/' + $id + '/' + auth.uid).exists()")))),
        },
        "$other": {".validate": False},
    }},
    "ideaVotes": {"$id": {".write": ors(ADMIN, ands(ors(COMMP, BANP), "!newData.exists()", "!newData.parent().parent().child('ideas/' + $id).exists()")), "$uid": {".read": ors(OWNER, ADMIN), ".write": OWNER,
                                                    ".validate": "newData.val() === true && root.child('ideas/' + $id).exists()"}}},
    "ideaMine": {"$uid": {".read": OWNER, ".write": ors(OWNER, ADMIN)}},
    "ideaLast": {"$uid": {".read": ors(OWNER, ADMIN), ".write": OWNER, ".validate": "newData.val() == now && (!data.exists() || now - data.val() >= 600000)"}},

    # ----- شكاوي ومشاكل: a student reports a bug, a problem or a complaint (text, an optional small photo, an optional phone).
    # complaints/{uid}/{id}: the student creates their own (once, one every 5 minutes) and reads them back with the admin's
    # answer; only the admin reads all of them. A moderator of the community section gets them from the Worker without the phone and the
    # picture (mode modlist), and changes only the status and the reply. -----
    "complaints": {"$uid": {".read": OWNER, ".write": ands(OWNER, "!newData.exists()"), "$id": {
        ".write": ors(ADMIN, ands(OWNER, "!data.exists()", "newData.child('at').val() == now",
                                  "newData.parent().parent().parent().child('complaintLast/' + auth.uid).val() == now"),
                      ands(OWNER, "!newData.exists()")),
        ".validate": "!newData.exists() || data.exists() || (" + ands(
            "newData.hasChildren(['uid', 'k', 't', 'st', 'at'])", "newData.child('uid').val() == $uid", "newData.child('st').val() == 'new'") + ")",
        "uid": {".validate": "newData.isString()"},
        "k": {".validate": "newData.isString() && newData.val().matches(/^(bug|problem|complaint)$/)"},
        "t": {".validate": "newData.isString() && newData.val().length >= 10 && newData.val().length <= 1000"},
        "ph": {".validate": "newData.isString() && newData.val().length <= 20"},
        "img": {".validate": "newData.isString() && newData.val().length <= 120000 && newData.val().matches(/^data:image\\/jpeg;base64,/)"},
        "n": {".validate": "newData.isString() && newData.val().length <= 80"},
        "s": {".validate": "newData.isString() && newData.val().length <= 12"},
        "ver": {".validate": "newData.isString() && newData.val().length <= 40"},
        "dev": {".validate": "newData.isString() && newData.val().length <= 160"},
        "view": {".validate": "newData.isString() && newData.val().length <= 40"},
        "st": {".write": ands(COMMP, "data.parent().exists()", "newData.exists()"), ".validate": "newData.isString() && newData.val().matches(/^(new|seen|fixed|closed)$/)"},
        "r": {".write": ands(COMMP, "data.parent().exists()"), ".validate": "newData.isString() && newData.val().length <= 500"},
        "at": {".validate": "newData.isNumber()"},
        "$other": {".validate": False},
    }}},
    "complaintLast": {"$uid": {".read": ors(OWNER, ADMIN), ".write": OWNER, ".validate": "newData.val() == now && (!data.exists() || now - data.val() >= 300000)"}},

    # ----- طلب إضافة قناة (تلكرام أو يوتيوب): a student sends the channel's link, the admin approves or refuses it from the panel.
    # chanReq/{uid}/{id}: the student creates their own (one every 2 minutes) and reads the answer back; only the admin reads all of them. -----
    "chanReq": {".read": ADMIN, "$uid": {".read": OWNER, ".write": ands(OWNER, "!newData.exists()"), "$id": {
        ".write": ors(ADMIN, ands(OWNER, "!data.exists()", "newData.child('at').val() == now",
                                  "newData.parent().parent().parent().child('chanReqLast/' + auth.uid).val() == now"),
                      ands(OWNER, "!newData.exists()")),
        ".validate": "!newData.exists() || data.exists() || (" + ands(
            "newData.hasChildren(['uid', 'k', 'l', 'st', 'at'])", "newData.child('uid').val() == $uid", "newData.child('st').val() == 'new'") + ")",
        "uid": {".validate": "newData.isString()"},
        "k": {".validate": "newData.isString() && newData.val().matches(/^(tg|yt)$/)"},
        "l": {".validate": "newData.isString() && newData.val().length >= 4 && newData.val().length <= 150"},
        "n": {".validate": "newData.isString() && newData.val().length <= 80"},
        "s": {".validate": "newData.isString() && newData.val().length <= 12"},
        "st": {".validate": "newData.isString() && newData.val().matches(/^(new|ok|no)$/)"},
        "r": {".validate": "newData.isString() && newData.val().length <= 200"},
        "at": {".validate": "newData.isNumber()"},
        "$other": {".validate": False},
    }}},
    # ----- نسخة سحابية لدفتر الملاحظات: noteBackup/{uid}/{noteId} = the notebook packed into one string (gzip + base64), private to its owner -----
    "noteBackup": {"$uid": {".read": OWNER, ".write": ands(OWNER, "!newData.exists()"), "$id": {
        ".write": OWNER,
        ".validate": "!newData.exists() || (newData.hasChildren(['t', 'ts', 'd']) && $id.length <= 24)",
        "t": {".validate": "newData.isString() && newData.val().length <= 60"},
        "ts": {".validate": "newData.isNumber()"},
        "pg": {".validate": "newData.isNumber() && newData.val() >= 1 && newData.val() <= 200"},
        "d": {".validate": "newData.isString() && newData.val().length <= 1500000"},
        "$other": {".validate": False},
    }}},

    "chanReqLast": {"$uid": {".read": ors(OWNER, ADMIN), ".write": OWNER, ".validate": "newData.val() == now && (!data.exists() || now - data.val() >= 120000)"}},

    # ----- رحلة الطالب الجوية. A flight is only its start (server time), its length and two places: the plane's place at any
    # moment is worked out on every phone from those, so nothing is written while it flies.
    #   flightActive/{uid}  the student's own running flight (private), one at a time, one every 30 seconds
    #   flightOwners/{fid}  who made a shared flight (private; the public record has no uid, only an anonymous number)
    #   flightGrid/{cell}/{fid}  the public, anonymous, coarse record of a shared flight, written in every 4-degree cell its route crosses
    #   flightHistory/{uid}/{fid}  the student's finished flights (for "my flights" and the replay)
    # The places are rounded on the phone before they are saved (see js/flightmath.js: coarse). -----
    "flightLast": {"$uid": {".read": ors(OWNER, ADMIN), ".write": OWNER, ".validate": "newData.val() == now"}},
    "flightActive": {"$uid": {
        ".read": ors(OWNER, ADMIN),
        ".write": ors(ADMIN, ands(OWNER, "!newData.exists()"),
                      ands(OWNER, "newData.child('s').val() == now",
                           "(!data.exists() || data.child('s').val() + data.child('du').val() < now)",
                           "(!root.child('flightLast/' + $uid).exists() || now - root.child('flightLast/' + $uid).val() >= 30000)",
                           "newData.parent().parent().child('flightLast/' + $uid).val() == now")),
        ".validate": "!newData.exists() || newData.hasChildren(['f', 's', 'du', 'oa', 'oo', 'da', 'do', 'on', 'dn', 'sty', 'sh'])",
        "f": {".validate": "newData.isString() && newData.val().matches(/^[a-z0-9]{8,16}$/)"},
        "s": {".validate": "newData.isNumber()"},
        "du": {".validate": "newData.isNumber() && newData.val() >= 60000 && newData.val() <= 43200000"},
        "oa": {".validate": "newData.isNumber() && newData.val() >= -90 && newData.val() <= 90"},
        "oo": {".validate": "newData.isNumber() && newData.val() >= -180 && newData.val() <= 180"},
        "da": {".validate": "newData.isNumber() && newData.val() >= -90 && newData.val() <= 90"},
        "do": {".validate": "newData.isNumber() && newData.val() >= -180 && newData.val() <= 180"},
        "on": {".validate": "newData.isString() && newData.val().length <= 40"},
        "dn": {".validate": "newData.isString() && newData.val().length <= 40"},
        "sty": {".validate": "newData.isString() && newData.val().matches(/^(modern|classic|minimal)$/)"},
        "sh": {".validate": "newData.isBoolean()"},
        "$other": {".validate": False},
    }},
    "flightOwners": {"$fid": {
        ".read": ors(ADMIN, "data.val() == auth.uid"),
        ".write": ors(ADMIN,
                      ands(SIGNED, "!data.exists()", "newData.val() == auth.uid", "newData.parent().parent().child('flightActive/' + auth.uid + '/f').val() == $fid"),
                      ands(SIGNED, "!newData.exists()", "data.val() == auth.uid")),
        ".validate": "!newData.exists() || (newData.isString() && $fid.matches(/^[a-z0-9]{8,16}$/))",
    }},
    "flightGrid": {"$cell": {
        ".read": SIGNED, ".indexOn": ["s"],
        ".validate": "$cell.matches(/^[0-9]{1,2}_[0-9]{1,2}$/)",
        "$fid": {
            ".write": ors(ADMIN,
                          ands(SIGNED, "!data.exists()", "newData.parent().parent().parent().child('flightOwners/' + $fid).val() == auth.uid",
                               "newData.parent().parent().parent().child('flightActive/' + auth.uid + '/s').val() == newData.child('s').val()",
                               "newData.parent().parent().parent().child('flightActive/' + auth.uid + '/du').val() == newData.child('du').val()"),
                          ands(SIGNED, "!newData.exists()", "root.child('flightOwners/' + $fid).val() == auth.uid"),
                          ands(SIGNED, "!newData.exists()", "data.child('s').val() + data.child('du').val() < now - 3600000")),
            ".validate": "!newData.exists() || newData.hasChildren(['oa', 'oo', 'da', 'do', 'on', 'dn', 's', 'du', 'sty', 'n'])",
            "oa": {".validate": "newData.isNumber() && newData.val() >= -90 && newData.val() <= 90"},
            "oo": {".validate": "newData.isNumber() && newData.val() >= -180 && newData.val() <= 180"},
            "da": {".validate": "newData.isNumber() && newData.val() >= -90 && newData.val() <= 90"},
            "do": {".validate": "newData.isNumber() && newData.val() >= -180 && newData.val() <= 180"},
            "on": {".validate": "newData.isString() && newData.val().length <= 40"},
            "dn": {".validate": "newData.isString() && newData.val().length <= 40"},
            "s": {".validate": "newData.isNumber()"},
            "du": {".validate": "newData.isNumber() && newData.val() >= 60000 && newData.val() <= 43200000"},
            "sty": {".validate": "newData.isString() && newData.val().matches(/^(modern|classic|minimal)$/)"},
            "n": {".validate": "newData.isNumber() && newData.val() >= 100 && newData.val() <= 999"},
            "$other": {".validate": False},
        },
    }},
    "flightHistory": {"$uid": {".read": ors(OWNER, ADMIN), ".write": ands(OWNER, "!newData.exists()"), "$fid": {
        ".write": ors(ADMIN, ands(OWNER, "!data.exists()"), ands(OWNER, "!newData.exists()")),
        ".validate": "!newData.exists() || newData.hasChildren(['oa', 'oo', 'da', 'do', 'on', 'dn', 's', 'du', 'dist', 'st'])",
        "oa": {".validate": "newData.isNumber() && newData.val() >= -90 && newData.val() <= 90"},
        "oo": {".validate": "newData.isNumber() && newData.val() >= -180 && newData.val() <= 180"},
        "da": {".validate": "newData.isNumber() && newData.val() >= -90 && newData.val() <= 90"},
        "do": {".validate": "newData.isNumber() && newData.val() >= -180 && newData.val() <= 180"},
        "on": {".validate": "newData.isString() && newData.val().length <= 40"},
        "dn": {".validate": "newData.isString() && newData.val().length <= 40"},
        "s": {".validate": "newData.isNumber()"},
        "du": {".validate": "newData.isNumber() && newData.val() >= 0 && newData.val() <= 43200000"},
        "dist": {".validate": "newData.isNumber() && newData.val() >= 0 && newData.val() <= 25000"},
        "st": {".validate": "newData.isString() && newData.val().matches(/^(done|cancel)$/)"},
        "sty": {".validate": "newData.isString() && newData.val().matches(/^(modern|classic|minimal)$/)"},
        "sh": {".validate": "newData.isBoolean()"},
        "el": {".validate": "newData.isNumber() && newData.val() >= 0 && newData.val() <= 43200000"},
        "$other": {".validate": False},
    }}},

    # studyLog/{uid}/{id}: جلساتي, one line per study session from any timer (flutter_app
    # lib/data/study_log.dart), with the subject when one was picked. Only the student and the admin read it. Lines are only added (never
    # changed); the student can delete them, or the whole log (account deletion). A line can't
    # claim more minutes than the time between its start and end, nor end in the future.
    "studyLog": {"$uid": {".indexOn": ["e"], ".read": ors(OWNER, ADMIN, CHEATP), ".write": ors(ADMIN, ands(OWNER, "!newData.exists()")), "$id": {
        ".write": ors(ADMIN, ands(OWNER, "!data.exists()"), ands(OWNER, "!newData.exists()")),
        ".validate": "!newData.exists() || (" + ands(
            "$id.matches(/^[a-z0-9]{10,24}$/)",
            "newData.hasChildren(['k', 's', 'e', 'm', 'p'])",
            "newData.child('e').val() <= now + 60000",
            # written when the session ends (or soon after, when the phone was offline): no made-up old days
            "newData.child('e').val() >= now - 172800000",
            "newData.child('e').val() - newData.child('s').val() >= newData.child('m').val() * 60000",
            "newData.child('e').val() - newData.child('s').val() <= 86400000") + ")",
        "k": {".validate": "newData.isString() && newData.val().matches(/^[a-z]{2,12}$/)"},
        "s": {".validate": "newData.isNumber()"},
        "e": {".validate": "newData.isNumber()"},
        "m": {".validate": "newData.isNumber() && newData.val() >= 1 && newData.val() <= 720"},
        "p": {".validate": "newData.isNumber() && newData.val() >= 0 && newData.val() <= 10000"},
        # the subject the student picked for the session (optional, 1-40 letters)
        "sub": {".validate": s_max("newData", 40) + " && newData.val().length >= 1"},
        "$other": {".validate": False},
    }}},

    # ----- usage numbers and error reports (also before signing in) -----
    # anyone (signed in or not) pings with these fields only, each small
    "devices": {"$id": {
        ".write": True,
        ".validate": "$id.length <= 64 && newData.hasChildren(['last']) && newData.child('last').isNumber()",
        "gov": {".validate": s_max("newData", 30)}, "push": {".validate": s_max("newData", 12)}, "app": {".validate": s_max("newData", 10)},
        "installed": {".validate": "newData.isBoolean()"}, "member": {".validate": "newData.isNumber()"}, "last": {".validate": "newData.isNumber()"},
        "$other": {".validate": False},
    }},
    "stats": {
        "daily": {"$d": {"opens": {".read": True, ".write": True, ".validate": counter()}}},
        # how many signed-in students opened a section of the app that day (each adds 1 once a day); only the panel reads it
        "sec": {"$d": {"$k": {
            ".write": ands(SIGNED, "newData.exists()"),
            ".validate": ands("$d.matches(/^20[0-9]{2}-[0-9]{2}-[0-9]{2}$/)", "$k.length <= 40", counter()),
        }}},
    },
    # بنك الأسئلة: the questions of تحدي مباشر the admin added, changed or hid ({ off: true }). qbankNew (what the AI found, waiting
    # for the admin) has no rule here on purpose: only the panel's account reads and writes it.
    "qbank": {".read": SIGNED, "$s": {
        ".validate": "$s.matches(/^(phys|chem|math|bio|arab|eng|isl|gen)$/)",
        "$id": {
            ".validate": "$id.length <= 40 && (newData.child('off').val() === true || (newData.child('q').isString() && newData.child('o/3').exists()))",
            "q": {".validate": "newData.isString() && newData.val().length >= 5 && newData.val().length <= 300"},
            "o": {"$i": {".validate": "$i.matches(/^[0-3]$/) && newData.isString() && newData.val().length >= 1 && newData.val().length <= 120"}},
            "off": {".validate": "newData.isBoolean()"}, "at": {".validate": "newData.isNumber()"},
            "$other": {".validate": False},
        },
    }},
    "newsViews": {"$k": {".read": True, ".write": True, ".validate": counter()}},
    "errors": {".read": CHEATP, ".write": ands(CHEATP, "!newData.exists()"), "$k": {
        ".read": True, ".write": ors("newData.exists()", ands(CHEATP, "!newData.exists()")),
        ".validate": "$k.length <= 40 && newData.child('msg').isString() && newData.child('msg').val().length <= 600 && newData.child('n').isNumber()",
        "msg": {".validate": s_max("newData", 600)}, "n": {".validate": "newData.isNumber()"},
        "src": {".validate": s_max("newData", 400)}, "stack": {".validate": s_max("newData", 1500)}, "view": {".validate": s_max("newData", 40)},
        "dev": {".validate": s_max("newData", 80)}, "ver": {".validate": s_max("newData", 20)},
        "line": {".validate": "newData.isNumber()"}, "col": {".validate": "newData.isNumber()"}, "first": {".validate": "newData.isNumber()"}, "last": {".validate": "newData.isNumber()"},
        "$other": {".validate": False},
    }},
}

with open(os.path.join(ROOT, 'database.rules.json'), 'w', encoding='utf-8') as f:
    json.dump({"rules": rules}, f, ensure_ascii=False, indent=2)
    f.write('\n')
print('database.rules.json written')
