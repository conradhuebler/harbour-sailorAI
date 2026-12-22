// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Which assistant notes go into a request (docs/ASSISTANT.md "Memory"). Pure logic, no QML: used by
// ChatPage (system prompt and its token estimate), by memory_search (MemoryTools.js) and by the
// optional model-assisted pick (one short extra request, opt-in). Notes are the normalized objects
// of MemoryTools.js parseMemory: { id, text, pinned, created, updated }.
// Qt.include'd into LLMApi.js, but also imported alone by tests/qml/memory_select_test.qml.
// Claude Generated (Dec 22, 2026; decision "B, and C as opt-in").
//
// Rules of selectNotes (budget = characters of notes per request, default 2000):
//   0. All notes fit the budget: all are shown (pinned first).
//   a. Pinned notes first, newest first, up to 60 % of the budget; the first one that does not fit
//      ends the pinned part (the older ones are left out and counted in leftOutPinned).
//   (C) Ids the model picked (opt-in), in its order, while they fit the budget.
//   b. The other notes scored by word overlap with the query (the user's message, the chat title,
//      the last answer): lowercased, words under 3 characters and German/English stop words
//      dropped, two words match when equal or when the shorter (at least 4 characters) starts the
//      longer ("termin" ~ "termine"). Score = matching query words; ties: most recent
//      (updated, else created). Added while they fit the budget (a long one is skipped).
//   c. Nothing scored (and the model picked nothing): the most recent notes, up to 25 % of the budget.
// Each note costs its length + its id + 6 characters ("- [", "] " and the line break in the prompt).

var MEMORY_SELECT_DEFAULT_BUDGET = 2000;
var MEMORY_SELECT_PINNED_SHARE = 0.6;
var MEMORY_SELECT_RECENT_SHARE = 0.25;
var MEMORY_SELECT_MIN_PREFIX = 4;
var MEMORY_PICK_MAX = 8;            // ids the model may pick
var MEMORY_PICK_EXCERPT = 100;      // characters of a note in the pick request
var MEMORY_PICK_MESSAGE_MAX = 2000; // characters of the user's message in the pick request
var MEMORY_QUERY_PART_MAX = 2000;   // characters per part of the query text

var MEMORY_STOP_WORDS = (
    // English
    "the and for are but not you your yours with this that these those from have has had was were will would "
  + "what when where which who whom how can could should shall may might must about into onto there their "
  + "they them then than also just some any all our ours out its it's his her hers she him been being does did "
  + "done let get got please very much many more most such only own same too here why yes because over under "
  + "again once each other both few nor off per via isn't don't doesn't i'm you're "
  // German
  + "der die das den dem des ein eine einer eines einem einen und oder aber nicht ist sind war waren wird werden "
  + "wurde wurden hat haben hatte hatten ich du er sie es wir ihr mich mir dich dir uns euch sich mein meine "
  + "meinen meinem meiner meines dein deine deinen deinem deiner sein seine seinen seinem seiner ihre ihren "
  + "ihrem ihrer unser unsere mit von für fuer auf aus bei nach vor zum zur über ueber unter wie was wer wen "
  + "wem wo wann warum weshalb auch noch schon nur doch mal bitte kann kannst können könnte soll sollte muss "
  + "musst will willst gibt dass daß wenn als also nein hier dort sehr ganz etwas dann denn weil durch gegen "
  + "ohne bis beim vom ins im am an um zu ob man jetzt immer"
).split(" ");

var _memoryStopSet = null;

function _memoryIsStopWord(w) {
    if (!_memoryStopSet) {
        _memoryStopSet = {};
        for (var i = 0; i < MEMORY_STOP_WORDS.length; i++) if (MEMORY_STOP_WORDS[i]) _memoryStopSet[MEMORY_STOP_WORDS[i]] = true;
    }
    return _memoryStopSet.hasOwnProperty(w);
}

// Claude Generated: the words of a text for matching: lowercased, split at everything that is not a
// letter (Latin incl. umlauts/accents) or digit, without words under 3 characters and stop words,
// each word once
function memoryQueryWords(text) {
    var parts = String(text === undefined || text === null ? "" : text).toLowerCase()
                .split(/[^0-9a-z\u00c0-\u024f\u00df']+/);
    var out = [];
    var seen = {};
    for (var i = 0; i < parts.length; i++) {
        var w = parts[i].replace(/^'+|'+$/g, "");
        if (w.length < 3 || _memoryIsStopWord(w) || seen.hasOwnProperty(w)) continue;
        seen[w] = true;
        out.push(w);
    }
    return out;
}

// Claude Generated: equal, or the shorter word (at least 4 characters) starts the longer one
function memoryWordsMatch(a, b) {
    if (a === b) return true;
    var s = a.length <= b.length ? a : b;
    var l = a.length <= b.length ? b : a;
    return s.length >= MEMORY_SELECT_MIN_PREFIX && l.indexOf(s) === 0;
}

// Claude Generated: how many of queryWords match a word of the note
function memoryScoreNote(note, queryWords) {
    if (!queryWords || !queryWords.length) return 0;
    var words = memoryQueryWords(note && note.text);
    var score = 0;
    for (var i = 0; i < queryWords.length; i++) {
        for (var j = 0; j < words.length; j++) {
            if (memoryWordsMatch(queryWords[i], words[j])) { score++; break; }
        }
    }
    return score;
}

function memoryRecency(note) {
    return (note && (note.updated || note.created)) || 0;
}

// Characters of one note line in the prompt: "- [<id>] <text>" and the line break (the id in
// brackets since Dec 22, 2026, for memory_update / memory_remove). Claude Generated
function memoryNoteCost(note) {
    return String((note && note.text) || "").length + String((note && note.id !== undefined && note.id !== null) ? note.id : "").length + 6;
}

// Claude Generated: the query text for the selection: the user's message, the chat/task title and
// the last answer, each cut to MEMORY_QUERY_PART_MAX characters
function memoryQueryText(userMessage, title, lastAnswer) {
    var parts = [userMessage, title, lastAnswer].map(function(p) {
        var s = String(p === undefined || p === null ? "" : p);
        return s.length > MEMORY_QUERY_PART_MAX ? s.substring(0, MEMORY_QUERY_PART_MAX) : s;
    });
    return parts.join("\n");
}

// Claude Generated: true when the notes do not all fit the budget (only then a selection, and the
// optional model pick, is needed)
function memoryNeedsSelection(notes, budgetChars) {
    var budget = budgetChars > 0 ? budgetChars : MEMORY_SELECT_DEFAULT_BUDGET;
    var n = 0;
    for (var i = 0; i < (notes || []).length; i++) n += memoryNoteCost(notes[i]);
    return n > budget;
}

// Claude Generated: the notes for one request. opts (optional): { pickedIds: [id, ...] } from the
// model pick. Returns { notes (in prompt order), shown, total, leftOut, leftOutPinned, pinnedShown,
// pickedShown, matched (notes with a score), fallback (rule c used), chars (cost of the shown),
// allFit, budget }.
function selectNotes(notes, queryText, budgetChars, opts) {
    var all = (notes || []).filter(function(n) { return n && typeof n.text === 'string' && n.text.length; });
    var budget = budgetChars > 0 ? budgetChars : MEMORY_SELECT_DEFAULT_BUDGET;
    var r = { notes: [], shown: 0, total: all.length, leftOut: 0, leftOutPinned: 0, pinnedShown: 0, pickedShown: 0,
              matched: 0, fallback: false, chars: 0, allFit: false, budget: budget };
    var byRecency = function(a, b) { return memoryRecency(b) - memoryRecency(a); };
    var taken = {};
    var take = function(n) { r.notes.push(n); r.chars += memoryNoteCost(n); taken[n.id] = true; };
    var fits = function(n) { return r.chars + memoryNoteCost(n) <= budget; };

    if (!memoryNeedsSelection(all, budget)) {
        all.filter(function(n) { return n.pinned; }).forEach(take);
        r.pinnedShown = r.notes.length;
        all.filter(function(n) { return !n.pinned; }).forEach(take);
        r.allFit = true;
        r.shown = r.notes.length;
        return r;
    }

    // a. pinned, newest first, up to 60 %
    var pinned = all.filter(function(n) { return n.pinned; }).sort(byRecency);
    var pinCap = Math.floor(budget * MEMORY_SELECT_PINNED_SHARE);
    for (var i = 0; i < pinned.length; i++) {
        if (r.chars + memoryNoteCost(pinned[i]) > pinCap) break;
        take(pinned[i]);
    }
    r.pinnedShown = r.notes.length;
    r.leftOutPinned = pinned.length - r.pinnedShown;

    var rest = all.filter(function(n) { return !n.pinned; });
    // (C) the model's pick
    var picked = (opts && opts.pickedIds) || [];
    for (var p = 0; p < picked.length; p++) {
        for (var q = 0; q < rest.length; q++) {
            if (String(rest[q].id) === String(picked[p]) && !taken[rest[q].id] && fits(rest[q])) {
                take(rest[q]);
                r.pickedShown++;
                break;
            }
        }
    }

    // b. word overlap
    var words = memoryQueryWords(queryText);
    var scored = [];
    for (var k = 0; k < rest.length; k++) {
        var s = memoryScoreNote(rest[k], words);
        if (s > 0) scored.push({ note: rest[k], score: s });
    }
    r.matched = scored.length;
    scored.sort(function(a, b) { return (b.score - a.score) || byRecency(a.note, b.note); });
    for (var m = 0; m < scored.length; m++) {
        if (!taken[scored[m].note.id] && fits(scored[m].note)) take(scored[m].note);
    }

    // c. nothing matched: the most recent, up to 25 %
    if (scored.length === 0 && r.pickedShown === 0) {
        r.fallback = true;
        var cap = Math.floor(budget * MEMORY_SELECT_RECENT_SHARE);
        var used = 0;
        var recent = rest.slice().sort(byRecency);
        for (var t = 0; t < recent.length; t++) {
            var c = memoryNoteCost(recent[t]);
            if (taken[recent[t].id] || used + c > cap || !fits(recent[t])) continue;
            take(recent[t]);
            used += c;
        }
    }
    r.shown = r.notes.length;
    r.leftOut = r.total - r.shown;
    return r;
}

// Claude Generated: memory_search over ALL notes: the word score of the selection, plus 2 when the
// whole query occurs in the note (case and white space ignored). Best first; ties: pinned, then most
// recent. Returns { notes (at most limit), matches (all notes with a score) }.
function memorySearchNotes(notes, query, limit) {
    var q = String(query === undefined || query === null ? "" : query).replace(/\s+/g, " ").replace(/^\s+|\s+$/g, "").toLowerCase();
    var words = memoryQueryWords(q);
    var hits = [];
    for (var i = 0; i < (notes || []).length; i++) {
        var n = notes[i];
        if (!n || typeof n.text !== 'string') continue;
        var s = memoryScoreNote(n, words);
        if (q.length >= 2 && n.text.replace(/\s+/g, " ").toLowerCase().indexOf(q) >= 0) s += 2;
        if (s > 0) hits.push({ note: n, score: s });
    }
    hits.sort(function(a, b) {
        return (b.score - a.score) || ((b.note.pinned ? 1 : 0) - (a.note.pinned ? 1 : 0)) || (memoryRecency(b.note) - memoryRecency(a.note));
    });
    var max = limit > 0 ? limit : hits.length;
    return { notes: hits.slice(0, max).map(function(h) { return h.note; }), matches: hits.length };
}

// Claude Generated: the optional model pick (C): the request for the chat's model. Lists the
// NON-pinned notes as "<number>. <first 100 characters>"; numbers, not the long stored ids, so the
// model can copy them reliably. Returns { instruction, input, ids (ids[number-1] = note id), count }.
function memoryPickRequest(notes, userMessage) {
    var cand = (notes || []).filter(function(n) { return n && !n.pinned && typeof n.text === 'string' && n.text.length; });
    var lines = [];
    var ids = [];
    for (var i = 0; i < cand.length; i++) {
        var t = cand[i].text.replace(/\s+/g, " ");
        if (t.length > MEMORY_PICK_EXCERPT) t = t.substring(0, MEMORY_PICK_EXCERPT) + "…";
        lines.push((i + 1) + ". " + t);
        ids.push(String(cand[i].id));
    }
    var msg = String(userMessage === undefined || userMessage === null ? "" : userMessage);
    if (msg.length > MEMORY_PICK_MESSAGE_MAX) msg = msg.substring(0, MEMORY_PICK_MESSAGE_MAX) + " [...]";
    return {
        instruction: "You choose which of the user's saved notes help to answer their next message. "
                   + "Answer ONLY with a JSON array of at most " + MEMORY_PICK_MAX + " note numbers, most useful first, e.g. [3, 12]. "
                   + "Answer [] when none helps. No other text.",
        input: "Notes:\n" + lines.join("\n") + "\n\nThe user's next message:\n" + msg,
        ids: ids,
        count: ids.length
    };
}

// Claude Generated: the model's answer to memoryPickRequest as note ids, or null when it cannot be
// read (then the caller uses the rule-based selection). Accepts the first [...] in the text (also
// inside a code fence), numbers or numeric strings; unknown numbers and repeats are dropped; at most
// `max` (default MEMORY_PICK_MAX). [] is a valid answer ("none helps").
function memoryParsePickedIds(text, ids, max) {
    if (text === undefined || text === null) return null;
    var s = String(text);
    var a = s.indexOf("[");
    var b = a >= 0 ? s.indexOf("]", a) : -1;
    if (a < 0 || b < 0) return null;
    var inner = s.substring(a, b + 1);
    var arr = null;
    try { arr = JSON.parse(inner); } catch (e) { arr = null; }
    if (arr === null) {
        // e.g. [3, 12,] or [#3, #12]: the integers in the brackets
        var nums = inner.match(/\d+/g);
        if (!nums && /^\[\s*\]$/.test(inner)) nums = [];
        if (!nums) return null;
        arr = nums;
    }
    if (!Array.isArray(arr)) return null;
    var cap = max > 0 ? max : MEMORY_PICK_MAX;
    var out = [];
    for (var i = 0; i < arr.length && out.length < cap; i++) {
        var v = arr[i];
        if (typeof v === 'string' && /^\s*\d+\s*$/.test(v)) v = parseInt(v, 10);
        if (typeof v !== 'number' || v % 1 !== 0 || v < 1 || v > (ids || []).length) continue;
        var id = String(ids[v - 1]);
        if (out.indexOf(id) < 0) out.push(id);
    }
    return out;
}
