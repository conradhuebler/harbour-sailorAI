// Copyright (C) 2025 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Reads and creates events in the Sailfish OS calendar (org.nemomobile.calendar) for the
// assistant's calendar tools. Needs the Calendar and Privileged sandbox permissions.
// New events go only into the calendar given as event.notebookUid (the one the user chose in
// Settings -> Assistant); there is no fallback to the default calendar. update() and remove()
// change or delete one single (non-recurring), writable event of that same calendar, found again
// by its instanceId (Calendar.createModification(event) + save(), Calendar.remove(instanceId), as
// jolla-calendar does for a single event), and look again after a short wait to confirm.
// Claude Generated.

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
    // wait before checking a change/deletion (tests shorten it). Claude Generated
    property alias verifyDelay: verifyTimer.interval

    // [{ uid, name, readOnly, ... }] of the phone's calendars. Claude Generated
    function notebooks() { return calendarNotebooks.notebooks() }

    // Events whose start lies in [fromDate, toDate] (days). callback(events, error) with
    // events = [{ title, start (ms), end (ms), allDay, location, notes, instanceId, calendarUid,
    // readOnly, recurring }] (recurring: part of a series, or unknown)
    function list(fromDate, toDate, callback) {
        DebugLogger.logInfo("CalendarAccess", "list " + fromDate + " .. " + toDate)
        _queue.push({ from: fromDate, to: toDate, callback: callback })
        _next()
    }

    // Claude Generated: the live event object with instanceId on day, handed to
    // callback(ev, occ) while the model rows are valid (null, null when not found)
    function _withLiveEvent(day, instanceId, callback) {
        _queue.push({ from: day, to: day, instanceId: String(instanceId), live: callback })
        _next()
    }

    // Claude Generated: "" when ev (live CalendarEvent) may be changed/deleted in notebook uid
    function _editProblem(ev, uid) {
        if (!uid) return "No calendar chosen for the assistant."
        var nb = calendarNotebooks.find(uid)
        if (!nb) return "The chosen calendar was not found on the phone."
        if (nb.readOnly) return "The chosen calendar \"" + nb.name + "\" is read-only."
        if (String(ev.calendarUid || "") !== uid) return "The event is not in the chosen calendar."
        if (ev.readOnly === true) return "The event is read-only."
        // RecurOnce = 0 (plugins.qmltypes on the phone); an unknown value counts as recurring
        if (ev.recur !== 0 || ev.isException === true) return "The event belongs to a recurring series; only single events can be changed or deleted."
        return ""
    }

    // Claude Generated: look again after the write: callback(found event row or null)
    function _verify(day, instanceId, callback) {
        _verifyQueue.push({ day: day, instanceId: String(instanceId), callback: callback })
        verifyTimer.restart()
    }
    property var _verifyQueue: []
    function _runVerify() {
        var q = _verifyQueue
        _verifyQueue = []
        q.forEach(function(v) {
            list(v.day, v.day, function(events) {
                var hit = null
                for (var i = 0; i < events.length; i++) if (String(events[i].instanceId) === v.instanceId) hit = events[i]
                v.callback(hit)
            })
        })
    }

    // Claude Generated: change one event. ref = { instanceId, day (Date), notebookUid };
    // change = { title, start (Date), end (Date), allDay, location, notes (undefined = keep) }.
    // callback(ok, message, confirmed): confirmed false when the event was not seen with the new
    // start after the wait. Refuses (nothing saved) outside the chosen calendar, for read-only and
    // recurring events, or when the modification would move it to another calendar.
    function update(ref, change, callback) {
        var uid = ref && ref.notebookUid ? String(ref.notebookUid) : ""
        _withLiveEvent(ref.day, ref.instanceId, function(ev, occ) {
            if (!ev) { callback(false, "The event was not found any more.", false); return }
            var problem = _editProblem(ev, uid)
            if (problem) { callback(false, problem, false); return }
            try {
                var mod = Calendar.createModification(ev)
                if (!mod) { callback(false, "The calendar did not hand out a modification; nothing was saved.", false); return }
                if (typeof mod.calendarUid === "string" && mod.calendarUid !== uid) {
                    DebugLogger.logNormal("CalendarAccess", "update: modification is for calendar " + mod.calendarUid + ", not saved")
                    callback(false, "The change would not stay in the chosen calendar; nothing was saved.", false)
                    return
                }
                mod.displayLabel = change.title
                mod.location = change.location
                if (change.notes !== undefined) mod.description = change.notes
                mod.allDay = change.allDay
                mod.setStartTime(change.start, Qt.LocalTime)
                mod.setEndTime(change.end, Qt.LocalTime)
                mod.save()
                DebugLogger.logInfo("CalendarAccess", "updated event " + ref.instanceId + " in [" + uid + "]")
            } catch (e) {
                callback(false, "Could not save the change: " + e, false)
                return
            }
            var newDay = new Date(change.start.getFullYear(), change.start.getMonth(), change.start.getDate())
            _verify(newDay, ref.instanceId, function(row) {
                var ok = !!row && row.start === change.start.getTime() && row.title === change.title
                DebugLogger.logInfo("CalendarAccess", "update " + ref.instanceId + ": " + (ok ? "confirmed" : "not confirmed"))
                callback(true, "", ok)
            })
        })
    }

    // Claude Generated: delete one event (ref as in update). callback(ok, message, confirmed):
    // confirmed false when the event is still listed after the wait.
    function remove(ref, callback) {
        var uid = ref && ref.notebookUid ? String(ref.notebookUid) : ""
        _withLiveEvent(ref.day, ref.instanceId, function(ev, occ) {
            if (!ev) { callback(false, "The event was not found any more.", false); return }
            var problem = _editProblem(ev, uid)
            if (problem) { callback(false, problem, false); return }
            try {
                Calendar.remove(String(ev.instanceId))
                DebugLogger.logInfo("CalendarAccess", "removed event " + ref.instanceId + " from [" + uid + "]")
            } catch (e) {
                callback(false, "Could not delete the event: " + e, false)
                return
            }
            _verify(ref.day, ref.instanceId, function(row) {
                DebugLogger.logInfo("CalendarAccess", "remove " + ref.instanceId + ": " + (!row ? "confirmed" : "still listed"))
                callback(true, "", !row)
            })
        })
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
        var request = _current
        var events = []
        var liveEv = null, liveOcc = null
        for (var i = 0; i < agenda.count; i++) {
            var ev = agenda.get(i, 256)  // EventObjectRole
            var occ = agenda.get(i, 257) // OccurrenceObjectRole
            if (!ev || !occ) continue
            if (request.live) {
                if (!liveEv && String(ev.instanceId) === request.instanceId) { liveEv = ev; liveOcc = occ }
                continue
            }
            events.push({
                title: ev.displayLabel,
                start: occ.startTime.getTime(),
                end: occ.endTime.getTime(),
                allDay: ev.allDay,
                location: ev.location,
                notes: ev.description ? String(ev.description).substring(0, 300) : "",
                // for changing/deleting (CalendarTools.js calendarEventEditProblem). Claude Generated
                instanceId: ev.instanceId ? String(ev.instanceId) : "",
                calendarUid: ev.calendarUid ? String(ev.calendarUid) : "",
                readOnly: ev.readOnly === true,
                recurring: !(ev.recur === 0 && ev.isException !== true)
            })
        }
        _current = null
        _busy = false
        if (request.live) {
            // the live objects are used inside this call, while the rows are still valid
            DebugLogger.logInfo("CalendarAccess", "event " + request.instanceId + (liveEv ? " found" : " not found"))
            try { request.live(liveEv, liveOcc) } catch (e) { DebugLogger.logError("CalendarAccess", "live event handler: " + e) }
            _next()
            return
        }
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

    // the wait before looking at a changed/deleted event again (the calendar saves in a worker thread)
    Timer {
        id: verifyTimer
        interval: 1500
        onTriggered: root._runVerify()
    }

    Timer {
        id: collectTimer
        interval: 1500
        onTriggered: root._collect()
    }
}
