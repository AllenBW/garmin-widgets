// Burp's sheet: receives the family's feeds from the watches and keeps
// them in the "Feeds" tab, one row each. Set up once (sheet/README.md):
// paste this into the sheet's Apps Script, deploy it as a web app, and put
// its link in Garmin Connect on every watch (Burp's settings, Google Sheet
// link).
//
// A watch sends GET ?id=<watch>&who=<its name>&s=<status>&e=<lines>.
//
// Each line is a feed: "<n>|<start>|<end>|<first>|<left>|<right>|<bottle>
// |<burps>|<ml>|<milk>|<sip>|<kept>" (unix seconds; seconds on each side;
// first 0 left, 1 right, 2 bottle, -1 for a feed deleted on the watch; ml
// -1 when not given; milk 1 breast milk, 2 formula; sip the bottle's first
// sip; kept 1 when some was left). A row is keyed by watch and feed number n, so a line that arrives
// twice is written once, and a feed changed, carried on or deleted on the
// watch is the same line again.
//
// A line "P|<n>|<start>|<end>|<sides>|<ml>" is a pumping session (sides 0
// left, 1 right, 2 both; ml -1 when not given), kept in the "Pumps" tab,
// keyed the same way.
//
// The status is the watch's own newest feed, "<start>|<end>|<next breast>
// |<start of the feed that came from>|<its bottle's ml>" (end 0 while it
// runs, next and ml -1 for none). The script keeps one per watch and
// answers every request with the family's: {"ok": true, "family":
// {"start", "end", "who", "mine", "next", "from", "ml", "today": {"feeds",
// "ml", "pumped", "day"}}}: the newest feed any watch has told it of, the
// newest answer to which breast is next, and today's feeds, ml given from
// bottles and ml pumped across every watch. That is all that can be read
// through the link.
//
// After each batch it rebuilds the "Days" tab from the last DAYS days.

var TAB = 'Feeds';
var SUMMARY = 'Days';
var DAYS = 14;
var ML_PER_OZ = 30;   // as the watch rounds it, and the guidance (2 to 3 oz is 60 to 90 ml)
var HEADERS = ['When', 'Day', 'Time', 'Who', 'Kind', 'Left min', 'Right min', 'Bottle min', 'Burps',
               'Amount ml', 'Amount oz', 'In the bottle', 'Began on', 'Ended', 'Length min', 'Unix', 'Watch', 'Entry', 'Note'];
var COL = {unix: 16, watch: 17, entry: 18, note: 19};   // 1-based columns
var SIDES = ['Left', 'Right', 'Bottle'];
var PUMPS = 'Pumps';
var PUMP_HEADERS = ['When', 'Day', 'Time', 'Who', 'Sides', 'Minutes', 'Amount ml', 'Amount oz', 'Unix', 'Watch', 'Entry', 'Note'];
var PUMP_COL = {unix: 9, watch: 10, entry: 11, note: 12};
var PUMP_SIDES = ['Left', 'Right', 'Both'];

function doGet(e) {
  var p = e.parameter;
  var lock = LockService.getScriptLock();
  lock.waitLock(10000);
  try {
    var wrote = write(p);
    if (wrote) {
      try {
        summarize();
      } catch (err) {
        console.error(err);  // the feeds are in; the summary waits for the next batch
      }
    }
    return json({ok: true, family: family(p)});
  } finally {
    lock.releaseLock();
  }
}

// A cell's day as 'yyyy-MM-dd', whether the sheet kept it as text or made
// it a date (a sheet made before the columns were set to text)
function dayOf(v) {
  return (v instanceof Date) ? Utilities.formatDate(v, Session.getScriptTimeZone(), 'yyyy-MM-dd') : String(v);
}

// One feed's line as an object, or null when it is not one
function parse(line) {
  var f = String(line).split('|').map(Number);
  if (f.length < 12 || f.some(isNaN)) {
    return null;
  }
  return {n: f[0], start: f[1], end: f[2], first: f[3], left: f[4], right: f[5], bottle: f[6],
          burps: f[7], ml: f[8], milk: f[9], sip: f[10], kept: f[11]};
}

function row(f, who, watch, zone) {
  var when = new Date(f.start * 1000);
  var breast = f.left + f.right > 0;
  var kind = breast ? (f.bottle > 0 ? 'Breast and bottle' : 'Breast') : 'Bottle';
  var milk = f.milk === 1 ? 'Breast milk' : (f.milk === 2 ? 'Formula' : '');
  if (milk && f.kept === 1) {
    milk += ', some left';
  }
  return [when, Utilities.formatDate(when, zone, 'yyyy-MM-dd'), Utilities.formatDate(when, zone, 'HH:mm'),
          who, kind, minutes(f.left), minutes(f.right), minutes(f.bottle), f.burps,
          f.ml > 0 ? f.ml : '', f.ml > 0 ? Math.round(f.ml / ML_PER_OZ * 2) / 2 : '', milk,
          SIDES[f.first] || '', Utilities.formatDate(new Date(f.end * 1000), zone, 'HH:mm'),
          minutes(f.end - f.start), f.start, watch, f.n, ''];
}

function minutes(seconds) {
  return seconds > 0 ? Math.round(seconds / 60) : '';
}

// Write the request's feeds: a new row, the same row again (its Note
// kept), or the row gone for a deleted feed. True when anything changed.
function write(p) {
  var all = String(p.e || '').split('\n').filter(String);
  var lines = all.filter(function (l) { return l.indexOf('P|') !== 0; });
  var pumps = all.filter(function (l) { return l.indexOf('P|') === 0; });
  if (pumps.length) {
    writePumps(p, pumps);
  }
  if (!lines.length) {
    return pumps.length > 0;
  }
  var sheet = tab();
  var zone = Session.getScriptTimeZone();
  var last = sheet.getLastRow();
  var keys = last < 2 ? [] : sheet.getRange(2, COL.watch, last - 1, 2).getValues();
  var at = {};
  keys.forEach(function (k, i) { at[String(k[0]) + ':' + Number(k[1])] = i + 2; });
  var gone = [];
  var fresh = [];
  lines.forEach(function (line) {
    var f = parse(line);
    if (!f) {
      return;
    }
    var key = p.id + ':' + f.n;
    var r = at[key];
    if (f.first < 0) {
      if (r) {
        gone.push(r);
        delete at[key];
      }
      return;
    }
    var values = row(f, p.who || '', p.id, zone);
    if (r) {
      values[COL.note - 1] = sheet.getRange(r, COL.note).getValue();
      sheet.getRange(r, 1, 1, HEADERS.length).setValues([values]);
    } else {
      at[key] = -1;       // twice in one batch: the second is the first again
      fresh.push(values);
    }
  });
  if (fresh.length) {
    sheet.getRange(sheet.getLastRow() + 1, 1, fresh.length, HEADERS.length).setValues(fresh);
  }
  gone.sort(function (a, b) { return b - a; }).forEach(function (r) { sheet.deleteRow(r); });
  return true;
}

// The pumping sessions: a new row, or the same row again (its Note kept)
function writePumps(p, lines) {
  var book = SpreadsheetApp.getActiveSpreadsheet();
  var sheet = book.getSheetByName(PUMPS);
  if (!sheet) {
    sheet = book.insertSheet(PUMPS);
    sheet.appendRow(PUMP_HEADERS);
    sheet.setFrozenRows(1);
    sheet.getRange('A:A').setNumberFormat('ddd d mmm yyyy h:mm am/pm');
  }
  sheet.getRange('B:C').setNumberFormat('@');     // text, as on Feeds, every write
  sheet.getRange('J:J').setNumberFormat('@');
  var zone = Session.getScriptTimeZone();
  var last = sheet.getLastRow();
  var keys = last < 2 ? [] : sheet.getRange(2, PUMP_COL.watch, last - 1, 2).getValues();
  var at = {};
  keys.forEach(function (k, i) { at[String(k[0]) + ':' + Number(k[1])] = i + 2; });
  var fresh = [];
  lines.forEach(function (line) {
    var f = line.split('|').slice(1).map(Number);
    if (f.length < 5 || f.some(isNaN)) {
      return;
    }
    var when = new Date(f[1] * 1000);
    var values = [when, Utilities.formatDate(when, zone, 'yyyy-MM-dd'), Utilities.formatDate(when, zone, 'HH:mm'),
                  p.who || '', PUMP_SIDES[f[3]] || '', minutes(f[2] - f[1]), f[4] > 0 ? f[4] : '',
                  f[4] > 0 ? Math.round(f[4] / ML_PER_OZ * 2) / 2 : '', f[1], p.id, f[0], ''];
    var r = at[p.id + ':' + f[0]];
    if (r) {
      values[PUMP_COL.note - 1] = sheet.getRange(r, PUMP_COL.note).getValue();
      sheet.getRange(r, 1, 1, PUMP_HEADERS.length).setValues([values]);
    } else {
      at[p.id + ':' + f[0]] = -1;
      fresh.push(values);
    }
  });
  if (fresh.length) {
    sheet.getRange(sheet.getLastRow() + 1, 1, fresh.length, PUMP_HEADERS.length).setValues(fresh);
  }
}

// Today across every watch, in the sheet's time zone: feeds, ml given
// from bottles, ml pumped, and the day as a number (yyyymmdd)
function today() {
  var book = SpreadsheetApp.getActiveSpreadsheet();
  var zone = Session.getScriptTimeZone();
  var day = Utilities.formatDate(new Date(), zone, 'yyyy-MM-dd');
  var out = {feeds: 0, ml: 0, pumped: 0, day: Number(day.replace(/-/g, ''))};
  var feeds = book.getSheetByName(TAB);
  if (feeds && feeds.getLastRow() > 1) {
    feeds.getRange(2, 1, feeds.getLastRow() - 1, HEADERS.length).getValues().forEach(function (r) {
      if (dayOf(r[1]) === day) {
        out.feeds += 1;
        out.ml += Number(r[9]) || 0;
      }
    });
  }
  var pumps = book.getSheetByName(PUMPS);
  if (pumps && pumps.getLastRow() > 1) {
    pumps.getRange(2, 1, pumps.getLastRow() - 1, PUMP_HEADERS.length).getValues().forEach(function (r) {
      if (dayOf(r[1]) === day) {
        out.pumped += Number(r[6]) || 0;
      }
    });
  }
  return out;
}

// Keep this watch's status, and answer with the family's: the newest feed
// of any watch, and the next breast from whichever watch last logged one
function family(p) {
  var props = PropertiesService.getScriptProperties();
  var s = String(p.s || '').split('|').map(Number);
  if ((s.length === 4 || s.length === 5) && !s.some(isNaN)) {
    props.setProperty('status_' + p.id, JSON.stringify({start: s[0], end: s[1], next: s[2], from: s[3],
                                                         ml: s.length === 5 ? s[4] : -1, who: p.who || ''}));
  }
  var all = props.getProperties();
  var newest = null;
  var next = null;
  Object.keys(all).forEach(function (key) {
    if (key.indexOf('status_') !== 0) {
      return;
    }
    var st;
    try {
      st = JSON.parse(all[key]);
    } catch (err) {
      return;
    }
    st.id = key.slice(7);
    if (!newest || st.start > newest.start) {
      newest = st;
    }
    if (st.next >= 0 && (!next || st.from > next.from)) {
      next = st;
    }
  });
  if (!newest) {
    return null;
  }
  return {start: newest.start, end: newest.end, who: newest.who, mine: newest.id === String(p.id),
          next: next ? next.next : -1, from: next ? next.from : 0, ml: (newest.ml === undefined) ? -1 : newest.ml,
          today: today()};
}

// The Feeds tab, made with its headers the first time
function tab() {
  var book = SpreadsheetApp.getActiveSpreadsheet();
  var sheet = book.getSheetByName(TAB);
  if (!sheet) {
    sheet = book.insertSheet(TAB);
    sheet.appendRow(HEADERS);
    sheet.setFrozenRows(1);
    sheet.getRange('A:A').setNumberFormat('ddd d mmm yyyy h:mm am/pm');
    // text, as written: a sheet makes "2026-11-30" a date and a watch id
    // like "12e45678" a number, and then nothing matches them again
  }
  // text, as written, on every write (a tab made before this was set too):
  // a sheet makes "2026-11-30" a date and a watch id like "12e45678" a
  // number, and then nothing matches them again
  sheet.getRange('B:C').setNumberFormat('@');
  sheet.getRange('Q:Q').setNumberFormat('@');
  return sheet;
}

function json(o) {
  return ContentService.createTextOutput(JSON.stringify(o)).setMimeType(ContentService.MimeType.JSON);
}

// ------------------------------------------------------------------ summary

function onOpen() {
  SpreadsheetApp.getUi().createMenu('Burp').addItem('Update the days', 'summarize').addToUi();
}

// The Days tab, rebuilt from the Feeds tab's last DAYS days: a row a day,
// newest first, with the feeds, the minutes at each breast, the bottles
// and what they held, and the longest stretch between feeds (start to
// start, as the guidance counts it)
function summarize() {
  var book = SpreadsheetApp.getActiveSpreadsheet();
  var feeds = book.getSheetByName(TAB);
  if (!feeds || feeds.getLastRow() < 2) {
    return;
  }
  var since = Date.now() / 1000 - DAYS * 86400;
  var rows = feeds.getRange(2, 1, feeds.getLastRow() - 1, HEADERS.length).getValues()
    .filter(function (r) { return Number(r[COL.unix - 1]) >= since; })
    .sort(function (a, b) { return a[COL.unix - 1] - b[COL.unix - 1]; });
  var out = [['Day', 'Feeds', 'At the breast', 'Bottles', 'Left min', 'Right min', 'Bottle ml', 'Bottle oz', 'Burps', 'Longest gap h:mm', 'First', 'Last', 'Pumped ml']];
  var pumped = {};
  var pumps = book.getSheetByName(PUMPS);
  if (pumps && pumps.getLastRow() > 1) {
    pumps.getRange(2, 1, pumps.getLastRow() - 1, PUMP_HEADERS.length).getValues().forEach(function (r) {
      var day = dayOf(r[1]);
      pumped[day] = (pumped[day] || 0) + (Number(r[6]) || 0);
    });
  }
  out = out.concat(days(rows).map(function (r) { return r.concat([pumped[r[0]] || '']); }));
  var sheet = book.getSheetByName(SUMMARY) || book.insertSheet(SUMMARY);
  sheet.clearContents();
  sheet.getRange('A:A').setNumberFormat('@');     // the day as text, as on Feeds
  sheet.getRange(1, 1, out.length, out[0].length).setValues(out);
  sheet.setFrozenRows(1);
}

// The Days tab's rows from the Feeds tab's, oldest feed first; newest day first
function days(rows) {
  var by = {};
  var order = [];
  var before = null;
  rows.forEach(function (r) {
    var day = dayOf(r[1]);
    var d = by[day];
    if (!d) {
      d = by[day] = {feeds: 0, breast: 0, bottles: 0, left: 0, right: 0, ml: 0, burps: 0, gap: 0, first: r[2], last: r[2]};
      order.push(day);
    }
    d.feeds += 1;
    d.breast += (Number(r[5]) + Number(r[6]) > 0) ? 1 : 0;
    d.bottles += String(r[4]).indexOf('ottle') >= 0 ? 1 : 0;   // by kind: a bottle added afterwards has no minutes
    d.left += Number(r[5]) || 0;
    d.right += Number(r[6]) || 0;
    d.ml += Number(r[9]) || 0;
    d.burps += Number(r[8]) || 0;
    d.last = r[2];
    var unix = Number(r[COL.unix - 1]);
    if (before !== null && unix - before > d.gap) {
      d.gap = unix - before;       // the stretch that ended with this feed counts for its day
    }
    before = unix;
  });
  return order.reverse().map(function (day) {
    var d = by[day];
    var gap = Math.round(d.gap / 60);
    return [day, d.feeds, d.breast, d.bottles, d.left, d.right, d.ml || '', d.ml ? Math.round(d.ml / ML_PER_OZ * 2) / 2 : '',
            d.burps, d.gap ? Math.floor(gap / 60) + ':' + ('0' + gap % 60).slice(-2) : '', d.first, d.last];
  });
}

// Run once from the editor to check the sheet is writable: one row, "Test"
function test() {
  var now = Math.floor(Date.now() / 1000);
  write({id: 'test', who: 'Test', e: [0, now - 1200, now, 0, 600, 480, 0, 2, -1, 0, 0, 0].join('|')});
  summarize();
}
