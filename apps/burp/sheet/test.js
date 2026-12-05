// node apps/burp/sheet/test.js: runs Burp.gs against a stand-in for Google's
// services (two watches, a feed changed and deleted, the family answer, the
// Days tab). Nothing is sent anywhere.
const fs = require('fs'), vm = require('vm'), assert = require('assert');
const src = fs.readFileSync(require('path').join(__dirname, 'Burp.gs'), 'utf8');
function Sheet(name) { this.name = name; this.rows = []; this.text = {}; }
// as a real sheet does: text that looks like a date or a number becomes one, unless its column is set to '@'
const colOf = s => s.charCodeAt(0) - 64;
function coerce(v, isText) {
  if (isText || typeof v !== 'string') return v;
  if (/^\d{4}-\d\d-\d\d$/.test(v)) return new Date(v + 'T00:00:00Z');
  if (/^[0-9.]+(e[0-9]+)?$/i.test(v) && !isNaN(Number(v))) return Number(v);
  return v;
}
Sheet.prototype = {
  appendRow(r) { this.rows.push(r.slice()); },
  setFrozenRows() {}, clearContents() { this.rows = []; },
  getLastRow() { return this.rows.length; },
  getRange(a, b, c, d) {
    const sh = this;
    if (typeof a === 'string') return {setNumberFormat(f) { if (f === '@') { const [x, y] = a.split(':'); for (let c = colOf(x); c <= colOf(y); c++) sh.text[c] = true; } }};
    const r0 = a - 1, c0 = b - 1, nr = c || 1, nc = d || 1;
    return {
      getValues() { const o = []; for (let i = 0; i < nr; i++) { o.push([]); for (let j = 0; j < nc; j++) o[i].push((sh.rows[r0 + i] || [])[c0 + j] ?? ''); } return o; },
      getValue() { return (sh.rows[r0] || [])[c0] ?? ''; },
      setValues(v) { for (let i = 0; i < nr; i++) { sh.rows[r0 + i] = sh.rows[r0 + i] || []; for (let j = 0; j < nc; j++) sh.rows[r0 + i][c0 + j] = coerce(v[i][j], sh.text[c0 + j + 1]); } },
    };
  },
  deleteRow(r) { this.rows.splice(r - 1, 1); },
};
const book = {sheets: {}, getSheetByName(n) { return this.sheets[n] || null; }, insertSheet(n) { return this.sheets[n] = new Sheet(n); }};
const props = {};
const ctx = {
  console, JSON, Math, Date, Number, String, Object, isNaN,
  SpreadsheetApp: {getActiveSpreadsheet: () => book, getUi: () => ({createMenu: () => ({addItem() { return this; }, addToUi() {}})})},
  PropertiesService: {getScriptProperties: () => ({getProperty: k => props[k] ?? null, setProperty: (k, v) => { props[k] = v; }, getProperties: () => ({...props})})},
  LockService: {getScriptLock: () => ({waitLock() {}, releaseLock() {}})},
  Session: {getScriptTimeZone: () => 'UTC'},
  Utilities: {formatDate: (d, z, f) => f === 'yyyy-MM-dd' ? d.toISOString().slice(0, 10) : d.toISOString().slice(11, 16)},
  Date,
  ContentService: {createTextOutput: s => ({s, setMimeType() { return JSON.parse(s); }}), MimeType: {JSON: 'json'}},
};
vm.createContext(ctx); vm.runInContext(src, ctx);
const get = p => ctx.doGet({parameter: p});
const T = Date.UTC(2026, 10, 28, 9, 0) / 1000, M = 60;
const feed = (n, start, first, l, r, b, ml = -1, milk = 0, kept = 0) => [n, start, start + (l + r + b) * M, first, l * M, r * M, b * M, 1, ml, milk, b ? start : 0, kept].join('|');

let a = get({id: 'mum', who: 'Mum', s: '', e: ''});
assert.strictEqual(a.ok, true); assert.strictEqual(a.family, null, 'no status yet: no family');
a = get({id: 'mum', who: 'Mum', s: `${T}|${T + 19 * M}|1|${T}`, e: feed(0, T, 0, 12, 7, 0) + '\n'});
assert.strictEqual(book.sheets.Feeds.rows.length, 2, 'header and one feed');
assert.strictEqual(a.family.mine, true); assert.strictEqual(a.family.next, 1);
// the same line again: written once
get({id: 'mum', who: 'Mum', s: `${T}|${T + 19 * M}|1|${T}`, e: feed(0, T, 0, 12, 7, 0)});
assert.strictEqual(book.sheets.Feeds.rows.length, 2, 'a repeat is written once');
// a note typed on the phone survives a change to the feed
book.sheets.Feeds.rows[1][18] = 'sleepy';
get({id: 'mum', who: 'Mum', s: '', e: feed(0, T - 5 * M, 0, 12, 7, 0)});
assert.strictEqual(book.sheets.Feeds.rows[1][15], T - 5 * M, 'the start put right');
assert.strictEqual(book.sheets.Feeds.rows[1][18], 'sleepy', 'the note kept');
// Dad's watch, a bottle of formula later, numbered 0 on his watch too
a = get({id: 'dad', who: 'Dad', s: `${T + 2 * 3600}|${T + 2 * 3600 + 15 * M}|-1|0`, e: feed(0, T + 2 * 3600, 2, 0, 0, 15, 90, 2, 1)});
assert.strictEqual(book.sheets.Feeds.rows.length, 3, 'his feed is a row of its own');
const row = book.sheets.Feeds.rows[2];
assert.strictEqual(row[3], 'Dad'); assert.strictEqual(row[4], 'Bottle'); assert.strictEqual(row[9], 90); assert.strictEqual(row[10], 3);
assert.strictEqual(row[11], 'Formula, some left');
assert.strictEqual(a.family.mine, true, 'his is the newest: his own');
assert.strictEqual(a.family.next, 1, 'and the next breast is still Mum\'s answer');
// Mum's watch asks: the newest is Dad's
a = get({id: 'mum', who: 'Mum', s: `${T - 5 * M}|${T + 14 * M}|1|${T - 5 * M}`, e: ''});
assert.strictEqual(a.family.mine, false); assert.strictEqual(a.family.who, 'Dad'); assert.strictEqual(a.family.start, T + 2 * 3600);
// a feed in progress on Mum's watch: end 0
a = get({id: 'mum', who: 'Mum', s: `${T + 3 * 3600}|0|1|${T - 5 * M}`, e: ''});
a = get({id: 'dad', who: 'Dad', s: `${T + 2 * 3600}|${T + 2 * 3600 + 15 * M}|-1|0`, e: ''});
assert.strictEqual(a.family.who, 'Mum'); assert.strictEqual(a.family.end, 0, 'Dad sees Mum feeding now');
// deleted on Mum's watch: the row goes
get({id: 'mum', who: 'Mum', s: '', e: [0, T, T, -1, 0, 0, 0, 0, -1, 0, 0, 0].join('|')});
assert.strictEqual(book.sheets.Feeds.rows.length, 2, 'the deleted feed\'s row is gone');
assert.strictEqual(book.sheets.Feeds.rows[1][3], 'Dad', 'and Dad\'s stays');
// a watch whose id looks like a number ("12e45678") still matches its rows
get({id: '12e45678', who: 'Gran', s: '', e: feed(0, T + 9 * 3600, 2, 0, 0, 10, 60, 2, 0)});
get({id: '12e45678', who: 'Gran', s: '', e: feed(0, T + 9 * 3600, 2, 0, 0, 10, 90, 2, 0)});
assert.strictEqual(book.sheets.Feeds.rows.filter(r => String(r[16]) === '12e45678').length, 1, 'rewritten, not duplicated');
get({id: '12e45678', who: 'Gran', s: '', e: [0, T, T, -1, 0, 0, 0, 0, -1, 0, 0, 0].join('|')});
assert.strictEqual(book.sheets.Feeds.rows.filter(r => String(r[16]) === '12e45678').length, 0, 'and deleted');
// the Days tab
get({id: 'mum', who: 'Mum', s: '', e: feed(1, T + 5 * 3600, 1, 8, 10, 0) + '\n' + feed(2, T + 6 * 3600, 0, 11, 0, 0)});
const days = book.sheets.Days.rows;
assert.deepStrictEqual(days[0].slice(0, 4), ['Day', 'Feeds', 'At the breast', 'Bottles']);
assert.strictEqual(days[1][0], '2026-11-28'); assert.strictEqual(days[1][1], 3, 'three feeds that day');
assert.strictEqual(days[1][3], 1, 'one bottle'); assert.strictEqual(days[1][6], 90, '90 ml'); assert.strictEqual(days[1][7], 3, '3 oz');
assert.strictEqual(days[1][9], '3:00', 'the longest gap, start to start');
// a broken line is skipped
get({id: 'mum', who: 'Mum', s: 'x|y', e: 'not|a|feed'});
assert.strictEqual(book.sheets.Feeds.rows.length, 4);
// a pump on Mum's watch, the amount in Dad's status, and today's totals
get({id: 'mum', who: 'Mum', s: '', e: ['P|0|' + (T + 7 * 3600) + '|' + (T + 7 * 3600 + 20 * M) + '|2|140'].join('\n')});
assert.strictEqual(book.sheets.Pumps.rows.length, 2, 'a pumping session is a row of its own');
assert.strictEqual(book.sheets.Pumps.rows[1][4], 'Both'); assert.strictEqual(book.sheets.Pumps.rows[1][6], 140);
assert.strictEqual(book.sheets.Feeds.rows.length, 4, 'and not a feed');
a = get({id: 'dad', who: 'Dad', s: `${T + 8 * 3600}|${T + 8 * 3600 + 15 * M}|-1|0|120`, e: feed(1, T + 8 * 3600, 2, 0, 0, 15, 120, 1, 0)});
assert.strictEqual(a.family.ml, 120, 'the newest feed\'s amount');
a = get({id: 'mum', who: 'Mum', s: `${T + 6 * 3600}|${T + 6 * 3600 + 11 * M}|1|${T + 6 * 3600}|-1`, e: ''});
assert.strictEqual(a.family.who, 'Dad'); assert.strictEqual(a.family.ml, 120, 'Mum sees what Dad gave');
assert.strictEqual(typeof a.family.today.feeds, 'number', 'today, across both watches');
const today = new Date().toISOString().slice(0, 10);
const feedsToday = book.sheets.Feeds.rows.slice(1).filter(r => String(r[1]) === today).length;
assert.strictEqual(a.family.today.feeds, feedsToday, 'counted from the Feeds tab');
assert.strictEqual(book.sheets.Days.rows[0][12], 'Pumped ml', 'the Days tab has the pumping');
assert.strictEqual(book.sheets.Days.rows[1][12], 140, '140 ml pumped that day');
ctx.test();
console.log('Burp.gs: all checks passed;', book.sheets.Feeds.rows.length - 1, 'rows');
