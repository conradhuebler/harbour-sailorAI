// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// The phone's calendars (notebooks) for the "Calendar for new events" setting and the
// calendar_create check. The NotebookModel of org.nemomobile.calendar is created with
// Qt.createQmlObject inside try/catch: the type and its role names (uid, name, color,
// readOnly, isDefault, description) are taken from jolla-calendar / nemo-qml-plugin-calendar
// from memory and are NOT verified against the phone's plugins.qmltypes. A missing type leaves
// available = false and an empty list; nothing else breaks. Claude Generated.

import QtQuick 2.0
import "../js/DebugLogger.js" as DebugLogger

Item {
    id: root
    visible: false

    // Create the model only where it is needed (assistant chats, settings, picker)
    property bool active: true
    // true once the NotebookModel type could be created
    property bool available: false
    // Bumped whenever a row appears, disappears or changes: bind display texts to it
    property int revision: 0
    property var _model: null
    property bool _logged: false

    // Current calendars: [{ uid, name, color, readOnly, isDefault, description }]. Claude Generated
    function notebooks() {
        var out = []
        for (var i = 0; i < rep.count; i++) {
            var it = rep.itemAt(i)
            if (!it || !it.nbUid) continue
            out.push({ uid: it.nbUid, name: it.nbName, color: it.nbColor, readOnly: it.nbReadOnly,
                       isDefault: it.nbDefault, description: it.nbDescription })
        }
        return out
    }

    // The calendar with this uid, or null. Claude Generated
    function find(uid) {
        if (!uid) return null
        var list = notebooks()
        for (var i = 0; i < list.length; i++) if (list[i].uid === uid) return list[i]
        return null
    }

    function _create() {
        if (_model || !active) return
        try {
            _model = Qt.createQmlObject("import org.nemomobile.calendar 1.0; NotebookModel {}", root, "CalendarNotebooks")
            available = true
            DebugLogger.logInfo("CalendarNotebooks", "NotebookModel created")
        } catch (e) {
            available = false
            DebugLogger.logNormal("CalendarNotebooks", "NotebookModel not available: " + e)
        }
    }

    function _changed() {
        revision++
        logTimer.restart()
    }

    onActiveChanged: _create()
    Component.onCompleted: _create()

    Repeater {
        id: rep
        model: root._model
        delegate: Item {
            readonly property string nbUid: model.uid !== undefined && model.uid !== null ? String(model.uid) : ""
            readonly property string nbName: model.name !== undefined && model.name !== null ? String(model.name) : ""
            readonly property string nbColor: model.color !== undefined && model.color !== null ? String(model.color) : ""
            readonly property bool nbReadOnly: model.readOnly === true
            readonly property bool nbDefault: model.isDefault === true
            readonly property string nbDescription: model.description !== undefined && model.description !== null ? String(model.description) : ""
            onNbUidChanged: root._changed()
            onNbNameChanged: root._changed()
            onNbReadOnlyChanged: root._changed()
        }
        onItemAdded: root._changed()
        onItemRemoved: root._changed()
    }

    // One log line per change burst, for the device check of the role names
    Timer {
        id: logTimer
        interval: 500
        onTriggered: {
            var list = root.notebooks()
            DebugLogger.logInfo("CalendarNotebooks", list.length + " calendar(s): " + list.map(function(n) {
                return n.name + " [" + n.uid + "]" + (n.readOnly ? " read-only" : "") + (n.isDefault ? " default" : "")
            }).join(", "))
        }
    }
}
