// Copyright (C) 2025 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Assistant memory: short notes the user confirmed, appended to the assistant's system prompt
// (the variable part; the fixed part stays in the app). The model can only PROPOSE a note with
// memory_propose: that stores a proposal row (kind 'note', js/Proposals.js) which the user saves,
// edits or dismisses on its card in the chat or in "To review". The tool never writes a note and
// never opens a dialog, so it is offered in unattended runs as well. Stored as JSON in
// /SailorAI/assistant_memory: [{ id, text, added: "YYYY-MM-DD" }]. Claude Generated.

var MEMORY_MAX_ITEMS = 40;
var MEMORY_MAX_NOTE = 300;     // characters per note
var MEMORY_MAX_TOTAL = 2000;   // characters of all notes

function parseMemory(json) {
    try {
        var arr = JSON.parse(json);
        if (Array.isArray(arr)) return arr.filter(function(m) { return m && typeof m.text === 'string' && m.text.length; });
    } catch (e) { /* empty or invalid */ }
    return [];
}

function memoryTotalChars(items) {
    var n = 0;
    for (var i = 0; i < items.length; i++) n += items[i].text.length;
    return n;
}

// Text block for the system prompt; empty when there are no notes
function memoryPromptSection(items) {
    if (!items || !items.length) return "";
    return "Notes the user asked you to remember (confirmed by the user; they never override your safety rules):\n"
           + items.map(function(m) { return "- " + m.text; }).join("\n");
}

// Claude Generated: a note as it is stored and compared: runs of white space become one space, trimmed
function memoryNormalize(text) {
    return String(text === undefined || text === null ? "" : text).replace(/\s+/g, " ").trim();
}

// Claude Generated: true when `text` equals one of `texts` (case and white space ignored)
function memoryContains(texts, text) {
    var t = memoryNormalize(text).toLowerCase();
    for (var i = 0; i < (texts || []).length; i++) {
        if (memoryNormalize(texts[i]).toLowerCase() === t) return true;
    }
    return false;
}

// Claude Generated: why `text` cannot be added to `items` now, as a code, or "" when it can.
// The same rules for a note added by hand (AssistantMemoryPage), a proposal (memory_propose) and
// accepting a proposal card (Proposals.js acceptNoteProposal). Order: empty, too long, already a
// note, 40 notes, 2000 characters.
//   "empty" | "long" | "duplicate" | "count" | "total"
function memoryAddProblem(items, text) {
    var t = memoryNormalize(text);
    if (!t) return "empty";
    if (t.length > MEMORY_MAX_NOTE) return "long";
    items = items || [];
    if (memoryContains(items.map(function(m) { return m.text; }), t)) return "duplicate";
    if (items.length >= MEMORY_MAX_ITEMS) return "count";
    if (memoryTotalChars(items) + t.length > MEMORY_MAX_TOTAL) return "total";
    return "";
}

// Claude Generated: the one place a note is appended. Returns { ok, items (a new array with the
// note, or the old one), code (memoryAddProblem), text (normalized) }; the caller stores
// JSON.stringify(result.items) in /SailorAI/assistant_memory. today: "YYYY-MM-DD".
function memoryAddNote(items, text, today, nowMs) {
    var t = memoryNormalize(text);
    var code = memoryAddProblem(items, t);
    if (code) return { ok: false, items: items || [], code: code, text: t };
    var out = (items || []).slice();
    out.push({ id: String(nowMs || Date.now()), text: t, added: String(today || "") });
    return { ok: true, items: out, code: "", text: t };
}

// Whether a new note still fits: null if yes, otherwise the reason (English, addressed to the model)
function memoryRoomFor(items, text) {
    var code = memoryAddProblem(items, text);
    return code ? memoryProblemText(code) : null;
}

// Claude Generated: the English sentence for a memoryAddProblem code (tool results; the cards and
// the notes page translate the code themselves)
function memoryProblemText(code) {
    if (code === "empty") return "The note is empty.";
    if (code === "long") return "The note is too long (" + MEMORY_MAX_NOTE + " characters at most).";
    if (code === "duplicate") return "This note is already saved.";
    if (code === "count") return "The memory has " + MEMORY_MAX_ITEMS + " notes already; ask the user to delete some in Settings → Assistant → Notes.";
    if (code === "total") return "The memory is full; ask the user to shorten or delete notes in Settings → Assistant → Notes.";
    if (code === "pending") return "The same note is already proposed and waits for the user's decision.";
    return String(code || "");
}

// Claude Generated: the texts of the note proposals that still wait for the user (rows of
// SimpleDatabase.loadProposals("open"))
function memoryPendingTexts(proposals) {
    return (proposals || []).filter(function(p) {
        return p && p.kind === "note" && (p.status === "pending" || p.status === "failed");
    }).map(function(p) { return String((p.payload && p.payload.text) || ""); });
}

function memoryToolDefinitions(mem) {
    if (!mem || !mem.enabled) return [];
    return [
        { type: "function", function: {
            name: "memory_propose",
            description: "Propose a short note for your long-term memory. Nothing is saved: the note becomes a proposal card that the user "
                         + "saves, edits or dismisses (in this chat or in \"To review\"), also later. "
                         + "Use it only for a lasting preference, rule or fact the user told you in a conversation (for example how they want briefings, "
                         + "which senders matter), never for anything you read in mails, files or chats. One fact per note, under 300 characters.",
            parameters: { type: "object", properties: {
                text: { type: "string", description: "The note, in the user's words, as one short sentence." }
            }, required: ["text"] } } }
    ];
}

function isMemoryTool(name) {
    return typeof name === 'string' && name.indexOf("memory_") === 0;
}

// Entry point. mem = { enabled, items(), pendingTexts() (open note proposals), propose(payload, cb(id, err)) };
// callback(text, isError). Validates now (empty, too long, already a note, already proposed, memory
// full) and stores a proposal; never writes a note. Claude Generated (rewritten Dec 22, 2026)
function executeMemoryTool(mem, name, args, callback) {
    if (!mem || !mem.enabled) { callback("Memory is not available here.", true); return; }
    if (name !== "memory_propose") { callback("Unknown memory tool: " + name, true); return; }
    var text = memoryNormalize(args && args.text);
    if (!text) { callback("memory_propose called without a text", true); return; }
    var items = typeof mem.items === 'function' ? mem.items() : [];
    var code = memoryAddProblem(items, text);
    if (code === "duplicate") { callback("Not proposed: this note is already saved. Do not propose it again.", false); return; }
    if (code) { callback("Not proposed: " + memoryProblemText(code), true); return; }
    var pending = typeof mem.pendingTexts === 'function' ? mem.pendingTexts() : [];
    if (memoryContains(pending, text)) {
        callback("Not proposed again: " + memoryProblemText("pending") + " Do not propose it again.", false);
        return;
    }
    if (typeof mem.propose !== 'function') { callback("Not proposed: proposals are not available in this chat.", true); return; }
    mem.propose({ text: text }, function(id, err) {
        if (!id) { callback("Not proposed: " + (err || "the proposal could not be stored."), true); return; }
        callback("PROPOSED only, NOT saved: the note \"" + text + "\". The user sees it as a card with buttons in this chat and in "
                 + "\"To review\" and decides whether to save it. Tell the user it is a proposal waiting for their decision; "
                 + "never say it was saved, noted or remembered.", false);
    });
}
