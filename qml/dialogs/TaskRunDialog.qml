// Copyright (C) 2025 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Start a task inside the assistant conversation: choose the task, optionally change its prompt
// for this run only or save the change to the task. The chat then shows only "▶ <task name>".
// Claude Generated.

import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/DebugLogger.js" as DebugLogger

Dialog {
    id: dialog

    property var tasks: []
    property var selectedTask: tasks.length > 0 ? tasks[taskCombo.currentIndex] : null
    property alias promptText: promptField.text
    property alias savePermanently: saveSwitch.checked
    readonly property bool edited: selectedTask && promptField.text.trim() !== (selectedTask.prompt || "").trim()

    canAccept: selectedTask !== null && promptField.text.trim().length > 0

    Component.onCompleted: {
        tasks = app.database.loadTasks()
        if (tasks.length > 0) promptField.text = tasks[0].prompt || ""
        DebugLogger.logInfo("TaskRunDialog", "Opened with " + tasks.length + " tasks")
    }

    onAccepted: DebugLogger.logInfo("TaskRunDialog", "Accepted: task=" + (selectedTask ? selectedTask.name : "none")
                                    + ", prompt " + promptField.text.length + " characters, edited=" + edited + ", saved=" + saveSwitch.checked)

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        VerticalScrollDecorator {}

        Column {
            id: column
            width: parent.width

            DialogHeader {
                title: qsTr("Run a task")
                acceptText: qsTr("Run")
            }

            ComboBox {
                id: taskCombo
                width: parent.width
                currentIndex: 0
                label: qsTr("Task")
                menu: ContextMenu {
                    Repeater {
                        model: dialog.tasks
                        MenuItem { text: modelData.name }
                    }
                }
                onCurrentIndexChanged: {
                    if (dialog.tasks.length > currentIndex) promptField.text = dialog.tasks[currentIndex].prompt || ""
                }
            }

            Label {
                visible: dialog.tasks.length === 0
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WordWrap
                color: Theme.secondaryHighlightColor
                text: qsTr("No tasks yet. Create tasks in the Tasks tab.")
            }

            TextArea {
                id: promptField
                width: parent.width
                label: dialog.edited ? qsTr("Prompt (changed)") : qsTr("Prompt")
            }

            TextSwitch {
                id: saveSwitch
                visible: dialog.edited
                text: qsTr("Save the change to the task")
                description: qsTr("Off: the change applies to this run only.")
            }
        }
    }
}
