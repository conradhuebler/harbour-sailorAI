// Copyright (C) 2025 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Reads and creates events in the Sailfish OS calendar (org.nemomobile.calendar) for the
// assistant's calendar tools. Needs the Calendar and Privileged sandbox permissions.
// Claude Generated.

import QtQuick 2.0
import org.nemomobile.calendar 1.0
import "../js/DebugLogger.js" as DebugLogger

Item {
    id: root

    property var _queue: []
    property var _current: null
    property bool _busy: false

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

    // event = { title, start (Date), end (Date), allDay, location, notes }; callback(ok, message)
    function create(event, callback) {
        try {
            var mod = Calendar.createNewEvent()
            mod.displayLabel = event.title
            mod.allDay = event.allDay
            mod.location = event.location
            mod.description = event.notes
            mod.setStartTime(event.start, Qt.LocalTime)
            mod.setEndTime(event.end, Qt.LocalTime)
            mod.save()
            callback(true, "")
        } catch (e) {
            callback(false, "Could not save the event: " + e)
        }
    }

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
