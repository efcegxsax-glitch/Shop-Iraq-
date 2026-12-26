// Checks which Worker calls a moderator's panel sections allow (tutor-worker/src/modpanel.js).
//   node tools/modpanel-test.mjs
import { modAllowed } from '../tutor-worker/src/modpanel.js';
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
console.log('passed', ok, 'failed', bad);
process.exit(bad ? 1 : 0);
