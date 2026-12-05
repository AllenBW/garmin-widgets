# Burp's Google Sheet

Every feed also goes to a Google Sheet of your own, a row per feed,
through a small Apps Script web app. It is how two watches feed one baby:
give both the same link, and each shows the feed the other logged ("Fed
40 min ago · Dad") and the same breast next. The watch keeps its last 200
feeds itself either way.

## Set up (once, about five minutes)

1. Make a new Google Sheet (sheets.new). Give it a plain title; there's
   no need to name anyone in it.
2. Extensions → Apps Script. Replace the editor's contents with
   [`Burp.gs`](Burp.gs) and save.
3. Optional: choose `test` in the toolbar and Run, and allow access when
   asked. A "Feeds" tab appears with one row from a watch called "Test";
   delete the row.
4. Deploy → New deployment → type **Web app**. Execute as **Me**, who has
   access **Anyone** (the watch can't sign in to Google). Deploy and copy
   the **Web app URL** (it ends in `/exec`).
5. On each phone: Garmin Connect → the watch → Connect IQ apps → Burp →
   Settings → **Google Sheet link**, paste the link; and **This watch's
   name in the sheet** (Mum, Dad), which the other watch shows beside a
   feed logged here. Save.

A feed goes about 15 seconds after it ends (after its undo window). The
watch asks the sheet what the other one logged when the app opens, a
little after every change, and every 15 minutes in the background. It
needs the phone nearby (or Wi-Fi).

## Tabs

**Feeds**: a row per feed. When it began (date and time), Day, Time, Who
(the watch's name), Kind (Breast, Bottle, or both), the minutes on the
left, the right and a bottle, Burps, the amount in ml and oz, what was in
the bottle, which side it Began on, when it Ended, its Length, then Unix
(seconds), Watch and Entry (which watch and its number there, so a feed
changed or deleted on the watch is changed or deleted here), and Note:
empty, yours to fill in on the phone; it stays when the feed changes.

**Pumps**: a row per pumping session (Burp's menu → Pump): when, Day,
Time, Who, Sides (Left, Right or Both), Minutes, the amount in ml and oz,
then Unix, Watch, Entry and Note as on Feeds. A session pumped is not a
feed: it never changes "since fed" or the next breast.

**Days**: rebuilt after every batch from the last 14 days (or Burp →
Update the days in the sheet's menu): a row a day with the feeds, how
many at the breast and how many bottles, the minutes on each side, the
bottles' ml and oz, the burps, the longest stretch between feeds (start
to start, as feeds are counted), the first and last feed, and the ml
pumped.

Each watch is also told today's totals across both watches (feeds, ml
given from bottles, ml pumped), shown in its History as "Both watches
today", and how much the other watch's newest bottle gave ("Since Dad ·
120 ml").

To share it with someone (a midwife, the paediatrician), share the
sheet, or File → Download → PDF with the Days tab selected.

## Privacy

Through the link anyone who has it can read when the newest feed began
and ended, the watch's name, which breast is next, that feed's bottle
amount and today's totals, and nothing else;
they could also add, change or delete rows. Keep it to the family. The
sheet sits in your own Google account, under your control. A changed
script needs Deploy → Manage deployments → edit → new version; the link
stays the same.

`test.js` runs the script against a stand-in for Google's services
(`node apps/burp/sheet/test.js`); nothing is sent anywhere.
