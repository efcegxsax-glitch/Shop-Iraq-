// Scoped change for the existing shop order validator. No network access.
// Before publishing rules through the project's normal release process, run
// node tools/shop-premium-rules.mjs --apply locally and review the diff.
import {readFileSync, writeFileSync} from 'node:fs';
import {fileURLToPath} from 'node:url';
import {resolve} from 'node:path';

const file = new URL('../database.rules.json', import.meta.url);
const before = "newData.child('pay').val() == 'points' && newData.child('totalP').val() > 0";
const until = "root.child('premium/' + auth.uid + '/until')";
const at = "root.child('premium/' + auth.uid + '/at')";
const after = before + " && ((" + until + ".isNumber() && " + until + ".val() > now) || (!" + until + ".exists() && " + at + ".isNumber()))";

export function withShopPremium(source) {
    const get = text => JSON.parse(text).rules.shopOrders.$id['.validate'];
    const check = get(source);
    if (check.includes(after)) return source;
    if (!check.includes(before) || source.split(before).length !== 2) {
        throw new Error('Unexpected shop validator. Review the points branch before continuing.');
    }
    const upgraded = source.replace(before, after);
    if (get(upgraded) !== check.replace(before, after)) throw new Error('Unexpected field');
    return upgraded;
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
    if (process.argv[2] !== '--apply') throw new Error('Pass --apply to update the local rules file');
    const current = readFileSync(file, 'utf8');
    const next = withShopPremium(current);
    if (next !== current) writeFileSync(file, next);
    console.log('Local points order guard ready. No rules were deployed.');
}
