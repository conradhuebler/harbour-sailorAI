// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Headless test of the note proposals (docs/ASSISTANT.md "Memory" and "Action levels and proposal
// cards"): memory_propose stores a proposal row (kind 'note') on the REAL
// components/SimpleDatabase.qml (run-tests.sh sets XDG_DATA_HOME to a temp dir) and never writes a
// note; the rules at proposal time (empty, too long, already a note, already proposed, memory
// full) and again at accept time (js/Proposals.js acceptNoteProposal: limits and duplicates NOW,
// claim once, one write even on a double tap); Edit, Dismiss, the review rows and "Done today"
// (js/ReviewLogic.js). The card and the dialog (Silica) cannot run here. Claude Generated
import QtQuick
import "../../qml/components"
import "../../qml/js/LLMApi.js" as L
import "../../qml/js/ReviewLogic.js" as R

Item {
    id: root
    property int fails: 0
    function check(name, cond, info) {
        if (!cond) fails++
        console.log((cond ? "PASS " : "FAIL ") + name + (info !== undefined ? "  [" + info + "]" : ""))
    }

    Component { id: dbC; SimpleDatabase {} }

    // The stored notes (as /SailorAI/assistant_memory) and the mem objects of ChatPage and the app
    property string memJson: ""
    property int saves: 0
    function notes() { return L.parseMemory(memJson) }
    function chatMem(db, convId, enabled) {
        return {
            enabled: enabled !== false,
            items: function() { return root.notes() },
            pendingTexts: function() { return L.memoryPendingTexts(db.loadProposals("open")) },
            propose: function(payload, cb) { var id = db.createProposal("note", payload, convId, 0); cb(id, id ? "" : "db") }
        }
    }
    property var appMem: ({
        items: function() { return root.notes() },
        save: function(items) { root.saves++; root.memJson = JSON.stringify(items); return true }
    })
    function propose(mem, text) {
        var out = null
        L.executeAssistantTool({ folders: [], memory: mem }, "memory_propose", { text: text }, function(t, e) { out = { text: t, err: e } })
        return out
    }
    function accept(db, id, mem) {
        var out = null
        L.acceptProposalAny(db, {}, id, function(ok, text, status) { out = { ok: ok, text: text, status: status } }, mem || appMem)
        return out
    }
    function fill(n, len) {
        var arr = []
        for (var i = 0; i < n; i++) arr.push({ id: String(i), text: ("n" + i + " " + new Array(len + 1).join("x")).substring(0, len), added: "2026-12-01" })
        return JSON.stringify(arr)
    }

    Component.onCompleted: {
        var db = dbC.createObject(root)
        var conv = parseInt(db.createConversation("Assistant day"), 10)
        var mem = chatMem(db, conv)
        var r, p, id, rows

        // ---- pure rules (MemoryTools.js)
        check("normalize", L.memoryNormalize("  a \n b  ") === "a b")
        check("add problem: empty", L.memoryAddProblem([], "   ") === "empty")
        check("add problem: too long", L.memoryAddProblem([], new Array(502).join("y")) === "long")
        check("add problem: 500 characters fit", L.memoryAddProblem([], new Array(501).join("y")) === "")
        check("add problem: duplicate ignores case and spaces", L.memoryAddProblem([{ text: "Call me Conrad" }], " call  me conrad ") === "duplicate")
        check("add problem: 200 notes", L.memoryAddProblem(L.parseMemory(fill(200, 10)), "new") === "count")
        check("add problem: 199 notes still fit", L.memoryAddProblem(L.parseMemory(fill(199, 10)), "new") === "")
        check("add problem: storage cap 60000 characters", L.memoryAddProblem(L.parseMemory(fill(128, 470)), "a note with forty characters at least ok") === "total")
        check("add problem: 2000+ characters no longer a limit", L.memoryAddProblem(L.parseMemory(fill(7, 290)), "a note with forty characters at least ok") === "")
        var add = L.memoryAddNote([], " Short  note ", "2026-12-22", 5)
        check("memoryAddNote appends a normalized note", add.ok && add.items.length === 1 && add.items[0].text === "Short note"
              && add.items[0].added === "2026-12-22" && add.items[0].id === "5", JSON.stringify(add))
        check("memoryAddNote refuses with the code, items unchanged", L.memoryAddNote(add.items, "short note", "2026-12-22").code === "duplicate"
              && L.memoryAddNote(add.items, "short note", "x").items.length === 1)
        check("memoryRoomFor keeps its English texts", L.memoryRoomFor([], new Array(600).join("z")).indexOf("too long") >= 0
              && L.memoryRoomFor([], "ok") === null)

        // ---- tool definition: offered in unattended runs too (only proposals), text says nothing is saved
        var defs = L.assistantToolDefinitions({ folders: [], memory: mem }).filter(function(d) { return d.function.name === "memory_propose" })
        check("memory_propose offered", defs.length === 1)
        check("description: nothing saved, card, To review", defs.length && defs[0].function.description.indexOf("Nothing is saved") >= 0
              && defs[0].function.description.indexOf("To review") >= 0, defs.length ? defs[0].function.description : "")
        check("disabled memory: not offered", L.assistantToolDefinitions({ folders: [], memory: { enabled: false } })
              .filter(function(d) { return d.function.name === "memory_propose" }).length === 0)

        // ---- propose: a row, no note, the tool result
        memJson = ""
        r = propose(mem, "  I want the briefing   at 7  ")
        rows = db.loadProposals("open").filter(function(x) { return x.kind === "note" })
        check("propose: one pending note proposal", rows.length === 1 && rows[0].payload.text === "I want the briefing at 7"
              && rows[0].status === "pending" && rows[0].conversation_id === conv, JSON.stringify(rows))
        check("propose: no note written", notes().length === 0 && saves === 0)
        check("propose: result says proposed, not saved", r.err === false && r.text.indexOf("PROPOSED only, NOT saved") === 0
              && r.text.indexOf("To review") >= 0 && r.text.indexOf("never say it was saved") >= 0, r.text)
        id = rows[0].id
        r = propose(mem, "i want the BRIEFING at 7")
        check("propose: duplicate of a pending proposal refused, no second row", r.err === false && r.text.indexOf("already proposed") >= 0
              && db.loadProposals("open").filter(function(x) { return x.kind === "note" }).length === 1, r.text)
        memJson = JSON.stringify([{ id: "1", text: "Mails from Anna are important", added: "2026-12-01" }])
        r = propose(mem, "mails from anna are important")
        check("propose: duplicate of a saved note refused", r.err === false && r.text.indexOf("already saved") >= 0
              && db.loadProposals("all").length === 1, r.text)
        r = propose(mem, "")
        check("propose: empty refused", r.err === true && db.loadProposals("all").length === 1)
        r = propose(mem, new Array(520).join("q"))
        check("propose: too long refused", r.err === true && r.text.indexOf("too long") >= 0 && db.loadProposals("all").length === 1, r.text)
        memJson = fill(200, 10)
        r = propose(mem, "One more")
        check("propose: 200 notes refused", r.err === true && r.text.indexOf("200 notes") >= 0 && db.loadProposals("all").length === 1, r.text)
        memJson = ""
        var noProp = chatMem(db, conv); noProp.propose = undefined
        r = propose(noProp, "Something new")
        check("propose without propose(): refused", r.err === true && db.loadProposals("all").length === 1, r.text)

        // ---- review rows: own kind, own section after the events, bulk dismiss, origin
        var ev = db.createProposal("event", { title: "Dentist", start: "2026-12-30T09:00", end: "2026-12-30T10:00", calendarName: "Work" }, conv, 0)
        rows = R.orderRows(L.proposalReviewRows(db.loadProposals("open")).map(R.withOrigin))
        check("review rows: event first, then the note", rows.length === 2 && rows[0].kind === "proposal-event" && rows[1].kind === "proposal-note"
              && rows[1].title === "I want the briefing at 7" && rows[1].conversationId === conv && rows[1].when > 0, JSON.stringify(rows))
        check("note proposals: bulk dismiss allowed", R.canBulkDismiss("proposal-note") && R.bulkDismissIds(rows, "proposal-note").join(",") === String(id))
        check("note section before to-dos", R.kindRank("proposal-note") === R.kindRank("proposal-event") + 1
              && R.kindRank("proposal-note") < R.kindRank("todo-proposed"))
        var msg = parseInt(db.saveMessage(conv, "bot", "🔧 Notes: propose a note", "a", "m"), 10)
        db.linkProposals([id], conv, msg)
        check("linked to the bot message", db.getProposal(id).message_id === msg)

        // ---- edit
        var u = L.updateNoteProposal(db, id, "  Briefing at 7:00 please ")
        check("edit: text changed, pending", u.ok && db.getProposal(id).payload.text === "Briefing at 7:00 please" && db.getProposal(id).status === "pending")
        check("edit: empty refused", L.updateNoteProposal(db, id, "  ").ok === false && db.getProposal(id).payload.text === "Briefing at 7:00 please")
        check("edit: too long refused", L.updateNoteProposal(db, id, new Array(505).join("w")).code === "long")
        check("edit: not for an event", L.updateNoteProposal(db, ev, "x").ok === false)

        // ---- accept: limits re-checked NOW
        memJson = fill(200, 10)
        r = accept(db, id)
        p = db.getProposal(id)
        check("accept with 200 notes: failed 'count', nothing written", r.ok === false && p.status === "failed" && p.result === "count"
              && notes().length === 200 && saves === 0, JSON.stringify(p))
        check("failed note still open (counts in To review)", L.proposalIsOpen(p)
              && L.proposalReviewRows(db.loadProposals("open")).some(function(x) { return x.id === id }))
        memJson = fill(128, 470)
        r = accept(db, id)
        check("accept with 60000 characters stored: failed 'total'", r.ok === false && db.getProposal(id).result === "total" && saves === 0)
        memJson = JSON.stringify([{ id: "1", text: "briefing at 7:00 PLEASE", added: "2026-12-01" }])
        r = accept(db, id)
        check("accept when the same note was added meanwhile: failed 'duplicate'", r.ok === false && db.getProposal(id).result === "duplicate" && saves === 0)
        memJson = JSON.stringify([{ id: "1", text: "Mails from Anna are important", added: "2026-12-01" }])
        r = accept(db, id)
        p = db.getProposal(id)
        check("retry with room: saved once, through the shared append", r.ok === true && p.status === "accepted" && p.result === "saved"
              && saves === 1 && notes().length === 2 && notes()[1].text === "Briefing at 7:00 please" && /^\d{4}-\d\d-\d\d$/.test(notes()[1].added),
              JSON.stringify(notes()))
        r = accept(db, id)
        check("second tap: nothing written again", r.ok === false && saves === 1 && notes().length === 2, r.text)
        check("decided: no longer open, not dismissable", !L.proposalIsOpen(db.getProposal(id)) && L.dismissProposal(db, id) === false)
        check("edit after save refused", L.updateNoteProposal(db, id, "other").ok === false)

        // ---- double tap while claimed: the claim (conditional UPDATE) lets one caller through
        var id2 = 0
        propose(mem, "Second note")
        id2 = db.loadProposals("open").filter(function(x) { return x.kind === "note" })[0].id
        var inner = null
        var reentrantMem = {
            items: function() { return root.notes() },
            save: function(items) {
                // a second tap arrives while the first one writes
                inner = accept(db, id2)
                root.saves++; root.memJson = JSON.stringify(items); return true
            }
        }
        var s0 = saves
        r = accept(db, id2, reentrantMem)
        check("tap during the write: refused, one write", r.ok === true && inner && inner.ok === false && saves === s0 + 1
              && notes().filter(function(n) { return n.text === "Second note" }).length === 1, JSON.stringify(inner))

        // ---- store failure, missing mem
        propose(mem, "Third note")
        var id3 = db.loadProposals("open").filter(function(x) { return x.kind === "note" })[0].id
        r = accept(db, id3, { items: function() { return root.notes() }, save: function() { throw "disk full" } })
        check("store failure: failed 'store', retry possible", r.ok === false && db.getProposal(id3).status === "failed" && db.getProposal(id3).result === "store")
        s0 = saves
        r = accept(db, id3, { items: function() { return root.notes() } })
        check("notes not writable: failed, nothing written", r.ok === false && db.getProposal(id3).status === "failed" && saves === s0)

        // ---- dismiss + "Done today"
        check("dismiss a note proposal", L.dismissProposal(db, id3) === true && db.getProposal(id3).status === "dismissed")
        var since = R.dayStart(new Date())
        var done = R.doneToday(db.loadDecidedProposals(since, 20), [], since, 20)
        var mine = done.filter(function(d) { return d.proposalKind === "note" })
        check("Done today: saved and dismissed note proposals with their text", mine.length === 3
              && mine.some(function(d) { return d.id === id && d.outcome === "accepted" && d.title === "Briefing at 7:00 please" })
              && mine.some(function(d) { return d.id === id3 && d.outcome === "dismissed" && d.title === "Third note" }), JSON.stringify(mine))
        check("pending texts ignore decided rows", L.memoryPendingTexts(db.loadProposals("open")).length === 0)

        console.log("RESULT: " + fails + " failures")
        Qt.quit()
    }
}
