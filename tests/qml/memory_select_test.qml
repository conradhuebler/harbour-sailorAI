// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Headless test of the note selection (docs/ASSISTANT.md "Memory"): js/MemorySelect.js alone
// (selectNotes: all fit, pinned cap 60 %, word scoring with stop words and prefix match, recency
// ties, fallback 25 %, budget, left-out counts, model pick merge; memoryParsePickedIds;
// memoryPickRequest; memorySearchNotes) and through LLMApi (the normalizing reader/writer of
// MemoryTools.js for old strings and objects, the prompt section with "N of M notes shown",
// memory_search as a tool over mixed stored data, the budget setting, update/pin/remove, the tool
// line). The settings page, the notes page and the extra request itself (timer, stop) need the
// device. Claude Generated
import QtQuick
import "../../qml/js/MemorySelect.js" as S
import "../../qml/js/LLMApi.js" as L

Item {
    id: root
    property int fails: 0
    function check(name, cond, info) {
        if (!cond) fails++
        console.log((cond ? "PASS " : "FAIL ") + name + (info !== undefined ? "  [" + info + "]" : ""))
    }
    // a note with a fixed recency
    function n(id, text, t, pinned) { return { id: String(id), text: text, pinned: !!pinned, created: t, updated: t } }
    function pad(text, len) { while (text.length < len) text += " x"; return text.substring(0, len) }
    function ids(sel) { return sel.notes.map(function(m) { return m.id }).join(",") }

    Component.onCompleted: {
        var sel, notes, r

        // ---- words: lowercase, stop words, short words, umlauts, each once
        check("query words: stop words and short words dropped", S.memoryQueryWords("Was ist mit der Besprechung am Montag? The meeting is at 9").join(",") === "besprechung,montag,meeting",
              S.memoryQueryWords("Was ist mit der Besprechung am Montag? The meeting is at 9").join(","))
        check("query words: umlauts kept, each word once", S.memoryQueryWords("Größe größe Übersicht").join(",") === "größe,übersicht")
        check("prefix match: shorter >= 4 starts the longer", S.memoryWordsMatch("termin", "termine") && S.memoryWordsMatch("mails", "mail"))
        check("prefix match: 3 characters only exact", !S.memoryWordsMatch("bus", "buslinie") && S.memoryWordsMatch("bus", "bus"))
        check("prefix match: not inside a word", !S.memoryWordsMatch("anna", "johanna"))
        check("score: matching query words counted once each", S.memoryScoreNote(n(1, "Mails from Anna are important; Anna's mails first", 1), S.memoryQueryWords("anna mail")) === 2)

        // ---- all fit: everything, pinned first
        notes = [n(1, "Short one", 10), n(2, "Pinned one", 5, true), n(3, "Another", 20)]
        sel = S.selectNotes(notes, "nothing related", 2000)
        check("all fit: all shown, pinned first, nothing left out", sel.allFit && ids(sel) === "2,1,3" && sel.leftOut === 0 && sel.total === 3, ids(sel))
        check("needs selection only above the budget", !S.memoryNeedsSelection(notes, 2000) && S.memoryNeedsSelection(notes, 20))
        check("cost = length + id + 6 (\"- [id] text\" and the line break)", S.memoryNoteCost(n(1, "abc", 0)) === 10
              && S.memoryNoteCost(n("1766400000000", "abc", 0)) === 22)
        check("default budget 2000", S.selectNotes([n(1, pad("a", 1990), 1)], "", 0).allFit === true
              && S.selectNotes([n(1, pad("a", 1998), 1)], "", 0).allFit === false)

        // ---- pinned cap 60 %, newest first, the first that does not fit ends the pinned part
        notes = [n("p1", pad("pinned old", 290), 1, true), n("p2", pad("pinned mid", 290), 2, true),
                 n("p3", pad("pinned new", 290), 3, true), n("u1", pad("unrelated", 290), 4)]
        sel = S.selectNotes(notes, "zzz", 1000)   // pinned cap 600 = two notes of 298 (290 + id + 6)
        check("pinned: two newest within 60 %", sel.pinnedShown === 2 && sel.notes[0].id === "p3" && sel.notes[1].id === "p2", ids(sel))
        check("pinned: the oldest left out and reported", sel.leftOutPinned === 1 && sel.notes.every(function(m) { return m.id !== "p1" }))
        check("left out counted (total - shown)", sel.leftOut === sel.total - sel.shown && sel.total === 4)

        // ---- scoring and ties
        notes = [n("a", "Mails from Anna are always important", 250), n("b", "The dentist appointment is every March", 300),
                 n("c", "Anna prefers short briefings at 7", 200), n("d", pad("Garden: water the tomatoes", 1500), 400),
                 n("e", "Briefings in German please", 50)]
        sel = S.selectNotes(notes, "Has Anna sent new mails? Briefing please.", 600)
        check("scoring: best match first (anna+mails; tie with anna+briefings decided by recency)", sel.notes[0].id === "a", ids(sel))
        check("scoring: then by score/recency, unrelated left out", ids(sel) === "a,c,e" && sel.matched === 3 && !sel.fallback && sel.leftOut === 2, ids(sel))
        notes = [n("x", "Anna likes tea", 1), n("y", "Anna likes coffee", 9), n("z", pad("filler", 1500), 5)]
        sel = S.selectNotes(notes, "anna", 500)
        check("ties: most recent first", ids(sel) === "y,x", ids(sel))
        check("recency: updated before created", S.memoryRecency({ created: 5, updated: 9 }) === 9 && S.memoryRecency({ created: 5 }) === 5)

        // ---- German inflection by prefix
        notes = [n("t", "Termine am Vormittag nur nach Absprache", 1), n("f", pad("Fahrrad", 1500), 2)]
        sel = S.selectNotes(notes, "Hast du einen Termin für mich?", 500)
        check("prefix: 'Termin' finds 'Termine'", ids(sel) === "t", ids(sel))

        // ---- fallback: nothing scored -> most recent up to 25 %
        notes = [n(1, pad("old", 197), 1), n(2, pad("mid", 197), 2), n(3, pad("new", 197), 3), n(4, pad("newest", 97), 4), n(5, pad("long", 1500), 5)]
        sel = S.selectNotes(notes, "unrelated question", 1000)   // 25 % = 250: 'newest'(100) + 'new'? 100+200 > 250 -> skip, 'mid' skip ...
        check("fallback: used, within 25 % of the budget", sel.fallback && sel.chars <= 250 && sel.notes.length >= 1, ids(sel) + " " + sel.chars)
        check("fallback: newest first, long one skipped", sel.notes[0].id === "4" && sel.notes.every(function(m) { return m.id !== "5" }), ids(sel))
        check("fallback: not used when something scored", !S.selectNotes(notes, "the newest", 1000).fallback)

        // ---- budget is respected
        notes = []
        for (var i = 0; i < 200; i++) notes.push(n(i, pad("anna note " + i, 480), i, i % 20 === 0))
        sel = S.selectNotes(notes, "anna", 2000)
        check("budget: shown characters within the budget", sel.chars <= 2000 && sel.shown > 0 && sel.leftOut === 200 - sel.shown, sel.chars + "/" + sel.shown)
        check("budget: pinned within 60 %", sel.notes.filter(function(m) { return m.pinned }).length * 483 <= 1200)
        sel = S.selectNotes(notes, "anna", 8000)
        check("budget 8000: more notes", sel.chars <= 8000 && sel.shown >= 16, sel.shown)

        // ---- model pick (C): picked after the pinned, then the scored
        notes = [n("p", "Pinned rule", 1, true), n("a", pad("Anna note", 300), 2), n("b", pad("Bob note", 300), 3), n("c", pad("Carl note", 300), 4)]
        sel = S.selectNotes(notes, "anna", 700, { pickedIds: ["c", "zz", "p"] })
        check("pick: pinned, then the picked id, then scored while they fit", ids(sel) === "p,c,a" && sel.pickedShown === 1, ids(sel))
        sel = S.selectNotes(notes, "nothing", 700, { pickedIds: [] })
        check("pick []: no pick, fallback by recency", sel.pickedShown === 0 && sel.fallback, ids(sel))

        // ---- the pick request and its answer
        var req = S.memoryPickRequest([n("p", "Pinned", 1, true), n("111", pad("First", 150), 2), n("222", "Second", 3)], "Where is Anna?")
        check("pick request: unpinned only, numbered, 100 characters", req.count === 2 && req.ids.join(",") === "111,222"
              && req.input.indexOf("1. First") >= 0 && req.input.indexOf("2. Second") >= 0 && req.input.indexOf("Pinned") < 0
              && req.input.indexOf(pad("First", 100) + "…") >= 0 && req.input.indexOf("Where is Anna?") >= 0, req.input)
        check("pick request: asks for a JSON array of at most 8", req.instruction.indexOf("JSON array") >= 0 && req.instruction.indexOf("8") >= 0)
        var idl = ["a", "b", "c", "d", "e", "f", "g", "h", "i", "j"]
        check("parse: plain array", S.memoryParsePickedIds("[2, 3]", idl).join(",") === "b,c")
        check("parse: code fence and text around", S.memoryParsePickedIds("Sure:\n```json\n[1,\"4\"]\n```", idl).join(",") === "a,d")
        check("parse: [] is valid", S.memoryParsePickedIds(" [] ", idl).length === 0)
        check("parse: unknown, zero, repeats dropped", S.memoryParsePickedIds("[0, 2, 2, 99, -1, 1.5]", idl).join(",") === "b")
        check("parse: at most 8", S.memoryParsePickedIds("[1,2,3,4,5,6,7,8,9,10]", idl).length === 8)
        check("parse: trailing comma tolerated", S.memoryParsePickedIds("[3, 5,]", idl).join(",") === "c,e")
        check("parse: no array -> null", S.memoryParsePickedIds("Notes 2 and 3", idl) === null && S.memoryParsePickedIds("", idl) === null
              && S.memoryParsePickedIds(null, idl) === null && S.memoryParsePickedIds("[foo]", idl) === null)
        check("query text: three parts, each cut", S.memoryQueryText("u", "t", pad("b", 5000)).length === 2 + 2 + 2000)

        // ---- search (pure)
        notes = [n(1, "Mails from Anna are important", 1), n(2, "Dentist is Dr. Weber", 2, true), n(3, "anna's birthday is in May", 3)]
        r = S.memorySearchNotes(notes, "Dr. Weber", 10)
        check("search: substring + words", r.notes.length === 1 && r.notes[0].id === "2", JSON.stringify(r))
        r = S.memorySearchNotes(notes, "anna", 1)
        check("search: limit, matches counted", r.notes.length === 1 && r.matches === 2)
        check("search: nothing", S.memorySearchNotes(notes, "zebra", 10).matches === 0)

        // ---- normalizing reader / writer (MemoryTools.js through LLMApi)
        var mixed = JSON.stringify(["Old plain note", { id: "1766400000000", text: "Object note", added: "2026-12-01" },
                                    { id: "7", text: "New form", pinned: true, created: 5, updated: 9, added: "" },
                                    { text: "   " }, 42, null, { id: "7", text: "Same id" }, { id: "8", text: "Pinned as text", pinned: "true" }])
        notes = L.parseMemory(mixed)
        check("reader: junk dropped, 5 notes", notes.length === 5, JSON.stringify(notes))
        check("reader: plain string -> object with an id, unpinned", notes[0].text === "Old plain note" && notes[0].id === "n1" && notes[0].pinned === false && notes[0].created === 0)
        check("reader: old object keeps id and added, created from added", notes[1].id === "1766400000000" && notes[1].added === "2026-12-01"
              && notes[1].created === new Date(2026, 11, 1).getTime() && notes[1].updated === notes[1].created)
        check("reader: new form kept", notes[2].pinned === true && notes[2].created === 5 && notes[2].updated === 9)
        check("reader: repeated id made unique", notes[3].id !== "7" && notes[3].text === "Same id", notes[3].id)
        check("reader: pinned 'true' accepted", notes[4].pinned === true)
        check("reader: invalid JSON -> []", L.parseMemory("{oops").length === 0 && L.parseMemory("").length === 0)
        var stored = JSON.parse(L.memorySerialize(notes))
        check("writer: objects only, all fields", stored.length === 5 && stored.every(function(m) {
            return typeof m === "object" && typeof m.id === "string" && typeof m.text === "string" && typeof m.pinned === "boolean"
                   && typeof m.created === "number" && typeof m.updated === "number" && typeof m.added === "string" }), JSON.stringify(stored))
        check("writer: round trip stable", L.memorySerialize(L.parseMemory(L.memorySerialize(notes))) === L.memorySerialize(notes))
        check("reader: created from a ms id when no date", L.parseMemory(JSON.stringify([{ id: "1766400000000", text: "x" }]))[0].created === 1766400000000)

        // ---- add / update / pin / remove
        var add = L.memoryAddNote(notes, "Brand new", "2026-12-22", 1000)
        var last = add.items[add.items.length - 1]
        check("add: unpinned, created = updated = now", add.ok && last.pinned === false && last.created === 1000 && last.updated === 1000 && last.id === "1000")
        var add2 = L.memoryAddNote(add.items, "Second new", "2026-12-22", 1000)
        check("add: same ms -> unique id", add2.ok && add2.items[add2.items.length - 1].id === "1000-1")
        var up = L.memoryUpdateNote(add.items, "1000", "  Brand   newer ", true, 2000)
        var un = up.items.filter(function(m) { return m.id === "1000" })[0]
        check("update: text normalized, pinned, updated bumped", up.ok && un.text === "Brand newer" && un.pinned === true && un.updated === 2000 && un.created === 1000)
        check("update: original array untouched", last.text === "Brand new" && last.pinned === false)
        check("update: duplicate of another note refused", L.memoryUpdateNote(add.items, "1000", "object NOTE", undefined, 3).code === "duplicate")
        check("update: same text of itself is fine", L.memoryUpdateNote(add.items, "1000", "brand new", undefined, 3).ok)
        check("update: too long / empty / missing", L.memoryUpdateNote(add.items, "1000", pad("y", 501)).code === "long"
              && L.memoryUpdateNote(add.items, "1000", " ").code === "empty" && L.memoryUpdateNote(add.items, "nope", "x").code === "missing")
        var pinnedList = L.memorySetPinned(add.items, "n1", true)
        check("pin: one note pinned, updated unchanged", pinnedList[0].pinned === true && pinnedList[0].updated === notes[0].updated && add.items[0].pinned === false)
        check("pinned count and display order", L.memoryPinnedCount(pinnedList) === 3
              && L.memoryDisplayOrder(pinnedList).map(function(m) { return m.pinned }).join(",") === "true,true,true,false,false,false", L.memoryDisplayOrder(pinnedList).map(function(m) { return m.pinned }).join(","))
        check("remove by id", L.memoryRemoveNote(add.items, "1000").length === add.items.length - 1)

        // ---- limits and texts
        check("limits: 200 notes, 500 characters, storage cap 60000", L.MEMORY_MAX_ITEMS === 200 && L.MEMORY_MAX_NOTE === 500 && L.MEMORY_MAX_TOTAL === 60000)
        check("problem texts carry the numbers", L.memoryProblemText("count").indexOf("200 notes") >= 0 && L.memoryProblemText("long").indexOf("500") >= 0
              && L.memoryProblemText("total").indexOf("60000") >= 0)
        check("budget setting: default, clamp", L.memoryBudgetValue(undefined) === 2000 && L.memoryBudgetValue("abc") === 2000
              && L.memoryBudgetValue(100) === 500 && L.memoryBudgetValue(99999) === 8000 && L.memoryBudgetValue("4000") === 4000)

        // ---- prompt section
        var three = [n(1, "a", 1), n(2, "b", 2), n(3, "c", 3)]
        var sec = L.memoryPromptSection(three)
        check("prompt: all shown with their [id], no count line", sec.indexOf("- [1] a\n- [2] b\n- [3] c") > 0 && sec.indexOf("memory_search") < 0, sec)
        sec = L.memoryPromptSection(three.slice(0, 2), { shown: 2, total: 5 })
        check("prompt: 'N of M notes shown; use memory_search'", sec.indexOf("2 of 5 notes shown; use memory_search to look up the others.") > 0, sec)
        sec = L.memoryPromptSection([], { shown: 0, total: 4 })
        check("prompt: none shown but notes exist -> still the pointer", sec.indexOf("0 of 4 notes shown") > 0)
        check("prompt: no notes at all -> empty", L.memoryPromptSection([], { shown: 0, total: 0 }) === "" && L.memoryPromptSection([]) === "")

        // ---- memory_search as a tool over mixed stored data
        var memJson = JSON.stringify(["Anna is my sister", { id: "5", text: "Mails from Anna are important", added: "2026-12-01" },
                                      { id: "6", text: "Dentist Dr. Weber", pinned: true, created: 1, updated: 1 }])
        var mem = { enabled: true, items: function() { return L.parseMemory(memJson) }, pendingTexts: function() { return [] } }
        var defs = L.assistantToolDefinitions({ folders: [], memory: mem }).map(function(d) { return d.function.name })
        check("memory_search offered next to memory_propose", defs.indexOf("memory_search") >= 0 && defs.indexOf("memory_propose") >= 0)
        check("memory_search: an assistant tool", L.isAssistantTool("memory_search"))
        var out = null
        L.executeAssistantTool({ folders: [], memory: mem }, "memory_search", { query: "anna" }, function(t, e) { out = { text: t, err: e } })
        check("memory_search: both Anna notes with ids", out && out.err === false && out.text.indexOf("id n1: Anna is my sister") >= 0
              && out.text.indexOf("id 5: Mails from Anna are important") >= 0 && out.text.indexOf("2 of 2 matching notes (3 notes in all)") === 0, out && out.text)
        L.executeAssistantTool({ folders: [], memory: mem }, "memory_search", { query: "weber", limit: 1 }, function(t, e) { out = { text: t, err: e } })
        check("memory_search: pinned marked", out.text.indexOf("id 6, pinned: Dentist Dr. Weber") >= 0, out.text)
        L.executeAssistantTool({ folders: [], memory: mem }, "memory_search", { query: "zebra" }, function(t, e) { out = { text: t, err: e } })
        check("memory_search: no match says so", out.err === false && out.text.indexOf("No note matches") === 0, out.text)
        L.executeAssistantTool({ folders: [], memory: mem }, "memory_search", { query: " " }, function(t, e) { out = { text: t, err: e } })
        check("memory_search: empty query is an error", out.err === true)
        L.executeAssistantTool({ folders: [], memory: { enabled: false } }, "memory_search", { query: "anna" }, function(t, e) { out = { text: t, err: e } })
        check("memory_search: not without memory", out.err === true)
        check("memory_search: read only (nothing stored)", L.parseMemory(memJson).length === 3 && memJson.indexOf("\"pinned\":false") < 0)
        check("tool line: localized template and default", L.compactToolLine({ memory_search: "Notizen: suchen „%1“" }, "memory_search", { query: "anna" }) === "🔧 Notizen: suchen „anna“"
              && L.compactToolLine({}, "memory_search", { query: "x" }).indexOf("Notes: search") >= 0,
              L.compactToolLine({ memory_search: "Notizen: suchen „%1“" }, "memory_search", { query: "anna" }))

        console.log("RESULT: " + fails + " failures")
        Qt.quit()
    }
}
