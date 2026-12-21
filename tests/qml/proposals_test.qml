// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Headless test of the proposal cards' logic (docs/ASSISTANT.md "Action levels and proposal
// cards"): the proposals table on the REAL components/SimpleDatabase.qml (run-tests.sh sets
// XDG_DATA_HOME to a temp dir), calendar_create in ask mode with a mock calendar (nothing written,
// a proposal stored, the tool text), and accepting/dismissing/changing through js/Proposals.js
// (one write even on a double tap, refusals re-checked at accept time). The card UI (Silica) and
// the Nemo calendar cannot run here. Claude Generated
import QtQuick
import "../../qml/components"
import "../../qml/js/LLMApi.js" as L

Item {
    id: root
    property int fails: 0
    property int signals: 0
    function check(name, cond, info) {
        if (!cond) fails++
        console.log((cond ? "PASS " : "FAIL ") + name + (info !== undefined ? "  [" + info + "]" : ""))
    }

    Component { id: dbC; SimpleDatabase {} }

    property var books: [
        { uid: "nb-work", name: "Work", readOnly: false },
        { uid: "nb-exch", name: "Exchange", readOnly: true },
        { uid: "nb-def", name: "Personal", readOnly: false, isDefault: true }
    ]
    // Mock cfg.calendar as ChatPage / the app build it. deferCreate: keep the callback (async device)
    function mkCal(opts, db, convId) {
        var c = {
            enabled: opts.enabled !== false,
            writeAllowed: opts.writeAllowed !== false,
            ask: opts.ask === true,
            writeNotebook: opts.writeNotebook === undefined ? "nb-work" : opts.writeNotebook,
            created: [],
            pending: [],
            notebooks: function() { return opts.notebooks || root.books },
            list: function(f, t, cb) { cb([], null) },
            create: function(ev, cb) {
                c.created.push(ev)
                if (opts.deferCreate) c.pending.push(cb)
                else cb(opts.createOk !== false, opts.createMsg || "")
            }
        }
        if (db) c.propose = function(payload, cb) { var id = db.createProposal("event", payload, convId || 0, 0); cb(id, id ? "" : "db") }
        return c
    }
    function run(cal, args) {
        var out = null
        L.executeAssistantTool({ folders: [], calendar: cal }, "calendar_create", args, function(text, isError) { out = { text: text, err: isError } })
        return out
    }
    function createDesc(cal) {
        var d = L.assistantToolDefinitions({ folders: [], calendar: cal }).filter(function(d) { return d.function.name === "calendar_create" })
        return d.length ? d[0].function.description : ""
    }
    function accept(db, cal, id) {
        var out = null
        L.acceptEventProposal(db, cal, id, function(ok, text, status) { out = { ok: ok, text: text, status: status } })
        return out
    }

    Component.onCompleted: {
        var db = dbC.createObject(root)
        db.proposalDataChanged.connect(function() { root.signals++ })
        var conv = parseInt(db.createConversation("Assistant day"), 10)
        var p, r, cal, id, s0

        // ---- table CRUD on the real database
        s0 = signals
        id = db.createProposal("event", { title: "Dentist", start: "2026-12-22T09:00", end: "2026-12-22T10:00", allDay: false,
                                          location: "", notes: "", calendarUid: "nb-work", calendarName: "Work" }, conv, 0)
        check("createProposal returns an id", id > 0, id)
        check("signal on create", signals - s0 === 1)
        p = db.getProposal(id)
        check("row: pending, payload parsed, unlinked", p && p.status === "pending" && p.payload.title === "Dentist"
              && p.kind === "event" && p.conversation_id === conv && p.message_id === 0 && p.created_at > 0, JSON.stringify(p))
        check("open list has it", db.loadProposals("open").some(function(x) { return x.id === id }))
        check("conversation list has it", db.loadConversationProposals(conv).length === 1)
        var msg = parseInt(db.saveMessage(conv, "bot", "🔧 Calendar: propose", "a", "m"), 10)
        check("link to the saved bot message", db.linkProposals([id], conv, msg) === 1 && db.getProposal(id).message_id === msg)
        check("link only once", db.linkProposals([id], conv, msg + 5) === 0 && db.getProposal(id).message_id === msg)
        check("conditional status: wrong from-state changes nothing", db.setProposalStatus(id, "dismissed", "", ["accepted"]) === false
              && db.getProposal(id).status === "pending")
        // survives a restart: a second instance (next app start, bootstrap again) sees it
        var db2 = dbC.createObject(root)
        check("pending survives restart (second bootstrap)", db2.getProposal(id) && db2.getProposal(id).status === "pending")

        // ---- calendar_create in ask mode: nothing written, proposal stored
        cal = mkCal({ ask: true }, db, conv)
        check("ask mode: description says proposal", createDesc(cal).indexOf("NOT created") >= 0 && createDesc(cal).indexOf("\"Work\"") >= 0, createDesc(cal))
        check("direct mode: description says create", createDesc(mkCal({})).indexOf("Create a new event") >= 0)
        var line = L.calendarWritePromptLine(cal)
        check("ask mode: prompt line says proposed, not added", line.indexOf("PROPOSES") >= 0 && line.indexOf("never \"added\"") >= 0, line)
        check("direct mode: prompt line unchanged", L.calendarWritePromptLine(mkCal({})).indexOf("go only into") >= 0)
        var before = db.loadProposals("all").length
        r = run(cal, { title: "Team lunch", start: "2027-01-05T12:00", location: "Canteen" })
        check("ask: no create() call", cal.created.length === 0)
        check("ask: result says proposed, not created", r.err === false && r.text.indexOf("PROPOSED only, NOT created") >= 0
              && r.text.indexOf("never say it was added") >= 0, r.text)
        var all = db.loadProposals("all")
        check("ask: one proposal stored", all.length === before + 1)
        var lunch = all[0]
        check("ask: payload", lunch.payload.title === "Team lunch" && lunch.payload.start === "2027-01-05T12:00"
              && lunch.payload.end === "2027-01-05T13:00" && lunch.payload.location === "Canteen"
              && lunch.payload.calendarUid === "nb-work" && lunch.payload.calendarName === "Work", JSON.stringify(lunch.payload))
        r = run(mkCal({ ask: true, writeNotebook: "nb-exch" }, db, conv), { title: "X", start: "2027-01-05" })
        check("ask: read-only calendar refused before proposing", r.err === true && db.loadProposals("all").length === before + 1, r.text)
        r = run(mkCal({ ask: true }, db, conv), { title: "", start: "2027-01-05" })
        check("ask: bad args refused", r.err === true && db.loadProposals("all").length === before + 1, r.text)
        var noProp = mkCal({ ask: true }); r = run(noProp, { title: "Y", start: "2027-01-05" })
        check("ask without propose(): refused, nothing written", r.err === true && noProp.created.length === 0, r.text)
        r = run(mkCal({ ask: false }, db, conv), { title: "Direct", start: "2027-01-06T08:00" })
        check("switch off (direct): still creates as before", r.err === false && r.text.indexOf("Created") === 0, r.text)

        // ---- accept: re-checked, written once
        cal = mkCal({})
        r = accept(db, cal, lunch.id)
        p = db.getProposal(lunch.id)
        check("accept: one create into the chosen calendar", cal.created.length === 1 && cal.created[0].notebookUid === "nb-work"
              && cal.created[0].title === "Team lunch", JSON.stringify(cal.created))
        check("accept: status accepted, result = calendar name", r.ok === true && p.status === "accepted" && p.result === "Work" && p.decided_at > 0, JSON.stringify(p))
        r = accept(db, cal, lunch.id)
        check("second accept: refused, no second write", r.ok === false && cal.created.length === 1, r.text)
        check("accepted leaves the open list", !db.loadProposals("open").some(function(x) { return x.id === lunch.id }))
        check("dismiss after accept: no change", L.dismissProposal(db, lunch.id) === false && db.getProposal(lunch.id).status === "accepted")

        // double tap while the device call is still running (async create)
        var asyncCal = mkCal({ deferCreate: true })
        var a1 = db.createProposal("event", { title: "Async", start: "2027-02-01T10:00", end: "2027-02-01T11:00" }, conv, 0)
        r = accept(db, asyncCal, a1)
        check("async: first tap claims, waits", r === null && db.getProposal(a1).status === "accepted" && db.getProposal(a1).result === "")
        r = accept(db, asyncCal, a1)
        check("async: second tap during the write refused", r && r.ok === false && asyncCal.created.length === 1, r ? r.text : "no callback")
        asyncCal.pending[0](true, "")
        check("async: finished, result set", db.getProposal(a1).status === "accepted" && db.getProposal(a1).result === "Work")
        asyncCal.pending[0](true, "")
        check("async: a second device callback changes nothing", db.getProposal(a1).result === "Work")

        // refusals at accept time: nothing written, status failed with the reason
        var b1 = db.createProposal("event", { title: "Refused", start: "2027-03-01T10:00", end: "2027-03-01T11:00", calendarName: "Work" }, conv, 0)
        cal = mkCal({ writeNotebook: "nb-exch" })
        r = accept(db, cal, b1)
        p = db.getProposal(b1)
        check("not writable: refused, no create", r.ok === false && cal.created.length === 0, r.text)
        check("not writable: failed with reason, without the model sentence", p.status === "failed" && p.result.indexOf("read-only") >= 0
              && p.result.indexOf("Tell the user") < 0, p.result)
        check("failed stays open (retry/dismiss)", db.loadProposals("open").some(function(x) { return x.id === b1 }))
        cal = mkCal({ writeAllowed: false }); r = accept(db, cal, b1)
        check("switch off since: refused", r.ok === false && cal.created.length === 0 && db.getProposal(b1).result.indexOf("switched off") >= 0, db.getProposal(b1).result)
        cal = mkCal({ notebooks: [] }); r = accept(db, cal, b1)
        check("calendar list not loaded: refused", r.ok === false && cal.created.length === 0, r.text)
        cal = mkCal({ createOk: false, createMsg: "Could not save" }); r = accept(db, cal, b1)
        check("device failure: failed with its message", r.ok === false && db.getProposal(b1).status === "failed"
              && db.getProposal(b1).result === "Could not save", db.getProposal(b1).result)
        cal = mkCal({ writeNotebook: "nb-def" }); r = accept(db, cal, b1)
        check("retry after fixing: added to the calendar chosen NOW", r.ok === true && cal.created.length === 1
              && cal.created[0].notebookUid === "nb-def" && db.getProposal(b1).result === "Personal", db.getProposal(b1).result)

        var bad = db.createProposal("event", { title: "", start: "nonsense" }, conv, 0)
        cal = mkCal({}); r = accept(db, cal, bad)
        check("broken payload: refused, no create", r.ok === false && cal.created.length === 0 && db.getProposal(bad).status === "failed", r.text)
        r = accept(db, mkCal({}), 999999)
        check("unknown id: refused", r.ok === false)

        // dismiss / change
        var d1 = db.createProposal("event", { title: "Dismiss me", start: "2027-04-01T10:00", end: "2027-04-01T11:00" }, conv, 0)
        check("dismiss", L.dismissProposal(db, d1) === true && db.getProposal(d1).status === "dismissed")
        cal = mkCal({}); r = accept(db, cal, d1)
        check("accept after dismiss: refused", r.ok === false && cal.created.length === 0)
        var c1 = db.createProposal("event", { title: "Change me", start: "2027-05-01T10:00", end: "2027-05-01T11:00", calendarUid: "nb-work", calendarName: "Work", notes: "n" }, conv, 0)
        var u = L.updateEventProposal(db, c1, { title: "Changed", start: "2027-05-02T14:00", end: "2027-05-02T15:30", location: "Room 1", notes: "n" })
        p = db.getProposal(c1)
        check("change saved", u.ok === true && p.payload.title === "Changed" && p.payload.start === "2027-05-02T14:00"
              && p.payload.end === "2027-05-02T15:30" && p.payload.location === "Room 1" && p.payload.calendarName === "Work"
              && p.status === "pending", JSON.stringify(p))
        u = L.updateEventProposal(db, c1, { title: "Changed", start: "2027-05-02T14:00", end: "2027-05-02T13:00" })
        check("change with end before start refused", u.ok === false && db.getProposal(c1).payload.end === "2027-05-02T15:30", u.error)
        db.setProposalStatus(c1, "failed", "x", ["pending"])
        u = L.updateEventProposal(db, c1, { title: "Again", start: "2027-05-03", all_day: true })
        check("change of a failed one: pending again, all day", u.ok && db.getProposal(c1).status === "pending"
              && db.getProposal(c1).payload.allDay === true && db.getProposal(c1).result === "")
        u = L.updateEventProposal(db, lunch.id, { title: "Too late", start: "2027-05-03" })
        check("change after accept refused", u.ok === false && db.getProposal(lunch.id).payload.title === "Team lunch")

        // past events and the review rows
        check("past start detected", L.proposalEventInPast({ start: "2020-01-01T10:00", end: "2020-01-01T11:00" }, new Date(2026, 11, 21)) === true)
        check("future start not past", L.proposalEventInPast({ start: "2027-01-01", allDay: true }, new Date(2026, 11, 21)) === false)
        cal = mkCal({}); var past = db.createProposal("event", { title: "Past", start: "2020-01-01T10:00", end: "2020-01-01T11:00" }, conv, 0)
        r = accept(db, cal, past)
        check("past event can still be added", r.ok === true && cal.created.length === 1)
        var rows = L.proposalReviewRows(db.loadProposals("open"))
        var ids = rows.map(function(x) { return x.id })
        check("review rows: open ones only (pending + failed)", ids.indexOf(id) >= 0 && ids.indexOf(bad) >= 0 && ids.indexOf(c1) >= 0
              && ids.indexOf(lunch.id) < 0 && ids.indexOf(d1) < 0 && ids.indexOf(past) < 0, JSON.stringify(ids))
        check("review row shape", rows.length > 0 && rows[0].kind === "proposal-event" && rows[0].title === "Dentist"
              && rows[0].due === "2026-12-22 09:00" && rows[0].detail === "Work", JSON.stringify(rows[0]))

        // deleting the chat removes its cards
        s0 = signals
        db.deleteConversation(conv)
        check("deleteConversation removes its proposals", db.loadConversationProposals(conv).length === 0
              && db.loadProposals("all").length === 0 && signals > s0)

        console.log("RESULT: " + fails + " failures")
        Qt.quit()
    }
}
