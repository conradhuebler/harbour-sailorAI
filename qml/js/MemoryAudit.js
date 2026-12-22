// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// The note audit (docs/ASSISTANT.md "Memory", "Note audit"): the request text that asks a model to
// review the notes, the chunking, the cost estimate and the defensive parser of its answer. Pure
// logic, no QML, no database: components/NoteAuditJob.qml sends the requests and turns the findings
// into proposals (MemoryTools.js memoryChangeProposal, kinds note_update / note_remove / note_merge);
// nothing is changed before the user's tap on a card. Never runs by itself (started from the notes
// page). Self-contained (own helpers, every name prefixed memoryAudit / MEMORY_AUDIT_), so it can be
// imported alone by tests/qml/memory_audit_test.qml; also Qt.include'd into LLMApi.js.
// Claude Generated (Dec 22, 2026, maintainer decision "note audit as an option").
//
// What is sent per chunk (at most MEMORY_AUDIT_CHUNK notes, in stored order): one line per note
//   [<id>] pinned · created YYYY-MM-DD · updated YYYY-MM-DD: <text>
// ("pinned · " only for pinned notes; "unknown" for a missing date), today's date and the rules.
// Asked for: a JSON array of { type: "merge"|"update"|"remove", ids: [...], text?, reason }.
// Parser rules (memoryAuditParse): the first JSON array in the answer (also inside a code fence,
// after prose; trailing commas tolerated); per finding: a known type; ids (also a single "id") all
// in this chunk, no repeats; update/remove exactly 1 id, merge 2..5; text for update/merge non-empty,
// at most 500 characters, an update must change the text; a non-empty reason; a pinned note only
// when the reason says why ("pinned"); a note in at most one finding; at most MEMORY_AUDIT_MAX_FINDINGS
// kept. Everything else is dropped and counted (dropped[].why).

var MEMORY_AUDIT_CHUNK = 60;            // notes per request
var MEMORY_AUDIT_MAX_FINDINGS = 15;     // findings kept per request
var MEMORY_AUDIT_TIMEOUT_MS = 60000;    // per request
var MEMORY_AUDIT_NOTE_MAX = 500;        // = MemoryTools.js MEMORY_MAX_NOTE
var MEMORY_AUDIT_REASON_MAX = 300;      // = MemoryTools.js MEMORY_REASON_MAX
var MEMORY_AUDIT_MERGE_MIN = 2;
var MEMORY_AUDIT_MERGE_MAX = 5;
// A finding that touches a pinned note must say why; these words count (en, de, fr, fi)
var MEMORY_AUDIT_PINNED_WORDS = /pinned|pin\b|angeheftet|angepinnt|fixiert|épingl|kiinnit/i;

function _memoryAuditNorm(t) {
    return String(t === undefined || t === null ? "" : t).replace(/\s+/g, " ").replace(/^\s+|\s+$/g, "");
}

function _memoryAuditDay(ms) {
    var n = Number(ms);
    if (!(n > 0) || !isFinite(n)) return "unknown";
    var d = new Date(n);
    var pad = function(x) { return x < 10 ? "0" + x : String(x); };
    return d.getFullYear() + "-" + pad(d.getMonth() + 1) + "-" + pad(d.getDate());
}

// Claude Generated: the notes in chunks of at most `size` (default MEMORY_AUDIT_CHUNK), stored order;
// notes without text are left out
function memoryAuditChunks(notes, size) {
    var n = size > 0 ? Math.floor(size) : MEMORY_AUDIT_CHUNK;
    var list = (notes || []).filter(function(m) { return m && typeof m.text === 'string' && _memoryAuditNorm(m.text) !== ""; });
    var out = [];
    for (var i = 0; i < list.length; i += n) out.push(list.slice(i, i + n));
    return out;
}

// Claude Generated: one note as a line of the request
function memoryAuditNoteLine(m) {
    return "[" + String(m.id) + "] " + (m.pinned === true ? "pinned · " : "") + "created " + _memoryAuditDay(m.created)
         + " · updated " + _memoryAuditDay(m.updated || m.created) + ": " + _memoryAuditNorm(m.text);
}

// Claude Generated: the instruction (system prompt) of an audit request; today: "YYYY-MM-DD"
function memoryAuditInstruction(today) {
    return "You review the saved notes of a user (the long-term memory of their personal assistant). Today is " + String(today || "") + ".\n"
         + "Find only CLEAR problems:\n"
         + "1. Duplicates or near-duplicates: \"merge\" with their ids (" + MEMORY_AUDIT_MERGE_MIN + " to " + MEMORY_AUDIT_MERGE_MAX
         + ") and one merged text that keeps every fact of them.\n"
         + "2. Notes that contradict each other: keep the newer one (see \"updated\"); \"remove\" the older one, or \"update\" it so that it agrees.\n"
         + "3. Outdated notes: a clearly time-bound fact whose date is before today: \"remove\" it (or \"update\" it when part of it still holds).\n"
         + "4. A note that is too long or too vague: \"update\" it with a shorter, clearer text with the same meaning.\n"
         + "Pinned notes are the user's most important notes: leave them alone unless a change is unavoidable, and then the reason must say why "
         + "the pinned note has to change (use the word \"pinned\").\n"
         + "Never invent facts, never change a note that is fine, no changes of style only. A note appears in at most one finding. "
         + "At most " + MEMORY_AUDIT_MAX_FINDINGS + " findings. A new text is the whole note, under " + MEMORY_AUDIT_NOTE_MAX
         + " characters, in the language of the note. The reason is a few words for the user.\n"
         + "Answer ONLY with a JSON array, no other text, for example:\n"
         + "[{\"type\":\"merge\",\"ids\":[\"17\",\"23\"],\"text\":\"…\",\"reason\":\"same fact twice\"},"
         + "{\"type\":\"remove\",\"ids\":[\"31\"],\"reason\":\"the trip was in November\"},"
         + "{\"type\":\"update\",\"ids\":[\"8\"],\"text\":\"…\",\"reason\":\"shorter\"}]\n"
         + "Use the ids exactly as given in brackets. Answer [] when nothing needs to change.";
}

// Claude Generated: the request for one chunk: { instruction, input, ids (the ids of the chunk) }.
// part: { index (1-based), count } or undefined
function memoryAuditRequest(chunk, today, part) {
    var list = chunk || [];
    var head = "Notes" + (part && part.count > 1 ? " (part " + part.index + " of " + part.count + "; the other parts are reviewed separately)" : "")
             + ", one per line: [id] pinned · created · updated: text";
    return {
        instruction: memoryAuditInstruction(today),
        input: head + "\n" + list.map(memoryAuditNoteLine).join("\n"),
        ids: list.map(function(m) { return String(m.id); })
    };
}

// Claude Generated: the cost of an audit of `notes` before it runs: { notes, chunks, chars, tokens }
// (tokens = characters / 4, rounded up: the estimate of Compaction.js; what is sent, not the answer)
function memoryAuditEstimate(notes, today, size) {
    var chunks = memoryAuditChunks(notes, size);
    var chars = 0;
    var count = 0;
    for (var i = 0; i < chunks.length; i++) {
        var r = memoryAuditRequest(chunks[i], today, { index: i + 1, count: chunks.length });
        chars += r.instruction.length + r.input.length;
        count += chunks[i].length;
    }
    return { notes: count, chunks: chunks.length, chars: chars, tokens: Math.ceil(chars / 4) };
}

// Claude Generated: the end index of the JSON array that starts at s[start] ("["), honouring strings;
// -1 when it does not close
function _memoryAuditArrayEnd(s, start) {
    var depth = 0;
    var inStr = false;
    for (var i = start; i < s.length; i++) {
        var c = s.charAt(i);
        if (inStr) {
            if (c === "\\") i++;
            else if (c === "\"") inStr = false;
            continue;
        }
        if (c === "\"") inStr = true;
        else if (c === "[" || c === "{") depth++;
        else if (c === "]" || c === "}") {
            depth--;
            if (depth === 0) return c === "]" ? i : -1;
            if (depth < 0) return -1;
        }
    }
    return -1;
}

function _memoryAuditParseLoose(text) {
    try { return JSON.parse(text); } catch (e) { /* try again without trailing commas */ }
    try { return JSON.parse(text.replace(/,\s*([\]}])/g, "$1")); } catch (e2) { return undefined; }
}

// Claude Generated: the first JSON array in a model answer, parsed, or null. Code fences are
// dropped; prose before and after is ignored; a "[" that does not start a readable array (e.g. in
// prose) is skipped; trailing commas are tolerated.
function memoryAuditExtractArray(text) {
    if (text === undefined || text === null) return null;
    var s = String(text).replace(/```[A-Za-z]*[ \t]*/g, "");
    var from = 0;
    for (var tries = 0; tries < 50; tries++) {
        var a = s.indexOf("[", from);
        if (a < 0) return null;
        var b = _memoryAuditArrayEnd(s, a);
        if (b > a) {
            var v = _memoryAuditParseLoose(s.substring(a, b + 1));
            if (Array.isArray(v)) return v;
        }
        from = a + 1;
    }
    return null;
}

function _memoryAuditIds(f) {
    var raw = Array.isArray(f.ids) ? f.ids : (f.ids !== undefined ? [f.ids] : (f.id !== undefined ? [f.id] : []));
    var out = [];
    for (var i = 0; i < raw.length; i++) {
        var v = raw[i];
        if (typeof v === 'number' && isFinite(v)) v = String(v);
        if (typeof v !== 'string') return null;
        v = v.replace(/^\s+|\s+$/g, "").replace(/^\[|\]$/g, "").replace(/^id\s+/i, "");
        if (!v) return null;
        out.push(v);
    }
    return out;
}

// Claude Generated: the findings of one answer for one chunk. chunk: the notes sent (with id,
// text, pinned). Returns { ok (an array was found), findings: [{ type, ids, text, reason }],
// dropped: [{ index, why }], error } with why one of "shape", "type", "ids", "unknown id", "text",
// "unchanged", "reason", "pinned", "overlap", "too many".
function memoryAuditParse(text, chunk, maxFindings) {
    var arr = memoryAuditExtractArray(text);
    var res = { ok: arr !== null, findings: [], dropped: [], error: "" };
    if (arr === null) { res.error = "no JSON array in the answer"; return res; }
    var max = maxFindings > 0 ? maxFindings : MEMORY_AUDIT_MAX_FINDINGS;
    var byId = {};
    (chunk || []).forEach(function(m) { if (m) byId[String(m.id)] = m; });
    var used = {};
    for (var i = 0; i < arr.length; i++) {
        var f = arr[i];
        var drop = function(why) { res.dropped.push({ index: i, why: why }); };
        if (!f || typeof f !== 'object' || Array.isArray(f)) { drop("shape"); continue; }
        var type = typeof f.type === 'string' ? f.type.toLowerCase().replace(/^\s+|\s+$/g, "") : "";
        if (type !== "merge" && type !== "update" && type !== "remove") { drop("type"); continue; }
        var ids = _memoryAuditIds(f);
        if (!ids) { drop("ids"); continue; }
        var unique = ids.filter(function(x, k) { return ids.indexOf(x) === k; });
        if (unique.length !== ids.length) { drop("ids"); continue; }
        if (type === "merge" ? (ids.length < MEMORY_AUDIT_MERGE_MIN || ids.length > MEMORY_AUDIT_MERGE_MAX) : ids.length !== 1) { drop("ids"); continue; }
        if (ids.some(function(x) { return !byId.hasOwnProperty(x); })) { drop("unknown id"); continue; }
        var t = "";
        if (type !== "remove") {
            t = typeof f.text === 'string' ? _memoryAuditNorm(f.text) : "";
            if (!t || t.length > MEMORY_AUDIT_NOTE_MAX) { drop("text"); continue; }
            if (type === "update" && t === _memoryAuditNorm(byId[ids[0]].text)) { drop("unchanged"); continue; }
        }
        var reason = typeof f.reason === 'string' ? _memoryAuditNorm(f.reason) : "";
        if (!reason) { drop("reason"); continue; }
        if (reason.length > MEMORY_AUDIT_REASON_MAX) reason = reason.substring(0, MEMORY_AUDIT_REASON_MAX - 1) + "…";
        if (ids.some(function(x) { return byId[x].pinned === true; }) && !MEMORY_AUDIT_PINNED_WORDS.test(reason)) { drop("pinned"); continue; }
        if (ids.some(function(x) { return used.hasOwnProperty(x); })) { drop("overlap"); continue; }
        if (res.findings.length >= max) { drop("too many"); continue; }
        ids.forEach(function(x) { used[x] = true; });
        var out = { type: type, ids: ids, reason: reason };
        if (type !== "remove") out.text = t;
        res.findings.push(out);
    }
    return res;
}

// Claude Generated: a short English summary of dropped findings for the log, e.g. "2 unknown id, 1 text"
function memoryAuditDroppedSummary(dropped) {
    var counts = {};
    var order = [];
    (dropped || []).forEach(function(d) {
        if (!counts.hasOwnProperty(d.why)) { counts[d.why] = 0; order.push(d.why); }
        counts[d.why]++;
    });
    return order.map(function(w) { return counts[w] + " " + w; }).join(", ");
}
