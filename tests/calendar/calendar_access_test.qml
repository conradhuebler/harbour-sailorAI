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

            console.log("RESULT: " + fails + " failures")
            Qt.quit()
        }
    }
}
