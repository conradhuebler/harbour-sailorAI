// Copyright (C) 2024 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// The Tasks page: every task template (assistant tasks first, then the others), each runnable
// in one tap; tap a row for its run history (TaskRunsPage), long-press to edit or delete.
// Replaces the former Tasks tab. Opened from the pulleys of the Chats and Assistant tabs, the
// "Tasks (N)" row of the Assistant tab and the task list of a chat (TaskPickerPage).
// Claude Generated.

import QtQuick 2.0
import Sailfish.Silica 1.0
import Nemo.Configuration 1.0
import "../js/LLMApi.js" as LLMApi
import "../js/DebugLogger.js" as DebugLogger
import "../js/TaskRunner.js" as TaskRunner

Page {
    id: tasksPage
    objectName: "tasksPage"
    allowedOrientations: Orientation.All

    // The tab host (ConversationListPage); handed on to TaskRunsPage for its date headers.
    // Null when opened from a chat's task list: then it is looked up on the page stack.
    property var labelHost: null

    ConfigurationValue { id: lastAliasConfig; key: "/SailorAI/last_selected_alias"; defaultValue: "" }
    ConfigurationValue { id: lastModelConfig; key: "/SailorAI/last_selected_model"; defaultValue: "" }

    // Claude Generated
    function _host() {
        if (labelHost) return labelHost
        try {
            return pageStack.find(function(p) { return p.objectName === "conversationListPage" }) || null
        } catch (e) {
            DebugLogger.logVerbose("TasksPage", "Tab host not found: " + e.toString())
            return null
        }
    }

    // Assistant tasks first, then the others, so the two sections stay contiguous. Claude Generated
    function reload() {
        var all = app.database.loadTasks()
        tasksModel.clear()
        for (var pass = 0; pass < 2; pass++) {
            for (var i = 0; i < all.length; i++) {
                var isAssistant = all[i].assistant === 1
                if ((pass === 0) !== isAssistant) continue
                var row = all[i]
                row.group = isAssistant ? "assistant" : "other"
                // One type per ListModel role (NULL in older rows)
                row.assistant = isAssistant ? 1 : 0
                row.schedule = row.schedule || ""
                // "Start in the background": NULL (older rows) counts as on. Claude Generated
                row.background = row.background === 0 ? 0 : 1
                row.dest = row.dest || "day"
                row.run_count = row.run_count || 0
                tasksModel.append(row)
            }
        }
        DebugLogger.logInfo("TasksPage", "Loaded " + tasksModel.count + " tasks")
    }

    // newAssistant: preset the assistant switch and the last used model (Assistant tab pulley).
    // Claude Generated
    function createTask(newAssistant) {
        var props = {}
        if (newAssistant) props = { "taskAliasId": lastAliasConfig.value, "taskModel": lastModelConfig.value, "taskAssistant": true }
        var dlg = pageStack.push(Qt.resolvedUrl("TaskEditPage.qml"), props)
        dlg.accepted.connect(function() {
            app.database.createTask(dlg.taskName.trim(), dlg.taskPrompt.trim(),
                                    dlg.taskAliasId, dlg.taskModel, dlg.taskWebSearch, dlg.taskAutoWebFetch,
                                    dlg.taskAssistant, dlg.taskSchedule, dlg.taskDest, dlg.taskBackground)
            reload()
        })
    }

    // Claude Generated
    function editTask(task) {
        var dlg = pageStack.push(Qt.resolvedUrl("TaskEditPage.qml"), {
            "taskId": task.id,
            "taskName": task.name,
            "taskPrompt": task.prompt,
            "taskAliasId": task.provider_alias || "",
            "taskModel": task.model_name || "",
            "taskWebSearch": task.web_search === undefined ? -1 : task.web_search,
            "taskAutoWebFetch": task.auto_web_fetch === undefined ? -1 : task.auto_web_fetch,
            "taskAssistant": task.assistant === 1,
            "taskSchedule": task.schedule || "",
            "taskDest": task.dest || "day",
            "taskBackground": task.background !== 0
        })
        var rowId = task.id
        dlg.accepted.connect(function() {
            app.database.updateTask(rowId, dlg.taskName.trim(), dlg.taskPrompt.trim(),
                                    dlg.taskAliasId, dlg.taskModel, dlg.taskWebSearch, dlg.taskAutoWebFetch,
                                    dlg.taskAssistant, dlg.taskSchedule, dlg.taskDest, dlg.taskBackground)
            reload()
        })
    }

    // Claude Generated
    function deleteTask(taskId) {
        app.database.deleteTask(taskId)
        DebugLogger.logInfo("TasksPage", "Deleted task: " + taskId)
        reload()
    }

    // A due scheduled task run by hand counts as today's scheduled run (decision Q4), so the
    // scheduler does not start it a second time (as before in the Assistant tab). Claude Generated
    function runTask(task) {
        if (LLMApi.getProviderAliases().indexOf(task.provider_alias) === -1) {
            pageStack.push(Qt.resolvedUrl("../dialogs/InfoDialog.qml"), {
                "title": qsTr("Provider unavailable"),
                "message": qsTr("This task's provider is no longer configured. Edit the task and pick a model.")
            })
            return
        }
        if (app.dueTaskIds.indexOf(task.id) !== -1) {
            app.database.markTaskAutoRun(task.id, Qt.formatDate(new Date(), "yyyy-MM-dd"))
            app.dueTaskIds = app.dueTaskIds.filter(function(id) { return id !== task.id })
            DebugLogger.logInfo("TasksPage", "Due task '" + task.name + "' run by hand")
        }
        TaskRunner.runTask(app, app.database, task, false)
    }

    // Refresh when returning from a run, an edit or the run history. Claude Generated
    onStatusChanged: if (status === PageStatus.Active) reload()

    Component.onCompleted: reload()

    ListModel { id: tasksModel }

    SilicaListView {
        id: listView
        anchors.fill: parent
        model: tasksModel

        PullDownMenu {
            MenuItem {
                text: qsTr("New assistant task")
                onClicked: tasksPage.createTask(true)
            }
            MenuItem {
                text: qsTr("New task")
                onClicked: tasksPage.createTask(false)
            }
        }

        header: PageHeader { title: qsTr("Tasks") }

        section.property: "group"
        section.delegate: SectionHeader {
            text: section === "assistant" ? qsTr("Assistant tasks") : qsTr("Other tasks")
        }

        delegate: ListItem {
            id: taskRow
            width: listView.width
            contentHeight: Math.max(Theme.itemSizeLarge, taskColumn.height + 2 * Theme.paddingMedium)

            property bool providerAvailable: LLMApi.getProviderAliases().indexOf(model.provider_alias) !== -1
            // Scheduled but not started yet (the scheduler waits for the Assistant tab, decision Q4)
            property bool isDue: app.dueTaskIds.indexOf(model.id) !== -1

            onClicked: pageStack.push(Qt.resolvedUrl("TaskRunsPage.qml"), {
                "taskId": model.id,
                "labelHost": tasksPage._host()
            })

            Column {
                id: taskColumn
                anchors.left: parent.left
                anchors.leftMargin: Theme.horizontalPageMargin
                anchors.right: runButton.left
                anchors.rightMargin: Theme.paddingMedium
                anchors.verticalCenter: parent.verticalCenter
                spacing: Theme.paddingSmall

                Label {
                    width: parent.width
                    text: model.name
                    font.pixelSize: Theme.fontSizeMedium
                    color: taskRow.highlighted ? Theme.highlightColor : Theme.primaryColor
                    truncationMode: TruncationMode.Fade
                }
                Label {
                    width: parent.width
                    text: (model.prompt || "").replace(/\s+/g, " ")
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    truncationMode: TruncationMode.Fade
                }
                // Assistant tasks: due mark, schedule and where the result goes
                Label {
                    visible: model.group === "assistant"
                    width: parent.width
                    truncationMode: TruncationMode.Fade
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: taskRow.isDue ? Theme.highlightColor : Theme.secondaryColor
                    text: (taskRow.isDue ? qsTr("Due now") + " · " : "")
                          + (model.schedule ? qsTr("daily at %1").arg(model.schedule) : qsTr("manual"))
                          + " · " + (model.dest === "own" ? qsTr("in its own chat") : qsTr("in today's assistant chat"))
                }
                Row {
                    width: parent.width
                    spacing: Theme.paddingMedium
                    Label {
                        // A width, so a long model name fades instead of running under the
                        // run count or off the row (UX_REVIEW F15).
                        width: parent.width - (runCountLabel.visible ? runCountLabel.width + parent.spacing : 0)
                        truncationMode: TruncationMode.Fade
                        text: {
                            var alias = LLMApi.getProviderAlias(model.provider_alias);
                            var providerName = alias ? alias.name : (model.provider_alias || qsTr("No model"));
                            return model.model_name ? providerName + " (" + model.model_name + ")" : providerName;
                        }
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: taskRow.providerAvailable ? Theme.highlightColor : Theme.errorColor
                    }
                    Label {
                        id: runCountLabel
                        visible: model.run_count > 0
                        text: qsTr("%1 runs").arg(model.run_count)
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: Theme.secondaryColor
                    }
                }
            }

            // Run is the primary action, so it is a one-tap button, not buried in the menu.
            IconButton {
                id: runButton
                anchors.right: parent.right
                anchors.rightMargin: Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
                icon.source: "image://theme/icon-m-play"
                enabled: taskRow.providerAvailable
                opacity: enabled ? 1.0 : 0.4
                onClicked: tasksPage.runTask(model)
            }

            menu: ContextMenu {
                MenuItem {
                    text: qsTr("Run")
                    onClicked: tasksPage.runTask(model)
                }
                MenuItem {
                    text: qsTr("Edit")
                    onClicked: tasksPage.editTask(model)
                }
                MenuItem {
                    text: qsTr("Delete")
                    onClicked: {
                        var rowId = model.id
                        taskRow.remorseAction(qsTr("Deleting task"), function() {
                            tasksPage.deleteTask(rowId)
                        })
                    }
                }
            }
        }

        ViewPlaceholder {
            enabled: tasksModel.count === 0
            text: qsTr("No tasks yet")
            hintText: qsTr("Pull down and tap 'New task' to create one")
        }

        VerticalScrollDecorator {}
    }
}
