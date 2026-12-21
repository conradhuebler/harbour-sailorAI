// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Headless test of the real components/CalendarNotebooks.qml and CalendarAccess.qml against a
// STUB org.nemomobile.calendar module (tests/calendar/imports): the calendar list is read from
// the NotebookModel, and create() puts the event only into the given notebook (calendarUid set
// before save) or refuses without saving. That the real plugin has these names is not shown.
// Run: QML_IMPORT_PATH=tests/calendar/imports qml6 -platform offscreen tests/calendar/calendar_access_test.qml
// Claude Generated
import QtQuick
import org.nemomobile.calendar 1.0
import "../../qml/components"

Item {
    property int fails: 0
    function check(name, cond, info) {
        if (!cond) fails++
        console.log((cond ? "PASS " : "FAIL ") + name + (info !== undefined ? "  [" + info + "]" : ""))
    }

    CalendarNotebooks { id: nbs }
    CalendarAccess { id: access; notebooksActive: true }
    CalendarAccess { id: lazyAccess }

    function create(acc, uid) {
        var out = null
        acc.create({ title: "Dentist", start: new Date(2026, 11, 22, 9, 0), end: new Date(2026, 11, 22, 10, 0),
                     allDay: false, location: "", notes: "", notebookUid: uid },
                   function(ok, msg) { out = { ok: ok, msg: msg } })
        return out
    }

    Timer {
        interval: 50; running: true
        onTriggered: {
            var list = nbs.notebooks()
            check("model created", nbs.available === true)
            check("three calendars listed", list.length === 3, JSON.stringify(list))
            var ex = nbs.find("nb-exch")
            check("read-only flag mapped", ex !== null && ex.readOnly === true)
            check("default flag mapped", nbs.find("nb-def") !== null && nbs.find("nb-def").isDefault === true)
            check("find unknown -> null", nbs.find("nb-x") === null && nbs.find("") === null)
            check("revision bumped", nbs.revision > 0, nbs.revision)
            check("inactive: no model", lazyAccess.notebooks().length === 0)

            var r = create(access, "nb-work")
            check("create ok", r && r.ok === true, r && r.msg)
            check("saved into chosen calendar", Calendar.savedEvents().length === 1 && Calendar.savedEvents()[0].calendarUid === "nb-work",
                  JSON.stringify(Calendar.savedEvents()))
            r = create(access, "")
            check("no uid refused", r && r.ok === false && Calendar.savedEvents().length === 1, r && r.msg)
            r = create(access, "nb-exch")
            check("read-only refused", r && r.ok === false && Calendar.savedEvents().length === 1, r && r.msg)
            r = create(access, "nb-gone")
            check("missing refused", r && r.ok === false && Calendar.savedEvents().length === 1, r && r.msg)
            Calendar.hasCalendarUid = false
            r = create(access, "nb-work")
            check("no calendarUid property: refused, not saved (no default fallback)",
                  r && r.ok === false && Calendar.savedEvents().length === 1, r && r.msg)
            Calendar.hasCalendarUid = true
            modifyTests()
        }
    }

    // ---- update() / remove() of existing events (Claude Generated) -----------------------
    // Events on 2026-12-22 in the stub calendar: a single event in the chosen calendar, one in
    // another calendar, a read-only one, a recurring one and an exception of a series.
    function ev(id, uid, extra) {
        var e = { instanceId: id, calendarUid: uid, readOnly: false, recur: 0, isException: false, displayLabel: id,
                  description: "d", location: "", allDay: false,
                  startTime: new Date(2026, 11, 22, 9, 0), endTime: new Date(2026, 11, 22, 10, 0) }
        for (var k in extra) e[k] = extra[k]
        return e
    }
    property var day: new Date(2026, 11, 22)
    property var steps: []
    function next() {
        if (!steps.length) { console.log("RESULT: " + fails + " failures"); Qt.quit(); return }
        steps.shift()()
    }
    function ref(id, uid) { return { instanceId: id, day: day, notebookUid: uid === undefined ? "nb-work" : uid } }
    function change(h) {
        return { title: "Moved", start: new Date(2026, 11, 23, h, 0), end: new Date(2026, 11, 23, h + 1, 0),
                 allDay: false, location: "Room 2", notes: undefined }
    }

    function modifyTests() {
        access.verifyDelay = 50
        Calendar.mockEvents = [ev("single", "nb-work"), ev("other", "nb-def"), ev("ro", "nb-work", { readOnly: true }),
                               ev("series", "nb-work", { recur: 2 }), ev("exc", "nb-work", { isException: true }),
                               ev("gone-later", "nb-work"), ev("exch", "nb-exch")]
        steps = [
            function() {
                access.list(day, day, function(events, err) {
                    var byId = {}
                    events.forEach(function(e) { byId[e.instanceId] = e })
                    check("list: instanceId + calendarUid mapped", byId.single && byId.single.calendarUid === "nb-work" && events.length === 7, JSON.stringify(byId.single))
                    check("list: single not recurring", byId.single.recurring === false && byId.single.readOnly === false)
                    check("list: series + exception recurring", byId.series.recurring === true && byId.exc.recurring === true)
                    check("list: read-only mapped", byId.ro.readOnly === true)
                    next()
                })
            },
            function() {
                access.update(ref("single"), change(14), function(ok, msg, confirmed) {
                    var e = Calendar.mockEvents.filter(function(x) { return x.instanceId === "single" })[0]
                    check("update: ok and confirmed", ok === true && confirmed === true, msg)
                    check("update: saved values", e && e.displayLabel === "Moved" && e.startTime.getHours() === 14
                          && e.startTime.getDate() === 23 && e.location === "Room 2" && e.calendarUid === "nb-work", JSON.stringify(e))
                    check("update: notes kept when undefined", e && e.description === "d")
                    next()
                })
            },
            function() {
                var n = Calendar.modificationCount
                access.update(ref("other"), change(15), function(ok, msg) {
                    check("update: event of another calendar refused, nothing saved", ok === false && Calendar.modificationCount === n, msg)
                    next()
                })
            },
            function() {
                var n = Calendar.modificationCount
                access.update(ref("ro"), change(15), function(ok, msg) {
                    check("update: read-only event refused", ok === false && Calendar.modificationCount === n, msg)
                    next()
                })
            },
            function() {
                var n = Calendar.modificationCount
                access.update(ref("series"), change(15), function(ok, msg) {
                    check("update: recurring event refused", ok === false && Calendar.modificationCount === n && msg.indexOf("recurring") >= 0, msg)
                    next()
                })
            },
            function() {
                var n = Calendar.modificationCount
                access.update(ref("exc"), change(15), function(ok, msg) {
                    check("update: exception of a series refused", ok === false && Calendar.modificationCount === n, msg)
                    next()
                })
            },
            function() {
                var n = Calendar.modificationCount
                access.update(ref("exch", "nb-exch"), change(15), function(ok, msg) {
                    check("update: read-only calendar refused", ok === false && Calendar.modificationCount === n, msg)
                    next()
                })
            },
            function() {
                access.update(ref("nope"), change(15), function(ok, msg) {
                    check("update: missing event refused", ok === false, msg)
                    next()
                })
            },
            function() {
                access.remove(ref("other"), function(ok, msg) {
                    check("remove: other calendar refused, nothing removed", ok === false && Calendar.removedIds.length === 0, msg)
                    next()
                })
            },
            function() {
                access.remove(ref("series"), function(ok, msg) {
                    check("remove: recurring refused", ok === false && Calendar.removedIds.length === 0, msg)
                    next()
                })
            },
            function() {
                access.remove(ref("gone-later"), function(ok, msg, confirmed) {
                    check("remove: single event removed and confirmed", ok === true && confirmed === true
                          && Calendar.removedIds.join() === "gone-later"
                          && !Calendar.mockEvents.some(function(x) { return x.instanceId === "gone-later" }), msg)
                    next()
                })
            },
            function() {
                Calendar.writesTakeEffect = false
                access.remove(ref("single", "nb-work"), function(ok, msg, confirmed) {
                    // "single" now lives on the 23rd: not found on the 22nd
                    check("remove: event moved away since -> not found", ok === false, msg)
                    next()
                })
            },
            function() {
                access.remove({ instanceId: "single", day: new Date(2026, 11, 23), notebookUid: "nb-work" }, function(ok, msg, confirmed) {
                    check("remove ignored by the device: not confirmed", ok === true && confirmed === false, msg)
                    next()
                })
            },
            function() {
                access.update({ instanceId: "single", day: new Date(2026, 11, 23), notebookUid: "nb-work" }, change(16), function(ok, msg, confirmed) {
                    check("update ignored by the device: not confirmed", ok === true && confirmed === false, msg)
                    Calendar.writesTakeEffect = true
                    next()
                })
            }
        ]
        next()
    }
}
