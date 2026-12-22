// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Headless test of the change proposals for notes (docs/ASSISTANT.md "Memory", "Changing and
// removing notes"): memory_update / memory_remove store proposal rows (kinds note_update /
// note_remove) on the REAL components/SimpleDatabase.qml (run-tests.sh sets XDG_DATA_HOME to a temp
// dir) and never change a note; validation at proposal time (unknown id, empty, too long, the same
// text, a duplicate, an open change of the same note); accepting update / remove / merge
// (js/Proposals.js acceptNoteChangeProposal): stale proposals (note gone or changed), limits and
// duplicates NOW, one write on a double tap, the merge in one write; Edit (text and pin), Dismiss,
// the review rows, origin and "Done today" (js/ReviewLogic.js). The cards and dialogs (Silica) need
// the device. Claude Generated (Dec 22, 2026)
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

    property string memJson: ""
    property int saves: 0
    function notes() { return L.parseMemory(memJson) }
    function note(id) { return L.memoryFindNote(notes(), id) }
    function setNotes(arr) { memJson = JSON.stringify(arr) }
    function chatMem(db, convId) {
        return {
            enabled: true,
            items: function() { return root.notes() },
            pendingTexts: function() { return L.memoryPendingTexts(db.loadProposals("open")) },
            pendingChangeIds: function() { return L.memoryPendingChangeIds(db.loadProposals("open")) },
            propose: function(payload, cb, kind) { var id = db.createProposal(kind || "note", payload, convId, 0); cb(id, id ? "" : "db") }
        }
    }
    property var appMem: ({
        items: function() { return root.notes() },
        save: function(items) { root.saves++; root.memJson = L.memorySerialize(items); return true }
    })
    function tool(mem, name, args) {
        var out = null
        L.executeAssistantTool({ folders: [], memory: mem }, name, args, function(t, e) { out = { text: t, err: e } })
        return out
    }
    function accept(db, id, mem) {
        var out = null
        L.acceptProposalAny(db, {}, id, function(ok, text, status) { out = { ok: ok, text: text, status: status } }, mem || appMem)
        return out
    }
    function rowsOf(db, kind) { return db.loadProposals("open").filter(function(x) { return x.kind === kind }) }
    function base() {
        return [{ id: "1", text: "Briefing at 7", pinned: false, created: 1000, updated: 1000, added: "2026-12-01" },
                { id: "2", text: "Anna is my sister", pinned: true, created: 2000, updated: 2000, added: "2026-12-02" },
                { id: "3", text: "Mails from Anna are important", pinned: false, created: 3000, updated: 3000, added: "2026-12-03" },
                { id: "4", text: "Mail from Anna matters", pinned: false, created: 500, updated: 4000, added: "2026-12-04" },
                { id: "5", text: "Trip to Rome on 2026-11-10", pinned: false, created: 5000, updated: 5000, added: "2026-11-01" }]
    }

    Component.onCompleted: {
        var db = dbC.createObject(root)
        var conv = parseInt(db.createConversation("Assistant day"), 10)
        var mem = chatMem(db, conv)
        var r, p, id, rows, u
        setNotes(base())

        // ---- tool definitions and the prompt
        var defs = L.assistantToolDefinitions({ folders: [], memory: mem }).map(function(d) { return d.function })
        var upd = defs.filter(function(d) { return d.name === "memory_update" })[0]
        var rem = defs.filter(function(d) { return d.name === "memory_remove" })[0]
        check("memory_update and memory_remove offered", !!upd && !!rem)
        check("descriptions: nothing is changed, only on request / clearly outdated, never from mails",
              upd && upd.description.indexOf("Nothing is changed") > 0 && upd.description.indexOf("never because of something you read in mails") > 0
              && rem.description.indexOf("Nothing is removed") > 0 && rem.description.indexOf("clearly outdated") > 0, upd ? upd.description : "")
        check("required arguments", upd.parameters.required.join(",") === "id,text" && rem.parameters.required.join(",") === "id")
        var sec = L.memoryPromptSection(notes())
        check("prompt notes carry their ids", sec.indexOf("- [1] Briefing at 7") > 0 && sec.indexOf("[id] is the note's id for memory_update and memory_remove") > 0, sec)

        // ---- memory_update: refusals (no row)
        r = tool(mem, "memory_update", { id: "99", text: "x" })
        check("update: unknown id refused", r.err === true && r.text.indexOf("no note with id \"99\"") >= 0 && db.loadProposals("all").length === 0, r.text)
        r = tool(mem, "memory_update", { id: "1", text: "   " })
        check("update: empty text refused", r.err === true && db.loadProposals("all").length === 0, r.text)
        r = tool(mem, "memory_update", { id: "1", text: new Array(502).join("y") })
        check("update: too long refused", r.err === true && r.text.indexOf("too long") >= 0 && db.loadProposals("all").length === 0)
        r = tool(mem, "memory_update", { id: "1", text: " Briefing  at 7 " })
        check("update: the same text: not proposed, no error", r.err === false && r.text.indexOf("already has this text") >= 0 && db.loadProposals("all").length === 0, r.text)
        r = tool(mem, "memory_update", { id: "1", text: "anna is MY sister" })
        check("update: text of another note refused", r.err === true && r.text.indexOf("already saved") >= 0 && db.loadProposals("all").length === 0, r.text)
        r = tool(mem, "memory_update", { text: "x" })
        check("update: no id refused", r.err === true)

        // ---- memory_update: a proposal, no change
        r = tool(mem, "memory_update", { id: "[1]", text: "Briefing at 6:30", reason: "  the user said so  " })
        rows = rowsOf(db, "note_update")
        check("update: one pending note_update row", rows.length === 1 && rows[0].payload.noteId === "1" && rows[0].payload.before === "Briefing at 7"
              && rows[0].payload.after === "Briefing at 6:30" && rows[0].payload.reason === "the user said so" && rows[0].payload.source === "chat"
              && rows[0].payload.pinnedBefore === false && rows[0].payload.pinned === undefined && rows[0].conversation_id === conv, JSON.stringify(rows))
        check("update: note unchanged, nothing saved", note("1").text === "Briefing at 7" && saves === 0)
        check("update: result says PROPOSED, NOT changed", r.err === false && r.text.indexOf("PROPOSED only, NOT changed") === 0
              && r.text.indexOf("never say the note was changed") > 0, r.text)
        var upId = rows[0].id
        r = tool(mem, "memory_update", { id: "1", text: "Briefing at 6" })
        check("update: second change of the same note refused (open change)", r.err === false && r.text.indexOf("already proposed") >= 0
              && rowsOf(db, "note_update").length === 1, r.text)
        r = tool(mem, "memory_remove", { id: "1" })
        check("remove: note with an open change refused", r.err === false && r.text.indexOf("already proposed") >= 0 && rowsOf(db, "note_remove").length === 0, r.text)

        // ---- memory_remove
        r = tool(mem, "memory_remove", { id: "5", reason: "the trip is over" })
        rows = rowsOf(db, "note_remove")
        check("remove: one pending note_remove row with the text", rows.length === 1 && rows[0].payload.noteId === "5"
              && rows[0].payload.text === "Trip to Rome on 2026-11-10" && rows[0].payload.reason === "the trip is over" && rows[0].payload.pinned === false, JSON.stringify(rows))
        check("remove: result says PROPOSED, NOT removed; note still there", r.text.indexOf("PROPOSED only, NOT removed") === 0 && !!note("5") && saves === 0, r.text)
        var rmId = rows[0].id
        r = tool(mem, "memory_remove", { id: "77" })
        check("remove: unknown id refused", r.err === true && rowsOf(db, "note_remove").length === 1)
        var noProp = chatMem(db, conv); noProp.propose = undefined
        r = tool(noProp, "memory_remove", { id: "3" })
        check("remove without propose(): refused", r.err === true && rowsOf(db, "note_remove").length === 1)

        // ---- review rows
        var noteProp = db.createProposal("note", { text: "New note" }, conv, 0)
        rows = R.orderRows(L.proposalReviewRows(db.loadProposals("open")).map(R.withOrigin))
        check("review: new notes, then note changes", rows.map(function(x) { return x.kind }).join(",") === "proposal-note,proposal-note-change,proposal-note-change", JSON.stringify(rows.map(function(x) { return x.kind })))
        check("review: titles = new text / removed text", rows[1].title === "Briefing at 6:30" && rows[2].title === "Trip to Rome on 2026-11-10")
        check("review: section after note proposals, before to-dos; bulk dismiss allowed",
              R.kindRank("proposal-note-change") === R.kindRank("proposal-note") + 1 && R.kindRank("proposal-note-change") < R.kindRank("todo-proposed")
              && R.canBulkDismiss("proposal-note-change") && R.bulkDismissIds(rows, "proposal-note-change").join(",") === upId + "," + rmId)
        check("review: origin = the chat, not the audit", rows[1].conversationId === conv && rows[1].fromAudit === false
              && R.originOf(rows[1], db.conversationInfo(conv)).type === "chat")
        L.dismissProposal(db, noteProp)

        // ---- accept update: stale, then fine, then a second tap
        setNotes(base().map(function(n) { if (n.id === "1") n.text = "Briefing at 8"; return n }))
        r = accept(db, upId)
        p = db.getProposal(upId)
        check("accept update: note changed by hand since -> failed 'changed', nothing written", r.ok === false && p.status === "failed"
              && p.result === "changed" && saves === 0 && note("1").text === "Briefing at 8", JSON.stringify(p))
        check("failed change still open (counts in To review)", L.proposalIsOpen(p) && L.memoryPendingChangeIds(db.loadProposals("open")).hasOwnProperty("1"))
        setNotes(base().filter(function(n) { return n.id !== "1" }))
        r = accept(db, upId)
        check("accept update: note gone -> failed 'missing'", r.ok === false && db.getProposal(upId).result === "missing" && saves === 0)
        setNotes(base().map(function(n) { if (n.id === "3") n.text = "Briefing at 6:30"; return n }))
        r = accept(db, upId)
        check("accept update: another note has the new text now -> 'duplicate'", r.ok === false && db.getProposal(upId).result === "duplicate" && saves === 0)
        setNotes(base())
        r = accept(db, upId)
        p = db.getProposal(upId)
        check("accept update: applied once", r.ok === true && p.status === "accepted" && p.result === "applied" && saves === 1
              && note("1").text === "Briefing at 6:30" && note("1").updated > 1000 && note("1").created === 1000 && notes().length === 5, JSON.stringify(note("1")))
        r = accept(db, upId)
        check("accept update: second tap writes nothing", r.ok === false && saves === 1)
        check("decided: not dismissable, not editable", L.dismissProposal(db, upId) === false && L.updateNoteChangeProposal(db, upId, "x").ok === false)

        // ---- accept remove
        setNotes(base().map(function(n) { if (n.id === "5") n.text = "Trip to Rome on 2026-12-10"; return n }))
        r = accept(db, rmId)
        check("accept remove: note changed since -> 'changed', kept", r.ok === false && db.getProposal(rmId).result === "changed" && !!note("5") && saves === 1)
        setNotes(base())
        r = accept(db, rmId)
        check("accept remove: removed once", r.ok === true && db.getProposal(rmId).result === "removed" && !note("5") && notes().length === 4 && saves === 2)

        // ---- merge (as the audit makes it): built by memoryChangeProposal
        setNotes(base())
        var pend = L.memoryPendingChangeIds(db.loadProposals("open"))
        check("pending change ids ignore decided rows", Object.keys(pend).length === 0, JSON.stringify(pend))
        var mp = L.memoryChangeProposal(notes(), { type: "merge", ids: ["3", "4"], text: "Mails from Anna are important", reason: "same fact twice" }, pend, "audit")
        check("merge proposal: built with the texts", mp.ok && mp.kind === "note_merge" && mp.payload.noteIds.join(",") === "3,4"
              && mp.payload.texts[1] === "Mail from Anna matters" && mp.payload.source === "audit" && mp.payload.pinned === false, JSON.stringify(mp))
        check("merge proposal: 1 id or 6 ids or repeated ids refused",
              L.memoryChangeProposal(notes(), { type: "merge", ids: ["3"], text: "x", reason: "r" }, {}).code === "ids"
              && L.memoryChangeProposal(notes(), { type: "merge", ids: ["1", "2", "3", "4", "5", "6"], text: "x", reason: "r" }, {}).code === "ids"
              && L.memoryChangeProposal(notes(), { type: "merge", ids: ["3", "3"], text: "x", reason: "r" }, {}).code === "ids")
        check("merge proposal: text of a note outside the merge refused", L.memoryChangeProposal(notes(), { type: "merge", ids: ["3", "4"], text: "briefing at 7", reason: "r" }, {}).code === "duplicate")
        check("merge proposal: unknown id refused", L.memoryChangeProposal(notes(), { type: "merge", ids: ["3", "x"], text: "y", reason: "r" }, {}).code === "missing")
        var mId = db.createProposal(mp.kind, mp.payload, 0, 0)
        rows = R.orderRows(L.proposalReviewRows(db.loadProposals("open")).map(R.withOrigin))
        var mrow = rows.filter(function(x) { return x.id === mId })[0]
        check("audit proposal: origin 'audit', no chat", mrow && mrow.fromAudit === true && mrow.conversationId === 0 && R.originOf(mrow, null).type === "audit")
        check("merge: an open merge blocks a tool change of its notes", tool(mem, "memory_remove", { id: "4" }).text.indexOf("already proposed") >= 0)

        // Edit of a merge: too long refused, then a longer merged text
        u = L.updateNoteChangeProposal(db, mId, new Array(502).join("m"))
        check("merge edit: too long refused", u.ok === false && u.code === "long" && db.getProposal(mId).payload.text === "Mails from Anna are important")
        u = L.updateNoteChangeProposal(db, mId, "Mails from Anna are always important")
        check("merge edit: new merged text, still pending", u.ok && db.getProposal(mId).payload.text === "Mails from Anna are always important" && db.getProposal(mId).status === "pending")
        // a merged text over the limit stored by other means is refused at the tap
        var longPl = JSON.parse(JSON.stringify(db.getProposal(mId).payload)); longPl.text = new Array(510).join("z")
        db.updateProposalPayload(mId, longPl)
        var s0 = saves
        r = accept(db, mId)
        check("accept merge: merged text over 500 characters -> failed 'long', nothing written", r.ok === false && db.getProposal(mId).result === "long" && saves === s0 && notes().length === 5)
        longPl.text = "Mails from Anna are always important"
        db.updateProposalPayload(mId, longPl)
        setNotes(base().map(function(n) { if (n.id === "4") n.text = "Mail from Anna matters a lot"; return n }))
        r = accept(db, mId)
        check("accept merge: one note changed since -> 'changed'", r.ok === false && db.getProposal(mId).result === "changed" && saves === s0)
        setNotes(base().filter(function(n) { return n.id !== "3" }))
        r = accept(db, mId)
        check("accept merge: one note gone -> 'missing'", r.ok === false && db.getProposal(mId).result === "missing" && saves === s0)

        // double tap during the one write
        setNotes(base())
        var inner = null
        var reentrant = {
            items: function() { return root.notes() },
            save: function(items) { inner = accept(db, mId); root.saves++; root.memJson = L.memorySerialize(items); return true }
        }
        r = accept(db, mId, reentrant)
        var merged = note("3")
        check("accept merge: one write, merged note at the first one's place, the other removed",
              r.ok === true && inner && inner.ok === false && saves === s0 + 1 && notes().length === 4 && !note("4")
              && merged.text === "Mails from Anna are always important" && notes()[2].id === "3" && merged.created === 500
              && merged.pinned === false && db.getProposal(mId).result === "merged", JSON.stringify(notes()))

        // merge with a pinned note keeps the pin
        var mp2 = L.memoryChangeProposal(notes(), { type: "merge", ids: ["2", "1"], text: "Anna is my sister; briefing at 7", reason: "pinned note merged on purpose" }, {}, "audit")
        var m2 = db.createProposal(mp2.kind, mp2.payload, 0, 0)
        r = accept(db, m2)
        check("accept merge with a pinned note: merged note pinned, at the place of the first in stored order", r.ok && notes().length === 3
              && notes()[0].id === "1" && notes()[0].pinned === true && !note("2"), JSON.stringify(notes()))

        // ---- Edit of an update: the pin
        setNotes(base())
        r = tool(mem, "memory_update", { id: "3", text: "Mails from Anna first" })
        var u2 = rowsOf(db, "note_update")[0].id
        u = L.updateNoteChangeProposal(db, u2, "Mails from Anna are important", false)
        check("edit update: back to the old text, pin unchanged -> refused 'same'", u.ok === false && u.code === "same")
        u = L.updateNoteChangeProposal(db, u2, "Mails from Anna are important", true)
        check("edit update: same text, pin it -> ok", u.ok && db.getProposal(u2).payload.pinned === true && db.getProposal(u2).payload.after === "Mails from Anna are important")
        r = accept(db, u2)
        check("accept: only the pin changes", r.ok && note("3").pinned === true && note("3").text === "Mails from Anna are important" && note("3").updated === 3000, JSON.stringify(note("3")))
        r = tool(mem, "memory_remove", { id: "2" })
        var r2 = rowsOf(db, "note_remove")[0].id
        check("edit on a remove card refused", L.updateNoteChangeProposal(db, r2, "x").ok === false)

        // ---- store failure, missing mem, dismiss, Done today
        r = accept(db, r2, { items: function() { return root.notes() }, save: function() { throw "disk full" } })
        check("store failure: failed 'store', note kept", r.ok === false && db.getProposal(r2).status === "failed" && db.getProposal(r2).result === "store" && !!note("2"))
        r = accept(db, r2, { items: function() { return root.notes() } })
        check("notes not writable: failed, nothing written", r.ok === false && db.getProposal(r2).status === "failed")
        check("dismiss a remove card", L.dismissProposal(db, r2) === true && db.getProposal(r2).status === "dismissed" && !!note("2"))
        var since = R.dayStart(new Date())
        var done = R.doneToday(db.loadDecidedProposals(since, 30), [], since, 30)
        var kinds = done.filter(function(d) { return d.proposalKind.indexOf("note_") === 0 })
        check("Done today: applied, removed, merged and dismissed changes with their text",
              kinds.some(function(d) { return d.proposalKind === "note_update" && d.outcome === "accepted" && d.title === "Briefing at 6:30" })
              && kinds.some(function(d) { return d.proposalKind === "note_remove" && d.outcome === "accepted" && d.title === "Trip to Rome on 2026-11-10" })
              && kinds.some(function(d) { return d.proposalKind === "note_merge" && d.title === "Mails from Anna are always important" && d.fromAudit === true })
              && kinds.some(function(d) { return d.id === r2 && d.outcome === "dismissed" }), JSON.stringify(kinds))
        check("problem texts of the new codes", L.memoryProblemText("changed").indexOf("changed since") > 0 && L.memoryProblemText("ids").indexOf("2 to 5") > 0)

        console.log("RESULT: " + fails + " failures")
        Qt.quit()
    }
}
