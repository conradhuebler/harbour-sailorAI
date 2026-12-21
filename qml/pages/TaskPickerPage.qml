// Copyright (C) 2025 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Start a task inside an assistant chat (docs/UX_REVIEW.md F5). A tap on a task runs it at once
// in the chat; the context menu opens the prompt editor (TaskRunDialog) to change the prompt for
// this run only or to save the change to the task. Assistant tasks come first. The chat's model
// is used, not the task's own model (decision Q3); the header says which one. The pulley opens
// the Tasks page (TasksPage.qml) to create, edit or delete tasks.
// Claude Generated.

import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/DebugLogger.js" as DebugLogger

Page {
    id: pickerPage

    allowedOrientations: Orientation.All

    // The ChatPage that runs the task (runTaskInChat) and the label of its model
    property var chatPage: null
    property string modelLabel: ""

    function load() {
        var all = app.database.loadTasks()
        tasksModel.clear()
        var assistantCount = 0
        // Assistant tasks first, then the others; the order inside each group stays as loaded
        for (var pass = 0; pass < 2; pass++) {
            for (var i = 0; i < all.length; i++) {
                var isAssistant = all[i].assistant === 1
                if ((pass === 0) !== isAssistant) continue
                tasksModel.append({
                    taskId: all[i].id,
                    name: all[i].name || "",
                    prompt: all[i].prompt || "",
                    group: isAssistant ? "assistant" : "other"
                })
                if (isAssistant) assistantCount++
            }
        }
        tasks = all
        DebugLogger.logInfo("TaskPickerPage", "Loaded " + all.length + " tasks (" + assistantCount + " assistant tasks)")
    }

    property var tasks: []

    function taskById(id) {
        for (var i = 0; i < tasks.length; i++) if (tasks[i].id === id) return tasks[i]
        return null
    }

    // Tap: run with the stored prompt; the ChatPage pops this page and sends after 350 ms
    function runNow(id) {
        var task = taskById(id)
        if (!task || !chatPage) return
        DebugLogger.logInfo("TaskPickerPage", "Run '" + task.name + "' as stored")
        pageStack.pop(chatPage)
        chatPage.runTaskInChat(task, task.prompt, false, false)
    }

    // Context menu: the prompt editor; accepting it returns straight to the chat
    function edit(id, save) {
        var task = taskById(id)
        if (!task || !chatPage) return
        DebugLogger.logInfo("TaskPickerPage", "Edit '" + task.name + "' before running, save=" + save)
        var dlg = pageStack.push(Qt.resolvedUrl("../dialogs/TaskRunDialog.qml"), {
            "task": task,
            "savePermanently": save,
            "acceptDestination": chatPage,
            "acceptDestinationAction": PageStackAction.Pop
        })
        dlg.accepted.connect(function() {
            chatPage.runTaskInChat(task, dlg.promptText, dlg.savePermanently, false)
        })
    }

    Component.onCompleted: load()

    // Back from the Tasks page: show tasks created or changed there. Claude Generated
    onStatusChanged: if (status === PageStatus.Active) load()

    ListModel { id: tasksModel }

    SilicaListView {
        id: listView
        anchors.fill: parent
        model: tasksModel

        // Claude Generated
        PullDownMenu {
            MenuItem {
                text: qsTr("Manage tasks")
                onClicked: pageStack.push(Qt.resolvedUrl("TasksPage.qml"))
            }
        }

        header: Column {
            width: listView.width

            PageHeader { title: qsTr("Run a task") }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                bottomPadding: Theme.paddingLarge
                wrapMode: Text.WordWrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryHighlightColor
                text: qsTr("Tap a task to run it in this chat. It uses the chat's model (%1), not the model set in the task. Long-press to change the prompt first.")
                      .arg(pickerPage.modelLabel)
            }
        }

        section.property: "group"
        section.delegate: SectionHeader {
            text: section === "assistant" ? qsTr("Assistant tasks") : qsTr("Other tasks")
        }

        delegate: ListItem {
            id: taskItem
            width: listView.width
            contentHeight: Theme.itemSizeMedium
            onClicked: pickerPage.runNow(model.taskId)

            menu: ContextMenu {
                MenuItem {
                    text: qsTr("Edit once...")
                    onClicked: pickerPage.edit(model.taskId, false)
                }
                MenuItem {
                    text: qsTr("Edit and save...")
                    onClicked: pickerPage.edit(model.taskId, true)
                }
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin

                Label {
                    width: parent.width
                    truncationMode: TruncationMode.Fade
                    color: taskItem.highlighted ? Theme.highlightColor : Theme.primaryColor
                    text: "▶ " + model.name
                }
                Label {
                    width: parent.width
                    truncationMode: TruncationMode.Fade
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    text: model.prompt.replace(/\s+/g, " ")
                }
            }
        }

        ViewPlaceholder {
            enabled: tasksModel.count === 0
            text: qsTr("No tasks yet")
            hintText: qsTr("Pull down and tap 'Manage tasks' to create one")
        }

        VerticalScrollDecorator {}
    }
}
