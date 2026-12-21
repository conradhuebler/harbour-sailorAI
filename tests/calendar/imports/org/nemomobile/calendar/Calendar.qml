// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Test stub of the org.nemomobile.calendar singleton (desktop only). Role and property names
// follow what CalendarAccess.qml expects; they are NOT checked against the real plugin.
// Claude Generated
pragma Singleton
import QtQuick

QtObject {
    id: root
    // Calendars the stub NotebookModel lists
    property var mockNotebooks: [
        { uid: "nb-work", name: "Work", color: "#ff0000", readOnly: false, isDefault: false },
        { uid: "nb-exch", name: "Exchange", color: "#00ff00", readOnly: true, isDefault: false },
        { uid: "nb-def", name: "Personal", color: "#0000ff", readOnly: false, isDefault: true }
    ]
    // false: the new event has no calendarUid property (an API without it)
    property bool hasCalendarUid: true
    // Every event object handed out; savedEvents() lists those whose save() was called
    property var mods: []

    function savedEvents() {
        var out = []
        for (var i = 0; i < mods.length; i++)
            if (mods[i].saveCount > 0)
                out.push({ calendarUid: mods[i].calendarUid === undefined ? "(default)" : mods[i].calendarUid,
                           displayLabel: mods[i].displayLabel })
        return out
    }

    // Events of the stub AgendaModel: { instanceId, calendarUid, readOnly, recur (0 = once),
    // isException, displayLabel, description, location, allDay, startTime, endTime (Date) }.
    // Claude Generated
    property var mockEvents: []
    property var removedIds: []
    property int modificationCount: 0
    // false: remove() / save() of a modification do nothing (the device ignores the call)
    property bool writesTakeEffect: true

    function _replaceEvent(id, fn) {
        var out = []
        for (var i = 0; i < mockEvents.length; i++) {
            var e = mockEvents[i]
            if (e.instanceId === id) { e = fn(e); if (e) out.push(e) } else out.push(e)
        }
        mockEvents = out
    }

    // Calendar.createModification(event): prefilled like the real one; save() writes back
    function createModification(ev) {
        var src = "import QtQuick; QtObject { property string instanceId; property string calendarUid; "
                + "property string displayLabel; property bool allDay; property string location; property string description; "
                + "property var startTime; property var endTime; property int saveCount: 0; signal saved(); "
                + "function setStartTime(t, spec) { startTime = t } function setEndTime(t, spec) { endTime = t } "
                + "function save() { saveCount++; saved() } }"
        var mod = Qt.createQmlObject(src, root, "MockModification")
        mod.instanceId = ev.instanceId; mod.calendarUid = ev.calendarUid; mod.displayLabel = ev.displayLabel
        mod.allDay = ev.allDay; mod.location = ev.location || ""; mod.description = ev.description || ""
        mod.startTime = ev.startTime; mod.endTime = ev.endTime
        mod.saved.connect(function() {
            modificationCount++
            if (!writesTakeEffect) return
            _replaceEvent(mod.instanceId, function(e) {
                return { instanceId: e.instanceId, calendarUid: mod.calendarUid, readOnly: e.readOnly, recur: e.recur,
                         isException: e.isException, displayLabel: mod.displayLabel, description: mod.description,
                         location: mod.location, allDay: mod.allDay, startTime: mod.startTime, endTime: mod.endTime }
            })
        })
        return mod
    }

    function remove(instanceId, time) {
        removedIds = removedIds.concat([instanceId])
        if (writesTakeEffect) _replaceEvent(instanceId, function(e) { return null })
    }

    function createNewEvent() {
        var src = "import QtQuick; QtObject { "
                + (hasCalendarUid ? "property string calendarUid: \"\"; " : "")
                + "property string displayLabel; property bool allDay; property string location; property string description; "
                + "property var startTime; property var endTime; property int saveCount: 0; "
                + "function setStartTime(t, spec) { startTime = t } function setEndTime(t, spec) { endTime = t } "
                + "function save() { saveCount++ } }"
        var mod = Qt.createQmlObject(src, root, "MockEventModification")
        mods.push(mod)
        return mod
    }
}
