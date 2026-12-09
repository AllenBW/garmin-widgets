// node apps/tally/sheet/test.js: runs Tally.gs against a stand-in for
// Google's services (a batch, the same batch again, a gap for an entry
// deleted before it was sent, History's changes, the Summary tab). Nothing
// is sent anywhere.
const fs = require('fs'), vm = require('vm'), assert = require('assert');
const src = fs.readFileSync(require('path').join(__dirname, 'Tally.gs'), 'utf8');
const chain = new Proxy({}, {get: (t, k) => k === 'build' ? () => ({}) : () => chain});
function Sheet(name) { this.name = name; this.rows = []; }
Sheet.prototype = {
  appendRow(r) { this.rows.push(r.slice()); },
  setFrozenRows() {}, clear() { this.rows = []; }, clearConditionalFormatRules() {}, setConditionalFormatRules() {},
  getLastRow() { return this.rows.length; },
  getRange(a, b, c, d) {
    const sh = this;
    if (typeof a === 'string') return chain;
    const r0 = a - 1, c0 = b - 1, nr = c || 1, nc = d || 1;
    return Object.assign(Object.create(chain), {
      getValues() { const o = []; for (let i = 0; i < nr; i++) { o.push([]); for (let j = 0; j < nc; j++) o[i].push((sh.rows[r0 + i] || [])[c0 + j] ?? ''); } return o; },
      getValue() { return (sh.rows[r0] || [])[c0] ?? ''; },
      setValues(v) { for (let i = 0; i < nr; i++) { sh.rows[r0 + i] = sh.rows[r0 + i] || []; for (let j = 0; j < nc; j++) sh.rows[r0 + i][c0 + j] = v[i][j]; } },
      setFontWeight() { return this; }, setFontSize() { return this; },
    });
  },
  deleteRow(r) { this.rows.splice(r - 1, 1); },
};
const book = {sheets: {}, getSheetByName(n) { return this.sheets[n] || null; }, insertSheet(n) { return this.sheets[n] = new Sheet(n); }};
const props = {};
const pad = n => String(n).padStart(2, '0');
const ctx = {
  console, JSON, Math, Date, Number, String, Object,
  SpreadsheetApp: {getActiveSpreadsheet: () => book, newConditionalFormatRule: () => chain,
                   getUi: () => ({createMenu: () => ({addItem() { return this; }, addToUi() {}})})},
  PropertiesService: {getScriptProperties: () => ({getProperty: k => props[k] ?? null, setProperty: (k, v) => { props[k] = v; }})},
  LockService: {getScriptLock: () => ({waitLock() {}, releaseLock() {}})},
  Session: {getScriptTimeZone: () => 'UTC'},
  Utilities: {formatDate: (d, z, f) => f === 'yyyy-MM-dd' ? d.toISOString().slice(0, 10)
    : f === 'H:m:s' ? `${d.getUTCHours()}:${d.getUTCMinutes()}:${d.getUTCSeconds()}`
    : f === 'HH:mm' ? `${pad(d.getUTCHours())}:${pad(d.getUTCMinutes())}` : d.toISOString()},
  ContentService: {createTextOutput: s => ({setMimeType() { return JSON.parse(s); }}), MimeType: {JSON: 'json'}},
};
vm.createContext(ctx); vm.runInContext(src, ctx);
const get = p => ctx.doGet({parameter: p});
const log = () => book.sheets.Log.rows;
const T = Math.floor(Date.now() / 1000 / 86400 - 3) * 86400 + 12 * 3600;   // noon, three days ago

// a batch: entries 0 and 1, then entry 1 again with 2 (the answer was lost)
let a = get({id: 'w1', from: '0', e: `${T}|Milk\n${T + 60}|Bed\n`});
assert.deepStrictEqual(a, {ok: true, next: 2});
assert.strictEqual(log().length, 3, 'header and two entries');
a = get({id: 'w1', from: '1', e: `${T + 60}|Bed\n${T + 120}|Milk\n`});
assert.strictEqual(a.next, 3); assert.strictEqual(log().length, 4, 'a repeat is written once');
// entry 3 deleted before it was sent: counted, not written
a = get({id: 'w1', from: '3', e: `${T + 180}|\n${T + 240}|Tea\n`});
assert.strictEqual(a.next, 5); assert.strictEqual(log().length, 5, 'the gap counted, not written');
assert.deepStrictEqual(log()[4].slice(3, 7), ['Tea', T + 240, 'w1', 4], 'button, unix, watch, entry');
// another watch numbers its own entries
a = get({id: 'w2', from: '0', e: `${T + 30}|Milk\n`});
assert.strictEqual(a.next, 1); assert.strictEqual(log().length, 6);
// History: entry 1 moved and renamed (its Note kept), entry 0 deleted
log()[2][7] = 'late';
a = get({id: 'w1', op: 'edit', e: `1|${T + 90}|Milk\n0|${T}|\n`});
assert.deepStrictEqual(a, {ok: true, edited: 2});
assert.strictEqual(log().length, 5, 'one row deleted');
const moved = log().find(r => r[5] === 'w1' && r[6] === 1);
assert.deepStrictEqual([moved[3], moved[4], moved[7]], ['Milk', T + 90, 'late'], 'changed, the note kept');
assert.ok(!log().some(r => r[5] === 'w1' && r[6] === 0), 'entry 0 gone');
assert.ok(log().some(r => r[5] === 'w2' && r[6] === 0), "the other watch's entry 0 kept");
// the Summary tab
const sum = book.sheets.Summary.rows;
assert.ok(/the last 28 days, 4 entries on 1 days/.test(sum[0][0]), sum[0][0]);
assert.ok(sum.some(r => r[0] === 'Milk' && r[1] === 3), 'Milk three times');
console.log('Tally.gs: all passed');
