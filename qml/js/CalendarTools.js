// Copyright (C) 2025 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Calendar tools for the agent loop: calendar_events / calendar_search / calendar_create.
// They use the Sailfish OS calendar (all synced accounts, e.g. Exchange) through
// components/CalendarAccess.qml, which ChatPage passes in as cfg.calendar:
//   { enabled, writeAllowed, writeNotebook, notebooks(), list(fromDate, toDate, cb(events, err)),
//     create(event, cb(ok, msg)) }
// Reading covers all calendars. Writing goes ONLY into the one calendar (notebook) the user chose
// in Settings -> Assistant (writeNotebook = its uid; notebooks() = [{ uid, name, readOnly }] as the
// phone lists them now). calendar_create is offered while writeAllowed is true; it refuses with a
// clear text when no usable calendar is chosen, and never falls back to the default calendar.
// Action levels (docs/ASSISTANT.md "Action levels and proposal cards"): with cal.ask = true
// (setting "Ask before adding events", always in unattended runs) calendar_create does NOT write;
// it stores a proposal through cal.propose(payload, cb(id, error)) and the user decides on a card
// in the chat (js/Proposals.js accepts it later through the same checks).
// Claude Generated.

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
        var target = calendarWriteTarget(cal);
        var what = !target.ok
                ? "Creating events is not possible right now: " + target.reason + " Calling this tool only returns that explanation. "
                : cal.ask === true
                ? "Propose a new event for the user's calendar \"" + target.notebook.name
                  + "\". The event is NOT created: it is shown to the user as a card with buttons in the chat, and the user decides "
                  + "whether to add it. Tell the user it is a proposal waiting for their decision; never say it was added. "
                : "Create a new event in the user's calendar \"" + target.notebook.name
                  + "\" (the only calendar you may write to; tell the user this name). ";
        tools.push({ type: "function", function: {
            name: "calendar_create",
            description: what + dates,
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

// Claude Generated: the one calendar new events may go into. Returns
// { ok: true, notebook: { uid, name, readOnly } } or { ok: false, notebook, reason } where reason
// is a sentence for the model (what is wrong and that the user chooses the calendar in Settings).
var CALENDAR_CHOOSE_HINT = "The user must choose a writable calendar in Settings → Assistant → \"Calendar for new events\". Tell the user so; do not create the event anywhere else.";
function calendarWriteTarget(cal) {
    if (!cal || cal.enabled !== true)
        return { ok: false, notebook: null, reason: "Calendar access is not enabled in Settings → Assistant." };
    if (cal.writeAllowed !== true)
        return { ok: false, notebook: null, reason: "Creating events is switched off in Settings → Assistant (\"Allow creating events\")." };
    var uid = String(cal.writeNotebook || "");
    if (!uid)
        return { ok: false, notebook: null, reason: "No calendar is chosen for new events. " + CALENDAR_CHOOSE_HINT };
    var list = [];
    try { list = typeof cal.notebooks === 'function' ? (cal.notebooks() || []) : []; } catch (e) { list = []; }
    if (!list.length)
        return { ok: false, notebook: null, reason: "The phone's list of calendars is not available (yet), so the chosen calendar cannot be checked. Nothing was created; try again in a moment. If it persists: " + CALENDAR_CHOOSE_HINT };
    var nb = null;
    for (var i = 0; i < list.length; i++) if (list[i] && String(list[i].uid) === uid) { nb = list[i]; break; }
    if (!nb)
        return { ok: false, notebook: null, reason: "The calendar chosen for new events no longer exists on the phone. " + CALENDAR_CHOOSE_HINT };
    if (nb.readOnly === true)
        return { ok: false, notebook: nb, reason: "The calendar \"" + nb.name + "\" chosen for new events is read-only. " + CALENDAR_CHOOSE_HINT };
    return { ok: true, notebook: nb, reason: "" };
}

// Claude Generated: one sentence for the assistant system prompt about writing events; "" when
// writing is off (then the tool is not offered at all).
function calendarWritePromptLine(cal) {
    if (!cal || cal.enabled !== true || cal.writeAllowed !== true) return "";
    var t = calendarWriteTarget(cal);
    if (t.ok && cal.ask === true)
        return "calendar_create only PROPOSES an event for the user's calendar \"" + t.notebook.name
               + "\": the user sees a card in the chat and decides. Until then nothing is in the calendar; say \"proposed\", never \"added\". All calendars can be read.";
    if (t.ok) return "New calendar events (calendar_create) go only into the user's calendar \"" + t.notebook.name
                     + "\"; name that calendar when you create an event. All calendars can be read.";
    return "Creating calendar events is switched on but not possible now: " + t.reason;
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
        var target = calendarWriteTarget(cal);
        if (!target.ok) { callback("Not created. " + target.reason, true); return; }
        var ev = calendarEventFromArgs(args);
        if (!ev.ok) { callback(ev.error, true); return; }
        var nb = target.notebook;
        var when = _calDay(ev.start) + (ev.allDay ? "" : " " + _calTime(ev.start));
        if (cal.ask === true) {
            // Proposal level: nothing is written; the user decides on the card. Claude Generated
            if (typeof cal.propose !== 'function') {
                callback("Not created and not proposed: proposals are not available in this chat.", true);
                return;
            }
            cal.propose(calendarProposalPayload(ev, nb), function(id, err) {
                if (!id) { callback("Not created and not proposed: " + (err || "the proposal could not be stored."), true); return; }
                callback("PROPOSED only, NOT created: \"" + ev.title + "\" on " + when + " for calendar \"" + nb.name
                         + "\". The user sees it as a card with buttons in this chat and decides whether to add it. "
                         + "Tell the user it is a proposal waiting for their decision; never say it was added to the calendar.", false);
            });
            return;
        }
        cal.create({ title: ev.title, start: ev.start, end: ev.end, allDay: ev.allDay,
                     location: ev.location, notes: ev.notes,
                     notebookUid: String(nb.uid), notebookName: String(nb.name || "") },
                   function(ok, message) {
                       callback(ok ? "Created \"" + ev.title + "\" on " + when
                                     + " in calendar \"" + nb.name + "\"."
                                   : "Not created. " + message, !ok);
                   });
    } else {
        callback("Unknown calendar tool: " + name, true);
    }
}

// Claude Generated: the event of calendar_create arguments (also the stored payload of a proposal,
// see calendarProposalArgs). Returns { ok: true, title, start (Date), end (Date), allDay, location,
// notes } or { ok: false, error } with the same texts the tool always returned.
function calendarEventFromArgs(args) {
    args = args || {};
    var title = String(args.title || "").trim();
    var start = _calParse(args.start);
    if (!title || !start) return { ok: false, error: "calendar_create needs a title and a valid start (YYYY-MM-DD or YYYY-MM-DDTHH:MM)." };
    var allDay = args.all_day === true || !start.hasTime;
    var end = args.end ? _calParse(args.end) : null;
    if (args.end && !end) return { ok: false, error: "Invalid end \"" + args.end + "\"." };
    var endDate = end ? end.date : (allDay ? start.date : new Date(start.date.getTime() + 3600000));
    if (endDate < start.date) return { ok: false, error: "The end is before the start." };
    return { ok: true, title: title, start: start.date, end: endDate, allDay: allDay,
             location: String(args.location || ""), notes: String(args.notes || "") };
}

// Claude Generated: "YYYY-MM-DD" (all day) or "YYYY-MM-DDTHH:MM" of a Date, local time
function calendarIsoText(d, allDay) {
    return _calDay(d) + (allDay ? "" : "T" + _calTime(d));
}

// Claude Generated: the stored payload of an event proposal (proposals.payload, JSON): the event in
// the tool's own argument format plus the calendar it was proposed for (for display only: accepting
// re-checks the calendar chosen at that time).
function calendarProposalPayload(ev, nb) {
    return { title: ev.title, start: calendarIsoText(ev.start, ev.allDay), end: calendarIsoText(ev.end, ev.allDay),
             allDay: ev.allDay === true, location: ev.location || "", notes: ev.notes || "",
             calendarUid: nb ? String(nb.uid || "") : "", calendarName: nb ? String(nb.name || "") : "" };
}

// Claude Generated: a stored payload back as calendar_create arguments
function calendarProposalArgs(p) {
    p = p || {};
    return { title: p.title, start: p.start, end: p.end, all_day: p.allDay === true, location: p.location, notes: p.notes };
}
