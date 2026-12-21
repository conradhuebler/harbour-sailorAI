// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Headless test of changing and deleting calendar events (docs/ASSISTANT.md "Changing and
// deleting events"): calendar_update / calendar_delete with a mock calendar in direct mode, ask
// mode and as an unattended run (ask), the scope rules (other calendar, read-only, recurring,
// missing event, switch off, wrong id), the result texts, the ids in calendar_events, and the
// proposal kinds 'event_update' / 'event_delete' on the REAL components/SimpleDatabase.qml
// (run-tests.sh sets XDG_DATA_HOME to a temp dir) with accept-once, stale and refusal checks.
// The real Nemo calendar and the card UI (Silica) cannot run here. Claude Generated
import QtQuick
import "../../qml/components"
import "../../qml/js/LLMApi.js" as L

Item {
    id: root
    property int fails: 0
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

    function t(d, h, m) { return new Date(2027, 0, d, h, m || 0).getTime() }
    function ev(id, uid, extra) {
        var e = { title: "Event " + id, start: t(12, 9), end: t(12, 10), allDay: false, location: "", notes: "",
                  instanceId: id, calendarUid: uid, readOnly: false, recurring: false }
        for (var k in extra) e[k] = extra[k]
        return e
    }
    function freshEvents() {
        return [ev("a1", "nb-work", { title: "Dentist", location: "Town" }),
                ev("b2", "nb-def", { title: "Other calendar" }),
                ev("c3", "nb-work", { title: "Locked", readOnly: true }),
                ev("d4", "nb-work", { title: "Weekly", recurring: true }),
                ev("e5", "nb-exch", { title: "Exchange meeting" }),
                ev("f6", "nb-work", { title: "Holiday", allDay: true, start: t(12, 0), end: t(12, 0) }),
                ev("g7", "nb-work", { title: "Unknown recurrence", recurring: undefined })]
    }

    // Mock cfg.calendar as ChatPage builds it; the events live in c.events
    function mkCal(opts, db) {
        opts = opts || {}
        var c = {
            enabled: opts.enabled !== false,
            writeAllowed: opts.writeAllowed === true,
            modifyAllowed: opts.modifyAllowed !== false,
            ask: opts.ask === true,
            writeNotebook: opts.writeNotebook === undefined ? "nb-work" : opts.writeNotebook,
            events: opts.events || freshEvents(),
            updates: [], removes: [], pending: [],
            notebooks: function() { return opts.notebooks || root.books },
            list: function(from, to, cb) {
                var a = new Date(from.getFullYear(), from.getMonth(), from.getDate()).getTime()
                var b = new Date(to.getFullYear(), to.getMonth(), to.getDate()).getTime() + 86400000
                cb(c.events.filter(function(e) { return e.start >= a && e.start < b }).map(function(e) {
                    return JSON.parse(JSON.stringify(e)) }), null)
            },
            create: function(e, cb) { cb(true, "") },
            update: function(ref, ch, cb) {
                c.updates.push({ ref: ref, change: ch })
                if (opts.defer) { c.pending.push(function() { cb(true, "", true) }); return }
                if (opts.deviceFail) { cb(false, "Could not save the change: boom", false); return }
                c.events.forEach(function(e) {
                    if (e.instanceId === ref.instanceId) {
                        e.title = ch.title; e.start = ch.start.getTime(); e.end = ch.end.getTime(); e.allDay = ch.allDay
                        e.location = ch.location; if (ch.notes !== undefined) e.notes = ch.notes
                    }
                })
                cb(true, "", opts.unconfirmed ? false : true)
            },
            remove: function(ref, cb) {
                c.removes.push(ref)
                if (opts.defer) { c.pending.push(function() { cb(true, "", true) }); return }
                c.events = c.events.filter(function(e) { return e.instanceId !== ref.instanceId })
                cb(true, "", opts.unconfirmed ? false : true)
            }
        }
        if (db) c.propose = function(payload, cb, kind) { var id = db.createProposal(kind || "event", payload, 0, 0); cb(id, id ? "" : "db") }
        return c
    }
    function run(cal, name, args) {
        var out = null
        L.executeAssistantTool({ folders: [], calendar: cal }, name, args, function(text, isError) { out = { text: text, err: isError } })
        return out
    }
    function toolNames(cal) {
        return L.assistantToolDefinitions({ folders: [], calendar: cal }).map(function(d) { return d.function.name })
    }
    function desc(cal, name) {
        var d = L.assistantToolDefinitions({ folders: [], calendar: cal }).filter(function(d) { return d.function.name === name })
        return d.length ? d[0].function.description : ""
    }
    function accept(db, cal, id) {
        var out = null
        L.acceptProposalAny(db, cal, id, function(ok, text, status) { out = { ok: ok, text: text, status: status } })
        return out
    }
    function find(cal, id) { return cal.events.filter(function(e) { return e.instanceId === id })[0] }
    function refOf(cal, id) {
        var r = run(cal, "calendar_events", { from: "2027-01-12" })
        var m = new RegExp("\\[id: (" + id + "@[^\\]]+)\\]").exec(r.text)
        return m ? m[1] : ""
    }

    Component.onCompleted: {
        var db = dbC.createObject(root)
        var cal, r, id, p, line

        // ---- offered only with the switch; descriptions per mode
        check("switch off: no update/delete tools", toolNames(mkCal({ modifyAllowed: false })).indexOf("calendar_update") < 0
              && toolNames(mkCal({ modifyAllowed: false })).indexOf("calendar_delete") < 0)
        check("switch on: both tools", toolNames(mkCal({})).indexOf("calendar_update") >= 0 && toolNames(mkCal({})).indexOf("calendar_delete") >= 0)
        check("modify without create switch: no calendar_create", toolNames(mkCal({})).indexOf("calendar_create") < 0)
        check("direct: delete description says cannot be undone", desc(mkCal({}), "calendar_delete").indexOf("CANNOT be undone") >= 0
              && desc(mkCal({}), "calendar_delete").indexOf("\"Work\"") >= 0, desc(mkCal({}), "calendar_delete"))
        check("descriptions: only when the user asked", desc(mkCal({}), "calendar_update").indexOf("only when the user asked") >= 0)
        check("ask: descriptions say proposal", desc(mkCal({ ask: true }), "calendar_update").indexOf("Nothing is changed") >= 0
              && desc(mkCal({ ask: true }), "calendar_delete").indexOf("never say it was deleted") >= 0)
        check("no calendar chosen: description explains", desc(mkCal({ writeNotebook: "" }), "calendar_update").indexOf("not possible right now") >= 0)
        line = L.calendarModifyPromptLine(mkCal({}))
        check("prompt line direct", line.indexOf("only when the tool result says so") >= 0 && line.indexOf("recurring events never") >= 0, line)
        line = L.calendarModifyPromptLine(mkCal({ ask: true }))
        check("prompt line ask: proposed, never moved", line.indexOf("PROPOSE") >= 0 && line.indexOf("never \"moved\"") >= 0, line)
        check("prompt line empty when off", L.calendarModifyPromptLine(mkCal({ modifyAllowed: false })) === "")

        // ---- ids in the event list
        cal = mkCal({})
        r = run(cal, "calendar_events", { from: "2027-01-12" })
        check("list: header line + id for the single writable event", r.text.indexOf("can be changed or deleted") >= 0
              && r.text.indexOf("[id: a1@2027-01-12T09:00]") >= 0 && r.text.indexOf("[id: f6@2027-01-12]") >= 0, r.text)
        check("list: no id for other calendar, read-only, recurring, unknown recurrence",
              r.text.indexOf("b2@") < 0 && r.text.indexOf("c3@") < 0 && r.text.indexOf("d4@") < 0 && r.text.indexOf("e5@") < 0
              && r.text.indexOf("g7@") < 0, r.text)
        check("list: recurring marked read only", r.text.indexOf("Weekly  [recurring: read only for the assistant]") >= 0, r.text)
        r = run(mkCal({ modifyAllowed: false }), "calendar_events", { from: "2027-01-12" })
        check("list without the switch: no ids", r.text.indexOf("[id:") < 0 && r.text.indexOf("can be changed") < 0, r.text)
        r = run(cal, "calendar_search", { query: "dentist", from: "2027-01-01", to: "2027-01-31" })
        check("search: id too", r.text.indexOf("[id: a1@2027-01-12T09:00]") >= 0, r.text)

        // ---- direct update
        cal = mkCal({})
        r = run(cal, "calendar_update", { id: "a1@2027-01-12T09:00", start: "2027-01-13T14:00" })
        check("update: moved, duration kept", !r.err && find(cal, "a1").start === t(13, 14) && find(cal, "a1").end === t(13, 15), r.text)
        check("update: result names before → after", r.text === "Changed \"Dentist\" in calendar \"Work\": time 2027-01-12 09:00-10:00 → 2027-01-13 14:00-15:00.", r.text)
        check("update: one device call, notes untouched", cal.updates.length === 1 && cal.updates[0].change.notes === undefined
              && cal.updates[0].ref.notebookUid === "nb-work" && cal.updates[0].ref.instanceId === "a1")
        cal = mkCal({})
        r = run(cal, "calendar_update", { id: "[id: a1@2027-01-12T09:00]", title: "Dentist (moved)", location: "", notes: "bring card" })
        check("update: title, location removed, notes; copied brackets accepted", !r.err && r.text.indexOf("title \"Dentist\" → \"Dentist (moved)\"") >= 0
              && r.text.indexOf("location \"Town\" → (none)") >= 0 && r.text.indexOf("notes replaced") >= 0 && find(cal, "a1").notes === "bring card", r.text)
        cal = mkCal({})
        r = run(cal, "calendar_update", { id: "a1@2027-01-12T09:00", all_day: true })
        check("update: timed -> all day", !r.err && find(cal, "a1").allDay === true && r.text.indexOf("(all day)") >= 0, r.text)
        r = run(mkCal({}), "calendar_update", { id: "f6@2027-01-12", all_day: false })
        check("update: all day -> timed without a start refused", r.err && r.text.indexOf("give a start with a time") >= 0, r.text)
        cal = mkCal({}); r = run(cal, "calendar_update", { id: "a1@2027-01-12T09:00", title: "Dentist" })
        check("update: nothing to change", r.err && r.text.indexOf("Nothing changed") === 0 && cal.updates.length === 0, r.text)
        cal = mkCal({}); r = run(cal, "calendar_update", { id: "a1@2027-01-12T09:00" })
        check("update: no fields", r.err && cal.updates.length === 0, r.text)
        cal = mkCal({}); r = run(cal, "calendar_update", { id: "a1@2027-01-12T09:00", end: "2027-01-12T08:00" })
        check("update: end before start", r.err && r.text.indexOf("end is before") >= 0 && cal.updates.length === 0, r.text)
        cal = mkCal({ unconfirmed: true }); r = run(cal, "calendar_update", { id: "a1@2027-01-12T09:00", start: "2027-01-12T11:00" })
        check("update: unconfirmed says so, not 'Changed'", !r.err && r.text.indexOf("was sent to calendar") >= 0
              && r.text.indexOf("do not say it is done") >= 0 && r.text.indexOf("Changed") !== 0, r.text)
        cal = mkCal({ deviceFail: true }); r = run(cal, "calendar_update", { id: "a1@2027-01-12T09:00", start: "2027-01-12T11:00" })
        check("update: device failure", r.err && r.text.indexOf("Not changed. Could not save") === 0, r.text)

        // ---- scope violations (direct)
        var bad = [
            ["other calendar", "b2@2027-01-12T09:00", "another calendar"],
            ["read-only event", "c3@2027-01-12T09:00", "read-only"],
            ["recurring", "d4@2027-01-12T09:00", "recurring series"],
            ["unknown recurrence", "g7@2027-01-12T09:00", "recurring series"],
            ["exchange (other, read-only calendar)", "e5@2027-01-12T09:00", "another calendar"],
            ["missing event", "zz@2027-01-12T09:00", "No event with this id"],
            ["wrong day", "a1@2027-01-14T09:00", "No event with this id"],
            ["not an id", "Dentist", "is not an event id"]
        ]
        bad.forEach(function(b) {
            var c1 = mkCal({})
            var u = run(c1, "calendar_update", { id: b[1], start: "2027-01-12T15:00" })
            var d = run(c1, "calendar_delete", { id: b[1] })
            check("refused " + b[0], u.err && d.err && u.text.indexOf("Not changed.") === 0 && d.text.indexOf("Not deleted.") === 0
                  && u.text.indexOf(b[2]) >= 0 && d.text.indexOf(b[2]) >= 0 && c1.updates.length === 0 && c1.removes.length === 0, u.text + " | " + d.text)
        })
        r = run(mkCal({ modifyAllowed: false }), "calendar_delete", { id: "a1@2027-01-12T09:00" })
        check("switch off: refused with the reason", r.err && r.text.indexOf("switched off") >= 0, r.text)
        r = run(mkCal({ writeNotebook: "nb-exch" }), "calendar_delete", { id: "e5@2027-01-12T09:00" })
        check("chosen calendar read-only: refused", r.err && r.text.indexOf("read-only") >= 0, r.text)
        r = run(mkCal({ notebooks: [] }), "calendar_delete", { id: "a1@2027-01-12T09:00" })
        check("calendar list not loaded: refused", r.err && r.text.indexOf("Nothing was changed; try again") >= 0, r.text)
        cal = mkCal({ writeNotebook: "nb-def" })
        r = run(cal, "calendar_delete", { id: "a1@2027-01-12T09:00" })
        check("event of the formerly chosen calendar: refused after the choice changed", r.err && cal.removes.length === 0, r.text)

        // ---- direct delete
        cal = mkCal({})
        r = run(cal, "calendar_delete", { id: "a1@2027-01-12T09:00" })
        check("delete: removed, text says cannot be undone", !r.err && !find(cal, "a1") && cal.removes.length === 1
              && r.text === "Deleted \"Dentist\" (2027-01-12 09:00-10:00) from calendar \"Work\". This cannot be undone.", r.text)
        cal = mkCal({ unconfirmed: true }); r = run(cal, "calendar_delete", { id: "a1@2027-01-12T09:00" })
        check("delete unconfirmed: not 'Deleted'", !r.err && r.text.indexOf("Deletion of") === 0 && r.text.indexOf("do not say it is done") >= 0, r.text)

        // ---- ask mode and unattended runs (ChatPage sets ask for unattended runs): proposals only
        ;[["ask", { ask: true }], ["unattended", { ask: true }]].forEach(function(mode) {
            var c2 = mkCal(mode[1], db)
            var n0 = db.loadProposals("all").length
            var u = run(c2, "calendar_update", { id: "a1@2027-01-12T09:00", start: "2027-01-12T16:00" })
            var d = run(c2, "calendar_delete", { id: "f6@2027-01-12" })
            check(mode[0] + ": nothing written", c2.updates.length === 0 && c2.removes.length === 0 && find(c2, "a1").start === t(12, 9) && !!find(c2, "f6"))
            check(mode[0] + ": result texts say proposed", !u.err && !d.err && u.text.indexOf("PROPOSED only, NOT changed") === 0
                  && u.text.indexOf("never say it was changed or moved") >= 0 && d.text.indexOf("PROPOSED only, NOT deleted") === 0, u.text + " | " + d.text)
            check(mode[0] + ": two proposals stored", db.loadProposals("all").length === n0 + 2)
            var bad2 = run(c2, "calendar_delete", { id: "b2@2027-01-12T09:00" })
            check(mode[0] + ": scope refused before proposing", bad2.err && db.loadProposals("all").length === n0 + 2, bad2.text)
        })
        r = run(mkCal({ ask: true }), "calendar_delete", { id: "a1@2027-01-12T09:00" })
        check("ask without propose(): refused", r.err && r.text.indexOf("Proposals are not available") >= 0, r.text)

        // ---- proposals: payloads and accept
        var all = db.loadProposals("all")
        var upd = all.filter(function(x) { return x.kind === "event_update" })[0]
        var del = all.filter(function(x) { return x.kind === "event_delete" })[0]
        check("update payload", upd && upd.payload.ref === "a1@2027-01-12T09:00" && upd.payload.instanceId === "a1"
              && upd.payload.calendarUid === "nb-work" && upd.payload.calendarName === "Work"
              && upd.payload.before.start === "2027-01-12T09:00" && upd.payload.after.start === "2027-01-12T16:00"
              && upd.payload.after.end === "2027-01-12T17:00" && upd.payload.notesChanged === false, JSON.stringify(upd && upd.payload))
        check("delete payload", del && del.payload.ref === "f6@2027-01-12" && del.payload.snapshot.title === "Holiday"
              && del.payload.snapshot.allDay === true, JSON.stringify(del && del.payload))
        var rows = L.proposalReviewRows(db.loadProposals("open"))
        var rowU = rows.filter(function(x) { return x.id === upd.id })[0]
        check("review row for a change", rowU && rowU.kind === "proposal-event" && rowU.title === "Dentist" && rowU.due === "2027-01-12 09:00", JSON.stringify(rowU))
        check("review row for a deletion", rows.some(function(x) { return x.id === del.id && x.title === "Holiday" }))

        cal = mkCal({})
        r = accept(db, cal, upd.id)
        p = db.getProposal(upd.id)
        check("accept change: one update, accepted with calendar name", r.ok && cal.updates.length === 1 && p.status === "accepted"
              && p.result === "Work" && find(cal, "a1").start === t(12, 16), JSON.stringify(p) + " " + (r && r.text))
        r = accept(db, cal, upd.id)
        check("accept change twice: refused, no second write", r.ok === false && cal.updates.length === 1, r.text)
        r = accept(db, cal, del.id)
        check("accept delete: removed once", r.ok && cal.removes.length === 1 && !find(cal, "f6") && db.getProposal(del.id).status === "accepted", r.text)

        // double tap during an asynchronous device call
        var asyncCal = mkCal({ defer: true })
        id = db.createProposal("event_delete", L.calendarDeletePayload("a1@2027-01-12T09:00", ev("a1", "nb-work", { title: "Dentist", location: "Town" }),
                                                                    root.books[0]), 0, 0)
        r = accept(db, asyncCal, id)
        check("async: first tap claims and waits", r === null && db.getProposal(id).status === "accepted" && db.getProposal(id).result === "")
        r = accept(db, asyncCal, id)
        check("async: second tap refused", r && r.ok === false && asyncCal.removes.length === 1, r ? r.text : "none")
        asyncCal.pending[0]()
        check("async: done once", db.getProposal(id).result === "Work")
        asyncCal.pending[0]()
        check("async: second device answer changes nothing", db.getProposal(id).status === "accepted" && db.getProposal(id).result === "Work")

        // stale and refused at accept time
        function delProp(evId, extra) {
            return db.createProposal("event_delete", L.calendarDeletePayload(evId + "@2027-01-12T09:00",
                                     ev(evId, "nb-work", extra || { title: "Dentist", location: "Town" }), root.books[0]), 0, 0)
        }
        cal = mkCal({}); find(cal, "a1").title = "Dentist (renamed by hand)"
        id = delProp("a1"); r = accept(db, cal, id)
        check("stale: changed since -> failed, nothing removed", r.ok === false && cal.removes.length === 0 && db.getProposal(id).status === "failed"
              && db.getProposal(id).result.indexOf("changed since the proposal") >= 0, db.getProposal(id).result)
        cal = mkCal({}); cal.events = cal.events.filter(function(e) { return e.instanceId !== "a1" })
        id = delProp("a1"); r = accept(db, cal, id)
        check("stale: event gone -> failed", r.ok === false && db.getProposal(id).result.indexOf("no longer exists") >= 0, db.getProposal(id).result)
        cal = mkCal({ modifyAllowed: false }); id = delProp("a1"); r = accept(db, cal, id)
        check("switch off since: failed, card reason without model sentence", r.ok === false && cal.removes.length === 0
              && db.getProposal(id).result.indexOf("switched off") >= 0 && db.getProposal(id).result.indexOf("Tell the user") < 0, db.getProposal(id).result)
        cal = mkCal({ writeNotebook: "nb-def" }); r = accept(db, cal, id)
        check("chosen calendar changed since: failed", r.ok === false && cal.removes.length === 0
              && db.getProposal(id).result.indexOf("no longer the calendar chosen") >= 0, db.getProposal(id).result)
        cal = mkCal({}); find(cal, "a1").recurring = true; r = accept(db, cal, id)
        check("became recurring: failed", r.ok === false && cal.removes.length === 0 && db.getProposal(id).result.indexOf("recurring") >= 0, db.getProposal(id).result)
        cal = mkCal({}); r = accept(db, cal, id)
        check("retry after failure works", r.ok === true && cal.removes.length === 1 && db.getProposal(id).status === "accepted", r.text)
        cal = mkCal({ unconfirmed: true }); id = delProp("a1"); r = accept(db, cal, id)
        check("unconfirmed: result marked", r.ok === true && db.getProposal(id).result === "unconfirmed:Work", db.getProposal(id).result)
        id = db.createProposal("event_update", { ref: "a1@2027-01-12T09:00", instanceId: "a1", calendarUid: "nb-work", calendarName: "Work",
                                                 before: { title: "Dentist", start: "2027-01-12T09:00", end: "2027-01-12T10:00", allDay: false, location: "Town" },
                                                 after: { title: "", start: "nonsense" } }, 0, 0)
        cal = mkCal({}); r = accept(db, cal, id)
        check("broken change payload: failed, no write", r.ok === false && cal.updates.length === 0 && db.getProposal(id).status === "failed", r.text)
        cal = mkCal({ deviceFail: true })
        id = db.createProposal("event_update", { ref: "a1@2027-01-12T09:00", instanceId: "a1", calendarUid: "nb-work", calendarName: "Work",
                                                 before: { title: "Dentist", start: "2027-01-12T09:00", end: "2027-01-12T10:00", allDay: false, location: "Town" },
                                                 after: { title: "Dentist", start: "2027-01-12T11:00", end: "2027-01-12T12:00", allDay: false, location: "Town" } }, 0, 0)
        r = accept(db, cal, id)
        check("device failure on accept: failed with its message", r.ok === false && db.getProposal(id).result.indexOf("boom") >= 0, db.getProposal(id).result)

        // "Change" on an update card
        var u = L.updateEventChangeProposal(db, id, { title: "Dentist", start: "2027-01-12T15:00", end: "2027-01-12T15:30", location: "Town" })
        p = db.getProposal(id)
        check("change of an update card: new after, pending, before kept", u.ok && p.status === "pending" && p.payload.after.start === "2027-01-12T15:00"
              && p.payload.after.end === "2027-01-12T15:30" && p.payload.before.start === "2027-01-12T09:00", JSON.stringify(p.payload))
        u = L.updateEventChangeProposal(db, id, { title: "Dentist", start: "2027-01-12T09:00", end: "2027-01-12T10:00", location: "Town" })
        check("change back to the old values refused", u.ok === false && db.getProposal(id).payload.after.start === "2027-01-12T15:00", u.error)
        check("dismiss an update card", L.dismissProposal(db, id) === true && db.getProposal(id).status === "dismissed")
        cal = mkCal({}); r = accept(db, cal, id)
        check("accept after dismiss refused", r.ok === false && cal.updates.length === 0)
        check("new-event cards still go the old way", (function() {
            var c3 = mkCal({ writeAllowed: true }); var created = 0
            c3.create = function(e, cb) { created++; cb(true, "") }
            var nid = db.createProposal("event", { title: "New", start: "2027-02-01T10:00", end: "2027-02-01T11:00" }, 0, 0)
            var rr = accept(db, c3, nid)
            return rr.ok && created === 1 && db.getProposal(nid).result === "Work"
        })())

        // tool lines
        check("tool line defaults", L.compactToolLine({}, "calendar_delete", { id: "x" }) === "🔧 Calendar: delete an event"
              && L.compactToolLine({}, "calendar_update", { id: "x" }) === "🔧 Calendar: change an event")

        console.log("RESULT: " + fails + " failures")
        Qt.quit()
    }
}
