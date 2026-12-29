// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// The action dashboard ("To review", pages/ReviewPage.qml; docs/ASSISTANT.md "To review: the
// action dashboard"). Pure functions over the rows of app.pendingActions() and over database rows
// as SimpleDatabase builds them; no QML, no database, no logging, no texts for the user (the page
// translates). harbour-sailorAI.qml orders the rows with orderRows(), so the cover count, the
// Assistant tab count and the page read the same list. ES5 only (Qt 5.6 on the device).
// Claude Generated.
.pragma library

// Section order of the dashboard: events first (they have a date), then note proposals, then
// changes of existing notes ("Note changes", Dec 22, 2026), then mail drafts ("Mail drafts", Dec 23,
// 2026), then to-dos, then tasks
var KIND_ORDER = ["proposal-event", "proposal-note", "proposal-note-change", "proposal-mail", "todo-proposed", "todo-done", "task-due"];
// Kinds with a "Dismiss all": dismissing only drops a suggestion, nothing is written outside the
// app. Never a bulk accept; "done" suggestions and due tasks are decided one by one.
var BULK_DISMISS_KINDS = ["proposal-event", "proposal-note", "proposal-note-change", "proposal-mail", "todo-proposed"];
var DONE_TODAY_LIMIT = 5;

// Claude Generated: position of a kind in the dashboard; unknown kinds come last
function kindRank(kind) {
    var i = KIND_ORDER.indexOf(kind);
    return i >= 0 ? i : KIND_ORDER.length;
}

// Claude Generated: a pending row with its origin fields filled from the database row it carries
// (row.item): conversationId / messageId (0 = none) and when (ms; 0 = unknown).
//   proposal-event  the chat and bot message of the card, time of the proposal
//   proposal-note   the same for a note proposal (memory_propose)
//   proposal-note-change  the same for a change of a note (memory_update / memory_remove; the note
//                   audit has no chat: fromAudit = true)
//   proposal-mail   the same for a mail draft (mail_draft)
//   todo-proposed   the chat whose todo_add made it (todos.conversation_id), time it was made
//   todo-done       the chat whose todo_done suggested it (todos.done_conversation_id), time of
//                   the last change of the item (there is no own timestamp for the suggestion)
//   task-due        no chat (the run has not started)
function withOrigin(row) {
    var it = (row && row.item) || {};
    var out = {};
    for (var k in row) out[k] = row[k];
    out.conversationId = 0;
    out.messageId = 0;
    out.when = 0;
    out.fromAudit = false;
    if (row.kind === "proposal-event" || row.kind === "proposal-note" || row.kind === "proposal-note-change" || row.kind === "proposal-mail") {
        out.conversationId = it.conversation_id > 0 ? it.conversation_id : 0;
        out.messageId = it.message_id > 0 ? it.message_id : 0;
        out.when = it.created_at || 0;
        out.fromAudit = !!(it.payload && it.payload.source === "audit");   // Claude Generated
    } else if (row.kind === "todo-proposed") {
        out.conversationId = it.conversation_id > 0 ? it.conversation_id : 0;
        out.when = it.created_at || 0;
    } else if (row.kind === "todo-done") {
        out.conversationId = it.done_conversation_id > 0 ? it.done_conversation_id : 0;
        out.when = it.updated_at || 0;
    }
    return out;
}

// Claude Generated: the rows in dashboard order. Sections by KIND_ORDER; event proposals by the
// start of the event, earliest first (row.due = 'YYYY-MM-DD[ HH:MM]'; an all-day event sorts
// before the timed ones of its day; no start = last), then by proposal time and id; every other
// kind keeps the order it came in. Returns a new array.
function orderRows(rows) {
    var list = (rows || []).map(function(r, i) { return { r: r, i: i }; });
    list.sort(function(a, b) {
        var ka = kindRank(a.r.kind), kb = kindRank(b.r.kind);
        if (ka !== kb) return ka - kb;
        if (a.r.kind === "proposal-event") {
            var da = String(a.r.due || ""), db = String(b.r.due || "");
            if (da !== db) {
                if (da === "") return 1;
                if (db === "") return -1;
                return da < db ? -1 : 1;
            }
            var wa = a.r.when || 0, wb = b.r.when || 0;
            if (wa !== wb) return wa - wb;
            if (a.r.id !== b.r.id) return a.r.id - b.r.id;
        }
        return a.i - b.i;   // Array.sort is not stable in every engine
    });
    return list.map(function(x) { return x.r; });
}

// Claude Generated: { kind: number of rows } for the section headers
function sectionCounts(rows) {
    var out = {};
    (rows || []).forEach(function(r) { out[r.kind] = (out[r.kind] || 0) + 1; });
    return out;
}

function canBulkDismiss(kind) {
    return BULK_DISMISS_KINDS.indexOf(kind) >= 0;
}

// Claude Generated: the ids a "Dismiss all" of this kind covers, taken when the user taps the
// menu entry: a row that arrives during the remorse countdown is not dismissed unseen.
function bulkDismissIds(rows, kind) {
    if (!canBulkDismiss(kind)) return [];
    return (rows || []).filter(function(r) { return r.kind === kind; }).map(function(r) { return r.id; });
}

// Claude Generated: where a row came from. conv = SimpleDatabase.conversationInfo(id) or null.
// { type, name, day, conversationId, messageId }
//   type "schedule"   a due task (no chat yet)
//        "audit"      a proposal of the note audit (row.fromAudit; no chat)
//        "none"       no chat known, or the chat was deleted
//        "assistant"  a day of the assistant (name = its stored title, day = ISO day)
//        "task"       a task run (name = the task's name, else the run's)
//        "chat"       a normal chat
function originOf(row, conv) {
    var out = { type: "none", name: "", day: "", conversationId: 0, messageId: 0 };
    if (!row) return out;
    if (row.kind === "task-due") { out.type = "schedule"; return out; }
    if (row.fromAudit === true) { out.type = "audit"; return out; }   // Claude Generated
    if (!(row.conversationId > 0) || !conv || conv.id !== row.conversationId) return out;
    out.conversationId = conv.id;
    out.messageId = row.messageId > 0 ? row.messageId : 0;
    if (conv.kind === "assistant") {
        out.type = "assistant";
        out.name = String(conv.name || "");
        out.day = String(conv.day || "");
    } else if (conv.kind === "task") {
        out.type = "task";
        out.name = String(conv.task_name || conv.name || "");
    } else {
        out.type = "chat";
        out.name = String(conv.name || "");
    }
    return out;
}

// Claude Generated: local midnight of the day of `now` (a Date or ms), in ms
function dayStart(now) {
    var d = now instanceof Date ? new Date(now.getTime()) : new Date(now || Date.now());
    d.setHours(0, 0, 0, 0);
    return d.getTime();
}

function _proposalTitle(p) {
    var pl = (p && p.payload) || {};
    if (p.kind === "note") return String(pl.text || "");   // Claude Generated
    // Claude Generated: the new text of a change or merge, the text of a removed note
    if (p.kind === "note_update") return String(pl.after || "");
    if (p.kind === "note_remove" || p.kind === "note_merge") return String(pl.text || "");
    if (p.kind === "mail_draft") return String(pl.subject || "");   // Claude Generated (Dec 23, 2026)
    var ev = p.kind === "event_update" ? pl.before : p.kind === "event_delete" ? pl.snapshot : pl;
    return String((ev && ev.title) || "");
}

// Claude Generated: the "Done today" rows: what the user decided since `sinceMs` (local midnight),
// newest first, at most `limit` (default DONE_TODAY_LIMIT).
//   proposals  rows of the proposals table: 'accepted' and 'dismissed' with decided_at >= sinceMs
//              ('failed' is still open and stays in its section; 'pending' is undecided). An
//              accepted row with an empty result is still being written and is left out; a
//              result "unconfirmed:<calendar>" gives outcome "unconfirmed" (sent, but the phone
//              did not confirm it)
//   todos      rows of the todos table: status 'done' with done_by 'assistant' and done_at >=
//              sinceMs = a "done" suggestion the user accepted
// Not here, because the tables keep no trace of the decision: an accepted to-do suggestion (it
// becomes an ordinary open item), a dismissed one (the row is deleted) and a rejected "done"
// suggestion (the flag is cleared).
// Returns [{ source: "proposal"|"todo", id, proposalKind, outcome: "accepted"|"unconfirmed"|"dismissed",
//            title, when, conversationId, messageId, fromAudit }]
function doneToday(proposals, todos, sinceMs, limit) {
    var out = [];
    (proposals || []).forEach(function(p) {
        if (!p || (p.status !== "accepted" && p.status !== "dismissed")) return;
        if (!(p.decided_at >= sinceMs)) return;
        var result = String(p.result || "");
        if (p.status === "accepted" && result === "") return;
        var outcome = p.status === "accepted" && result.indexOf("unconfirmed:") === 0 ? "unconfirmed" : p.status;
        out.push({ source: "proposal", id: p.id, proposalKind: String(p.kind || ""), outcome: outcome,
                   title: _proposalTitle(p), when: p.decided_at,
                   conversationId: p.conversation_id > 0 ? p.conversation_id : 0,
                   messageId: p.message_id > 0 ? p.message_id : 0,
                   fromAudit: !!(p.payload && p.payload.source === "audit") });
    });
    (todos || []).forEach(function(t) {
        if (!t || t.status !== "done" || t.done_by !== "assistant") return;
        if (!(t.done_at >= sinceMs)) return;
        out.push({ source: "todo", id: t.id, proposalKind: "", outcome: "accepted",
                   title: String(t.title || ""), when: t.done_at,
                   conversationId: t.done_conversation_id > 0 ? t.done_conversation_id : 0, messageId: 0, fromAudit: false });
    });
    out.sort(function(a, b) {
        if (a.when !== b.when) return b.when - a.when;
        if (a.source !== b.source) return a.source < b.source ? -1 : 1;
        return b.id - a.id;
    });
    var n = limit > 0 ? limit : DONE_TODAY_LIMIT;
    return out.slice(0, n);
}

// Claude Generated: "kind:id" of every row, to tell whether the list changed (then the page
// rebuilds its model) or only the content of the rows (then it refreshes them in place)
function rowKeys(rows) {
    return (rows || []).map(function(r) { return r.kind + ":" + r.id; }).join(",");
}
