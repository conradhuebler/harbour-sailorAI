// Copyright (C) 2025 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// The editing step of a task start inside the assistant conversation (opened from the context
// menu of TaskPickerPage): change the task's prompt for this run only, or save the change to the
// task. The chat then shows only "▶ <task name>". Choosing the task moved to TaskPickerPage
// (docs/UX_REVIEW.md F5). Claude Generated.

import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/DebugLogger.js" as DebugLogger

Dialog {
    id: dialog

    // The task to run (a row of app.database.loadTasks()); set by the push
    property var task: null
    property alias promptText: promptField.text
    // Preset by the caller ("Edit and save..." = true); the switch can still change it
    property bool savePermanently: false
    readonly property bool edited: !!task && promptField.text.trim() !== (task.prompt || "").trim()

    allowedOrientations: Orientation.All
    canAccept: !!task && promptField.text.trim().length > 0

    Component.onCompleted: {
        promptField.text = task ? (task.prompt || "") : ""
        DebugLogger.logInfo("TaskRunDialog", "Opened for task=" + (task ? task.name : "none") + ", save preset=" + savePermanently)
    }

    onAccepted: DebugLogger.logInfo("TaskRunDialog", "Accepted: task=" + (task ? task.name : "none")
                                    + ", prompt " + promptField.text.length + " characters, edited=" + edited + ", saved=" + savePermanently)

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        VerticalScrollDecorator {}

        Column {
            id: column
            width: parent.width

            DialogHeader {
                title: dialog.task ? dialog.task.name : qsTr("Run a task")
                acceptText: qsTr("Run")
            }

            // Claude Generated: landscape: the form keeps a readable width, centred; the header
            // stays full width (CLAUDE.md "Orientation")
            Column {
                width: Math.min(parent.width, app.contentMaxWidth)
                anchors.horizontalCenter: parent.horizontalCenter

                TextArea {
                    id: promptField
                    width: parent.width
                    label: dialog.edited ? qsTr("Prompt (changed)") : qsTr("Prompt")
                }

                TextSwitch {
                    id: saveSwitch
                    checked: dialog.savePermanently
                    onCheckedChanged: dialog.savePermanently = checked
                    text: qsTr("Save the change to the task")
                    description: qsTr("Off: the change applies to this run only.")
                }
            }
        }
    }
}
