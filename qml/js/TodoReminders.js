// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Reminders at a to-do's due time (docs/ASSISTANT.md "To-dos" and "Notifications"). Pure
// functions over to-do objects as SimpleDatabase._todoRow builds them ({ id, status, due
// 'YYYY-MM-DD', due_time 'HH:MM', reminded_at ms or 0, ... }); no QML, no database, no logging.
// The caller (harbour-sailorAI.qml) sends the notification, writes reminded_at and arms its
// timer with nextReminderAt. Times are local (new Date(y, m, d, h, min)). Claude Generated.
.pragma library

// A reminder older than this is not sent any more (after a long pause the "overdue"
// notification of the next day covers the item).
var MAX_AGE_MS = 24 * 60 * 60 * 1000;

// 'HH:MM' (24 h, 00:00-23:59, zero-padded) or null. Surrounding spaces are dropped; "9:05"
// becomes "09:05". Claude Generated
function validTime(text) {
    var s = String(text === undefined || text === null ? "" : text).replace(/^\s+|\s+$/g, "");
    var m = /^(\d{1,2}):(\d{2})$/.exec(s);
    if (!m) return null;
    var h = parseInt(m[1], 10), mi = parseInt(m[2], 10);
    if (h > 23 || mi > 59) return null;
    return (h < 10 ? "0" : "") + h + ":" + m[2];
}

// Local time in ms of due 'YYYY-MM-DD' + due_time 'HH:MM', or 0 when either is missing or
// invalid. Claude Generated
function dueAt(due, dueTime) {
    var d = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(due || ""));
    var t = validTime(dueTime);
    if (!d || !t) return 0;
    var y = parseInt(d[1], 10), mo = parseInt(d[2], 10) - 1, da = parseInt(d[3], 10);
    var date = new Date(y, mo, da, parseInt(t.substring(0, 2), 10), parseInt(t.substring(3, 5), 10), 0, 0);
    if (date.getFullYear() !== y || date.getMonth() !== mo || date.getDate() !== da) return 0;
    return date.getTime();
}

// Candidate for a reminder at all: open (not proposed, not done), date and time set, not
// reminded yet. Claude Generated
function _pending(t) {
    return !!t && t.status === "open" && !(t.reminded_at > 0) && dueAt(t.due, t.due_time) > 0;
}

// The to-dos whose reminder is due at `now` (ms): due time <= now and not older than
// MAX_AGE_MS (exactly 24 h old is still sent). Sorted by due time, then id. Claude Generated
function dueReminders(todos, now) {
    var list = Array.isArray(todos) ? todos : [];
    var out = [];
    for (var i = 0; i < list.length; i++) {
        var t = list[i];
        if (!_pending(t)) continue;
        var at = dueAt(t.due, t.due_time);
        if (at <= now && now - at <= MAX_AGE_MS) out.push(t);
    }
    out.sort(function(a, b) {
        var d = dueAt(a.due, a.due_time) - dueAt(b.due, b.due_time);
        return d !== 0 ? d : (a.id || 0) - (b.id || 0);
    });
    return out;
}

// When the next reminder is due: `now` when one is due already, the earliest future due
// time otherwise, 0 when there is nothing to remind of. Claude Generated
function nextReminderAt(todos, now) {
    var list = Array.isArray(todos) ? todos : [];
    var next = 0;
    for (var i = 0; i < list.length; i++) {
        var t = list[i];
        if (!_pending(t)) continue;
        var at = dueAt(t.due, t.due_time);
        if (now - at > MAX_AGE_MS) continue;
        if (at <= now) return now;
        if (next === 0 || at < next) next = at;
    }
    return next;
}

// Timer interval in ms for a reminder due at `at` (from nextReminderAt), at least minMs, at
// most capMs (the timer is re-armed when it fires, so a long wait is split up; this also
// absorbs clock changes and the phone's suspend). 0 = no timer. Claude Generated
function timerInterval(at, now, minMs, capMs) {
    if (!(at > 0)) return 0;
    return Math.max(minMs, Math.min(capMs, at - now));
}
