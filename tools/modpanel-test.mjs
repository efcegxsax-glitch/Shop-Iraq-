// Checks which Worker calls a moderator's panel sections allow (tutor-worker/src/modpanel.js).
//   node tools/modpanel-test.mjs
import { modAllowed, modList, modListAllowed, cover } from '../tutor-worker/src/modpanel.js';
let ok = 0, bad = 0;
const t = (name, cond) => { if (cond) ok++; else { bad++; console.log('FAIL', name); } };
const M = (p, on = true) => ({ on, p });
t('communication pushes to everybody', modAllowed('adminpush', M({ secComms: true }), { title: 'x' }));
t('study content pushes a handout', modAllowed('adminpush', M({ secStudy: true }), { title: 'x', cat: 'res' }));
t('cheating warns one student', modAllowed('adminpush', M({ secCheat: true }), { uids: ['a'] }));
t('cheating cannot push to everybody', !modAllowed('adminpush', M({ secCheat: true }), { title: 'x' }));
t('cheating cannot push to a governorate', !modAllowed('adminpush', M({ secCheat: true }), { uids: ['a'], govs: ['bg'] }));
t('cheating cannot push to six', !modAllowed('adminpush', M({ secCheat: true }), { uids: ['a', 'b', 'c', 'd', 'e', 'f'] }));
t('news cannot use the admin push', !modAllowed('adminpush', M({ secNews: true }), { title: 'x' }));
t('a switched-off moderator pushes nothing', !modAllowed('adminpush', M({ secComms: true }, false), { title: 'x' }));
t('no record, nothing', !modAllowed('adminpush', null, { title: 'x' }));
t('communication cancels a scheduled push', modAllowed('admincancel', M({ secComms: true }), {}));
t('study cannot cancel pushes', !modAllowed('admincancel', M({ secStudy: true }), {}));
t('news runs the news bot', modAllowed('newsrun', M({ secNews: true }), {}) && modAllowed('newsact', M({ secNews: true }), {}));
t('community cannot run the news bot', !modAllowed('newsrun', M({ secComm: true }), {}));
t('study makes an exam', modAllowed('examgen', M({ secStudy: true }), {}) && modAllowed('examread', M({ secStudy: true }), {}));
t('orders cannot make an exam', !modAllowed('examgen', M({ secOrders: true }), {}));
t('admin-only calls stay admin-only', !modAllowed('adminrecover', M({ secComms: true, secStudy: true, secCheat: true, secNews: true, secBan: true }), {}) && !modAllowed('admindiag', M({ secComms: true }), {}));
t('a permission that is false', !modAllowed('examgen', M({ secStudy: false }), {}));
// the orders and complaints without phones
t('orders list: only the orders section', modListAllowed('orders', M({ secOrders: true })) && !modListAllowed('orders', M({ secComm: true })) && !modListAllowed('orders', M({ secOrders: true }, false)) && !modListAllowed('orders', null));
t('complaints list: only the community section', modListAllowed('complaints', M({ secComm: true })) && !modListAllowed('complaints', M({ secOrders: true })));
t('no other list', !modListAllowed('users', M({ secOrders: true, secComm: true })) && !modListAllowed('constructor', M({ secOrders: true })));
const DB = { get: async (p) => (p === 'shopOrders' ? { a: { u: 'U1', name: 'علي 07701234567', phone: '07701234567', gov: 'بغداد', addr: 'الكرادة شارع 62', note: 'اتصل 07801234567', items: { x: { n: 'قلم', pd: 1000, pp: 5, q: 2 } }, totalD: 2000, totalP: 0, pay: 'cash', st: 'new', at: 5 }, b: { at: 9, st: 'done', pay: 'points', totalP: 50 }, c: null }
    : { U1: { c1: { uid: 'U1', k: 'bug', t: 'ما يفتح، رقمي ٠٧٧٠ ١٢٣ ٤٥٦٧ وايميلي ali.k@gmail.com', ph: '07701234567', img: 'data:image/jpeg;base64,AAAA', n: 'علي', st: 'new', at: 1 } } }) };
const O = await modList(DB, 'orders'), C = await modList(DB, 'complaints'), raw = JSON.stringify([O, C]);
t('nothing sensitive in either list', !/0770|0780|٠٧٧٠|gmail|الكرادة|data:image|"u"|phone|addr|note/.test(raw), raw);
t('the newest order first, with what it holds', O.list.length === 2 && O.list[0].id === 'b' && O.list[1].items.x.q === 2 && O.list[1].items.x.n === 'قلم' && O.list[1].totalD === 2000 && O.list[1].gov === 'بغداد');
t('a complaint says there is a phone and a picture', C.list[0].hasPh === 1 && C.list[0].hasImg === 1 && C.list[0].uid === 'U1' && C.list[0].t.startsWith('ما يفتح'));
const AL = await modList({ get: async (p) => (p === 'ventAlerts' ? { a1: { u: 'UIDX', kind: 'danger', tx: 'تعبت، رقمي 07701234567', w: 'x', where: 'post', at: 3 } } : null) }, 'alerts');
t('a vent alert without its writer', AL.list.length === 1 && AL.list[0].kind === 'danger' && !/UIDX|"u"|0770/.test(JSON.stringify(AL)), AL);
t('alerts: only the community section', modListAllowed('alerts', M({ secComm: true })) && !modListAllowed('alerts', M({ secBan: true, secCheat: true })));
t('numbers written in other ways', ['+964 770 123 4567', '0770-123-4567', '(0770) 123 4567', '9647701234567', '۰۷۷۰۱۲۳۴۵۶۷', '0 7 7 0 1 2 3 4 5 6 7', '07701234567.'].every((x) => !/\d{3}|[۰-۹]{3}/.test(cover('هلو ' + x + ' شكراً')) && cover('هلو ' + x).startsWith('هلو')));
t('ordinary numbers stay', ['من صفحة 120 إلى 135', 'بتاريخ 2026/12/30', 'الساعة 10:30', 'رقمي 482915', 'نسخة 1.0.106'].every((x) => cover(x) === x), ['بتاريخ 2026/12/30', 'نسخة 1.0.106'].map(cover));
console.log('passed', ok, 'failed', bad);
process.exit(bad ? 1 : 0);
