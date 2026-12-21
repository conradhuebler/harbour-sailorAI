// Copyright (C) 2025 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// The Assistant tab: one conversation per day with the personal assistant ("Today" on top,
// earlier days below). Only these conversations get the folder, calendar, mail and
// chat-history tools. Root is an Item because it lives inside the tab host's SlideshowView.
// Claude Generated.

import QtQuick 2.0
import Sailfish.Silica 1.0
import Nemo.Configuration 1.0
import "../js/DebugLogger.js" as DebugLogger
import "../js/LLMApi.js" as LLMApi
import "../js/TaskRunner.js" as TaskRunner

Item {
    id: assistantTab
    anchors.fill: parent

    // Back-reference to the host Page, set by the host's Loader.onLoaded
    property var hostPage: null

    function isoDay(date) {
        return Qt.formatDate(date, "yyyy-MM-dd")
    }

    function dayTitle(date) {
        return qsTr("Assistant") + " " + Qt.formatDate(date, "ddd dd.MM.yyyy")
    }

    function reload() {
        daysModel.clear()
        var today = isoDay(new Date())
        var days = app.database.loadAssistantDays()
        todayCount = 0
        for (var i = 0; i < days.length; i++) {
            if (days[i].day === today) { // shown as "Today" on top
                todayCount = days[i].message_count
                continue
            }
            daysModel.append({ id: days[i].id, name: days[i].name, day: days[i].day,
                               count: days[i].message_count })
        }
        DebugLogger.logInfo("AssistantTab", "Loaded " + daysModel.count + " earlier days, today " + todayCount + " messages")
    }

    property int todayCount: 0
    property bool hasBriefing: false

    ConfigurationValue { id: lastAliasConfig; key: "/SailorAI/last_selected_alias"; defaultValue: "" }
    ConfigurationValue { id: lastModelConfig; key: "/SailorAI/last_selected_model"; defaultValue: "" }

    function checkBriefing() {
        var tasks = app.database.loadTasks()
        hasBriefing = false
        tasksModel.clear()
        for (var i = 0; i < tasks.length; i++) {
            if (tasks[i].assistant !== 1) continue
            hasBriefing = true
            tasksModel.append(tasks[i])
        }
    }

    function runTask(task) {
        if (LLMApi.getProviderAliases().indexOf(task.provider_alias) === -1) {
            pageStack.push(Qt.resolvedUrl("../dialogs/InfoDialog.qml"), {
                "title": qsTr("Provider unavailable"),
                "message": qsTr("This task's provider is no longer configured. Edit the task and pick a model.")
            })
            return
        }
        TaskRunner.runTask(pageStack, app.database, task, false)
    }

    // Same tap behaviour as the Tasks tab (UX_REVIEW F11): a tap opens the task's page, the
    // play button runs it. Claude Generated
    function openTask(task) {
        pageStack.push(Qt.resolvedUrl("TaskRunsPage.qml"), {
            "taskId": task.id,
            "labelHost": hostPage
        })
    }

    // Earlier days and assistant tasks can be deleted like chats and tasks elsewhere
    // (UX_REVIEW F11). Uses the existing database functions. Claude Generated
    function deleteDay(conversationId) {
        if (app.database.deleteConversation(conversationId)) {
            DebugLogger.logInfo("AssistantTab", "Deleted assistant day: " + conversationId)
        } else {
            DebugLogger.logError("AssistantTab", "Failed to delete assistant day: " + conversationId)
        }
        reload()
    }

    function deleteTask(taskId) {
        app.database.deleteTask(taskId)
        DebugLogger.logInfo("AssistantTab", "Deleted assistant task: " + taskId)
        checkBriefing()
    }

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
            "taskDest": task.dest || "day"
        })
        var rowId = task.id
        dlg.accepted.connect(function() {
            app.database.updateTask(rowId, dlg.taskName.trim(), dlg.taskPrompt.trim(), dlg.taskAliasId, dlg.taskModel,
                                    dlg.taskWebSearch, dlg.taskAutoWebFetch, dlg.taskAssistant, dlg.taskSchedule, dlg.taskDest)
            assistantTab.checkBriefing()
        })
    }

    // The default instruction of the morning briefing (sent to the model, so kept in English)
    readonly property string briefingPrompt:
        "Prepare my morning briefing. 1) Calendar: my events today and tomorrow, with times. "
        + "2) Mail: the newest mails since yesterday evening (use mail_list, with unread_only where useful, and mail_search if needed); "
        + "group them by importance, name sender and subject and say in one sentence what each is about and whether I need to reply or act. "
        + "3) Point out requests for appointments or answers that are still open. Keep it short, use bullet points, and do not take any action."

    function setupBriefing() {
        var dlg = pageStack.push(Qt.resolvedUrl("TaskEditPage.qml"), {
            "taskName": qsTr("Morning briefing"),
            "taskPrompt": briefingPrompt,
            "taskAliasId": lastAliasConfig.value,
            "taskModel": lastModelConfig.value,
            "taskAssistant": true,
            "taskSchedule": "07:30"
        })
        dlg.accepted.connect(function() {
            app.database.createTask(dlg.taskName.trim(), dlg.taskPrompt.trim(), dlg.taskAliasId, dlg.taskModel,
                                    dlg.taskWebSearch, dlg.taskAutoWebFetch, dlg.taskAssistant, dlg.taskSchedule, dlg.taskDest)
            assistantTab.checkBriefing()
        })
    }

    function openDay(day, title) {
        var id = app.database.findOrCreateAssistantDay(day, title)
        if (id <= 0) return
        pageStack.push(Qt.resolvedUrl("ChatPage.qml"), {
            "conversationId": id,
            "conversationName": title,
            "assistantMode": true
        })
    }

    Component.onCompleted: { reload(); checkBriefing() }

    // Refresh when the host page comes back to the front (after a chat)
    Connections {
        target: assistantTab.hostPage
        onStatusChanged: if (assistantTab.hostPage && assistantTab.hostPage.status === PageStatus.Active) { assistantTab.reload(); assistantTab.checkBriefing() }
    }

    ListModel { id: daysModel }
    ListModel { id: tasksModel }

    // Read by the host to move its tab strip with this list (UX_REVIEW F1). Claude Generated
    property alias flickable: listView

    SilicaListView {
        id: listView
        anchors.fill: parent
        model: daysModel

        PullDownMenu {
            MenuItem {
                text: qsTr("Settings")
                onClicked: pageStack.push(Qt.resolvedUrl("SettingsPage.qml"))
            }
            MenuItem {
                text: qsTr("About")
                onClicked: pageStack.push(Qt.resolvedUrl("AboutPage.qml"))
            }
        }

        header: Column {
            width: listView.width

            // Room for the host's tab strip, which replaces the PageHeader (UX_REVIEW F1). Claude Generated
            Item { width: 1; height: assistantTab.hostPage ? assistantTab.hostPage.tabBarHeight : Theme.itemSizeLarge }

            BackgroundItem {
                width: parent.width
                height: Theme.itemSizeLarge
                onClicked: assistantTab.openDay(assistantTab.isoDay(new Date()), assistantTab.dayTitle(new Date()))

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin

                    Label {
                        width: parent.width
                        color: Theme.highlightColor
                        text: qsTr("Today") + " · " + Qt.formatDate(new Date(), "ddd dd.MM.")
                    }
                    Label {
                        width: parent.width
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: Theme.secondaryColor
                        text: assistantTab.todayCount > 0
                              ? qsTr("%n message(s)", "", assistantTab.todayCount)
                              : qsTr("Start today's conversation")
                    }
                }
            }

            BackgroundItem {
                visible: !assistantTab.hasBriefing
                width: parent.width
                height: visible ? Theme.itemSizeLarge : 0
                onClicked: assistantTab.setupBriefing()

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin

                    Label {
                        width: parent.width
                        text: qsTr("Set up the morning briefing")
                    }
                    Label {
                        width: parent.width
                        wrapMode: Text.WordWrap
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: Theme.secondaryColor
                        text: qsTr("A daily task that summarises your calendar and mail. It starts by itself while the app is running.")
                    }
                }
            }

            SectionHeader {
                visible: tasksModel.count > 0
                text: qsTr("Assistant tasks")
            }

            Repeater {
                model: tasksModel

                ListItem {
                    id: taskItem
                    width: listView.width
                    contentHeight: Theme.itemSizeMedium
                    onClicked: assistantTab.openTask(model)

                    property bool providerAvailable: LLMApi.getProviderAliases().indexOf(model.provider_alias) !== -1

                    menu: ContextMenu {
                        MenuItem {
                            text: qsTr("Run now")
                            onClicked: assistantTab.runTask(model)
                        }
                        MenuItem {
                            text: qsTr("Edit")
                            onClicked: assistantTab.editTask(model)
                        }
                        MenuItem {
                            text: qsTr("Delete")
                            onClicked: {
                                var rowId = model.id
                                taskItem.remorseAction(qsTr("Deleting task"), function() {
                                    assistantTab.deleteTask(rowId)
                                })
                            }
                        }
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: Theme.horizontalPageMargin
                        anchors.right: taskRunButton.left
                        anchors.rightMargin: Theme.paddingMedium

                        Label {
                            width: parent.width
                            truncationMode: TruncationMode.Fade
                            text: model.name
                        }
                        Label {
                            width: parent.width
                            truncationMode: TruncationMode.Fade
                            font.pixelSize: Theme.fontSizeExtraSmall
                            color: Theme.secondaryColor
                            text: (model.schedule ? qsTr("daily at %1").arg(model.schedule) : qsTr("manual"))
                                  + " · " + qsTr("%1 runs").arg(model.run_count)
                        }
                    }

                    // Run is the one-tap primary action, as in the Tasks tab. Claude Generated
                    IconButton {
                        id: taskRunButton
                        anchors.right: parent.right
                        anchors.rightMargin: Theme.horizontalPageMargin
                        anchors.verticalCenter: parent.verticalCenter
                        icon.source: "image://theme/icon-m-play"
                        enabled: taskItem.providerAvailable
                        opacity: enabled ? 1.0 : 0.4
                        onClicked: assistantTab.runTask(model)
                    }
                }
            }

            SectionHeader {
                visible: daysModel.count > 0
                text: qsTr("Earlier days")
            }
        }

        delegate: ListItem {
            id: dayItem
            width: listView.width
            contentHeight: Theme.itemSizeMedium
            onClicked: assistantTab.openDay(model.day, model.name)

            // Earlier days: export and delete like a chat (UX_REVIEW F11). Claude Generated
            menu: ContextMenu {
                MenuItem {
                    text: qsTr("Export")
                    onClicked: pageStack.push(Qt.resolvedUrl("../dialogs/ExportDialog.qml"), {
                        "conversationId": model.id,
                        "conversationName": model.name
                    })
                }
                MenuItem {
                    text: qsTr("Delete")
                    onClicked: {
                        var rowId = model.id
                        dayItem.remorseAction(qsTr("Deleting day"), function() {
                            assistantTab.deleteDay(rowId)
                        })
                    }
                }
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin

                Label {
                    width: parent.width
                    truncationMode: TruncationMode.Fade
                    text: model.name
                }
                Label {
                    width: parent.width
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    text: qsTr("%n message(s)", "", model.count)
                }
            }
        }

        VerticalScrollDecorator {}
    }
}
