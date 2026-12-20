// Copyright (C) 2025 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Calendar tools for the agent loop: calendar_events / calendar_search / calendar_create.
// They use the Sailfish OS calendar (all synced accounts, e.g. Exchange) through
// components/CalendarAccess.qml, which ChatPage passes in as cfg.calendar:
//   { enabled, writeAllowed, list(fromDate, toDate, cb(events, err)), create(event, cb(ok, msg)) }
// Creating events is only offered when writeAllowed is true. Claude Generated.

var CALENDAR_MAX_EVENTS = 60;

function calendarToolDefinitions(cal) {
    if (!cal || !cal.enabled) return [];
    var dates = "Dates are ISO 8601: \"YYYY-MM-DD\" or \"YYYY-MM-DDTHH:MM\" in the user's local time.";
    var tools = [
        { type: "function", function: {
            name: "calendar_events",
            description: "List the user's calendar events between two dates (all calendars, including synced ones). " + dates,
            parameters: { type: "object", properties: {
                from: { type: "string", description: "First day, e.g. 2026-12-21." },
                to: { type: "string", description: "Last day (inclusive). Default: same as from." }
            }, required: ["from"] } } },
        { type: "function", function: {
            name: "calendar_search",
            description: "Find calendar events whose title, location or notes contain a text, within a date range. " + dates,
            parameters: { type: "object", properties: {
                query: { type: "string", description: "Text to look for, case-insensitive." },
                from: { type: "string", description: "First day. Default: today." },
                to: { type: "string", description: "Last day (inclusive). Default: 90 days after from." }
            }, required: ["query"] } } }
    ];
    if (cal.writeAllowed === true) {
        tools.push({ type: "function", function: {
            name: "calendar_create",
            description: "Create a new event in the user's default calendar. " + dates,
            parameters: { type: "object", properties: {
                title: { type: "string", description: "Event title." },
                start: { type: "string", description: "Start, e.g. 2026-12-21T14:00, or a day for an all-day event." },
                end: { type: "string", description: "End. Default: one hour after start (all-day: the same day)." },
                all_day: { type: "boolean", description: "All-day event. Default false.", default: false },
                location: { type: "string", description: "Optional location." },
                notes: { type: "string", description: "Optional description." }
            }, required: ["title", "start"] } } });
    }
    return tools;
}

function isCalendarTool(name) {
    return typeof name === 'string' && name.indexOf("calendar_") === 0;
}

function _calPad(n) { return (n < 10 ? "0" : "") + n; }

// "2026-12-21" or "2026-12-21T14:00" -> { date: Date, hasTime }; null if invalid
function _calParse(text) {
    var m = /^(\d{4})-(\d{2})-(\d{2})(?:[T ](\d{1,2}):(\d{2}))?/.exec(String(text || "").trim());
    if (!m) return null;
    var hasTime = m[4] !== undefined;
    var d = new Date(parseInt(m[1], 10), parseInt(m[2], 10) - 1, parseInt(m[3], 10),
                     hasTime ? parseInt(m[4], 10) : 0, hasTime ? parseInt(m[5], 10) : 0, 0, 0);
    if (isNaN(d.getTime())) return null;
    return { date: d, hasTime: hasTime };
}

function _calDay(d) { return d.getFullYear() + "-" + _calPad(d.getMonth() + 1) + "-" + _calPad(d.getDate()); }
function _calTime(d) { return _calPad(d.getHours()) + ":" + _calPad(d.getMinutes()); }
var _CAL_WEEKDAYS = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];

function _calFormat(e) {
    var s = new Date(e.start);
    var line = _CAL_WEEKDAYS[s.getDay()] + " " + _calDay(s) + " ";
    if (e.allDay) {
        line += "(all day)";
    } else {
        var en = new Date(e.end);
        line += _calTime(s) + "-" + _calTime(en);
        if (_calDay(en) !== _calDay(s)) line += " (to " + _calDay(en) + ")";
    }
    line += "  " + e.title;
    if (e.location) line += "  @ " + e.location;
    return line;
}

// Events with start in [from, to] (inclusive days), sorted. callback(events, error)
function _calRange(cal, fromText, toText, defaultDays, callback) {
    var from = fromText ? _calParse(fromText) : { date: new Date(), hasTime: false };
    if (!from) { callback([], "Invalid date \"" + fromText + "\". Use YYYY-MM-DD."); return; }
    var start = new Date(from.date.getFullYear(), from.date.getMonth(), from.date.getDate());
    var to = toText ? _calParse(toText) : null;
    if (toText && !to) { callback([], "Invalid date \"" + toText + "\". Use YYYY-MM-DD."); return; }
    var end = to ? new Date(to.date.getFullYear(), to.date.getMonth(), to.date.getDate())
                 : new Date(start.getFullYear(), start.getMonth(), start.getDate() + defaultDays);
    if (end < start) { callback([], "The end date is before the start date."); return; }
    cal.list(start, end, function(events, err) {
        if (err) { callback([], err); return; }
        events.sort(function(a, b) { return new Date(a.start) - new Date(b.start); });
        callback(events, null);
    });
}

function _calResult(events, callback, emptyText) {
    if (!events.length) { callback(emptyText, false); return; }
    var lines = events.slice(0, CALENDAR_MAX_EVENTS).map(_calFormat);
    if (events.length > CALENDAR_MAX_EVENTS) lines.push("[" + (events.length - CALENDAR_MAX_EVENTS) + " more not shown; narrow the date range]");
    callback(lines.join("\n"), false);
}

// Entry point. callback(text, isError)
function executeCalendarTool(cal, name, args, callback) {
    if (!cal || !cal.enabled) { callback("Calendar access is not enabled in Settings → Assistant.", true); return; }
    args = args || {};
    if (name === "calendar_events") {
        _calRange(cal, args.from, args.to || args.from, 0, function(events, err) {
            if (err) callback(err, true);
            else _calResult(events, callback, "No events in that period.");
        });
    } else if (name === "calendar_search") {
        var q = String(args.query || "").toLowerCase();
        if (!q) { callback("calendar_search called without a query", true); return; }
        _calRange(cal, args.from, args.to, 90, function(events, err) {
            if (err) { callback(err, true); return; }
            var hits = events.filter(function(e) {
                return (e.title + " " + (e.location || "") + " " + (e.notes || "")).toLowerCase().indexOf(q) >= 0;
            });
            _calResult(hits, callback, "No matching events in that period.");
        });
    } else if (name === "calendar_create") {
        if (cal.writeAllowed !== true) { callback("Creating events is not allowed in Settings → Assistant.", true); return; }
        var title = String(args.title || "").trim();
        var start = _calParse(args.start);
        if (!title || !start) { callback("calendar_create needs a title and a valid start (YYYY-MM-DD or YYYY-MM-DDTHH:MM).", true); return; }
        var allDay = args.all_day === true || !start.hasTime;
        var end = args.end ? _calParse(args.end) : null;
        if (args.end && !end) { callback("Invalid end \"" + args.end + "\".", true); return; }
        var endDate = end ? end.date : (allDay ? start.date : new Date(start.date.getTime() + 3600000));
        if (endDate < start.date) { callback("The end is before the start.", true); return; }
        cal.create({ title: title, start: start.date, end: endDate, allDay: allDay,
                     location: String(args.location || ""), notes: String(args.notes || "") },
                   function(ok, message) {
                       callback(ok ? "Created \"" + title + "\" on " + _calDay(start.date) + (allDay ? "" : " " + _calTime(start.date)) + "." : message, !ok);
                   });
    } else {
        callback("Unknown calendar tool: " + name, true);
    }
}
