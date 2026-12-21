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
