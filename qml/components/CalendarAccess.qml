// Copyright (C) 2025 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Reads and creates events in the Sailfish OS calendar (org.nemomobile.calendar) for the
// assistant's calendar tools. Needs the Calendar and Privileged sandbox permissions.
// New events go only into the calendar given as event.notebookUid (the one the user chose in
// Settings -> Assistant); there is no fallback to the default calendar. Claude Generated.

import QtQuick 2.0
import org.nemomobile.calendar 1.0
import "../js/DebugLogger.js" as DebugLogger

Item {
    id: root

    property var _queue: []
    property var _current: null
    property bool _busy: false
    // Load the list of calendars (needed for calendar_create); off where only events are read
    property alias notebooksActive: calendarNotebooks.active

    // [{ uid, name, readOnly, ... }] of the phone's calendars. Claude Generated
    function notebooks() { return calendarNotebooks.notebooks() }

    // Events whose start lies in [fromDate, toDate] (days). callback(events, error) with
    // events = [{ title, start (ms), end (ms), allDay, location, notes }]
    function list(fromDate, toDate, callback) {
        DebugLogger.logInfo("CalendarAccess", "list " + fromDate + " .. " + toDate)
        _queue.push({ from: fromDate, to: toDate, callback: callback })
        _next()
    }

    function _next() {
        if (_busy || _queue.length === 0) return
        _busy = true
        _current = _queue.shift()
        agenda.startDate = _current.from
        agenda.endDate = _current.to
        // The model loads asynchronously and emits updated(); the timer covers a missed signal
        collectTimer.interval = 1500
        collectTimer.restart()
    }

    function _collect() {
        collectTimer.stop()
        if (!_busy) return
        var events = []
        for (var i = 0; i < agenda.count; i++) {
            var ev = agenda.get(i, 256)  // EventObjectRole
            var occ = agenda.get(i, 257) // OccurrenceObjectRole
            if (!ev || !occ) continue
            events.push({
                title: ev.displayLabel,
                start: occ.startTime.getTime(),
                end: occ.endTime.getTime(),
                allDay: ev.allDay,
                location: ev.location,
                notes: ev.description ? String(ev.description).substring(0, 300) : ""
            })
        }
        var request = _current
        _current = null
        _busy = false
        DebugLogger.logInfo("CalendarAccess", "list answered with " + events.length + " events")
        request.callback(events, null)
        _next()
    }

    // event = { title, start (Date), end (Date), allDay, location, notes, notebookUid, notebookName };
    // callback(ok, message). Refuses (nothing saved) without a notebook uid, when the notebook is
    // gone or read-only, or when the event object has no calendarUid property to set: saving
    // without it would put the event into the default calendar.
    function create(event, callback) {
        var uid = event && event.notebookUid ? String(event.notebookUid) : ""
        if (!uid) { callback(false, "No calendar chosen for new events."); return }
        var nb = calendarNotebooks.find(uid)
        if (!nb) { callback(false, "The chosen calendar was not found on the phone."); return }
        if (nb.readOnly) { callback(false, "The chosen calendar \"" + nb.name + "\" is read-only."); return }
        try {
            var mod = Calendar.createNewEvent()
            if (typeof mod.calendarUid !== "string") {
                DebugLogger.logNormal("CalendarAccess", "create: event has no calendarUid property, not saved")
                callback(false, "This phone's calendar interface does not let the app choose the calendar; nothing was saved.")
                return
            }
            mod.calendarUid = uid
            if (mod.calendarUid !== uid) {
                DebugLogger.logNormal("CalendarAccess", "create: calendarUid did not take the value, not saved")
                callback(false, "The calendar could not be set on the new event; nothing was saved.")
                return
            }
            mod.displayLabel = event.title
            mod.allDay = event.allDay
            mod.location = event.location
            mod.description = event.notes
            mod.setStartTime(event.start, Qt.LocalTime)
            mod.setEndTime(event.end, Qt.LocalTime)
            mod.save()
            DebugLogger.logInfo("CalendarAccess", "created event in " + nb.name + " [" + uid + "]")
            callback(true, "")
        } catch (e) {
            callback(false, "Could not save the event: " + e)
        }
    }

    CalendarNotebooks { id: calendarNotebooks; active: false }

    AgendaModel {
        id: agenda
        onUpdated: {
            collectTimer.interval = 150 // let the model finish publishing its rows
            collectTimer.restart()
        }
    }

    Timer {
        id: collectTimer
        interval: 1500
        onTriggered: root._collect()
    }
}
