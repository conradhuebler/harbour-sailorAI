// Copyright (C) 2025 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// The Assistant tab: one conversation per day with the personal assistant ("Today" on top,
// earlier days below). Only these conversations get the folder, calendar, mail and
// chat-history tools. Root is an Item because it lives inside the tab host's SlideshowView.
// Claude Generated.

import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import Nemo.Configuration 1.0
import "../js/DebugLogger.js" as DebugLogger
import "../js/LLMApi.js" as LLMApi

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
        // Open to-dos for the Sources row. Claude Generated
        openTodoCount = app.database.todoCounts(today).open
        reviewCount = app.pendingActions().length
        DebugLogger.logInfo("AssistantTab", "Loaded " + daysModel.count + " earlier days, today " + todayCount + " messages")
    }

    property int todayCount: 0
    property int openTodoCount: 0
    // Rows of the "To review" page (app.pendingActions()), for the row on top. Claude Generated
    property int reviewCount: 0
    property bool hasBriefing: false
    // Assistant tasks for the "Tasks (N)" row: their ids (due count) and "name HH:MM" of the
    // scheduled ones. The list itself is on the Tasks page. Claude Generated
    property var assistantTaskIds: []
    property string scheduledSummary: ""

    ConfigurationValue { id: lastAliasConfig; key: "/SailorAI/last_selected_alias"; defaultValue: "" }
    ConfigurationValue { id: lastModelConfig; key: "/SailorAI/last_selected_model"; defaultValue: "" }

    // What the assistant may read, for the Sources row (UX_REVIEW F6, section 4). Same keys
    // and defaults as AssistantSettingsPage / ChatPage; ConfigurationValue follows dconf, so
    // the row changes as soon as a switch in the settings page does. Claude Generated
    ConfigurationValue { id: calendarConfig; key: "/SailorAI/assistant_calendar_enabled"; defaultValue: false }
    ConfigurationValue { id: calendarWriteConfig; key: "/SailorAI/assistant_calendar_write"; defaultValue: false }
    ConfigurationValue { id: calendarNotebookConfig; key: "/SailorAI/assistant_calendar_write_notebook"; defaultValue: "" }
    ConfigurationValue { id: calendarNotebookNameConfig; key: "/SailorAI/assistant_calendar_write_notebook_name"; defaultValue: "" }
    ConfigurationValue { id: calendarModifyConfig; key: "/SailorAI/assistant_calendar_modify"; defaultValue: false }
    ConfigurationValue { id: mailConfig; key: "/SailorAI/assistant_mail_enabled"; defaultValue: false }
    ConfigurationValue { id: chatsConfig; key: "/SailorAI/assistant_chats_enabled"; defaultValue: false }
    ConfigurationValue { id: foldersConfig; key: "/SailorAI/assistant_folders"; defaultValue: "" }
    ConfigurationValue { id: legacyEnabled; key: "/SailorAI/nextcloud_enabled"; defaultValue: false }
    ConfigurationValue { id: legacyServer; key: "/SailorAI/nextcloud_server"; defaultValue: "" }
    ConfigurationValue { id: legacyUser; key: "/SailorAI/nextcloud_user"; defaultValue: "" }
    ConfigurationValue { id: legacyPassword; key: "/SailorAI/nextcloud_app_password"; defaultValue: "" }
    ConfigurationValue { id: legacyRoot; key: "/SailorAI/nextcloud_root"; defaultValue: "" }
    ConfigurationValue { id: legacyWrite; key: "/SailorAI/nextcloud_write_allowed"; defaultValue: false }
    ConfigurationValue { id: memoryConfig; key: "/SailorAI/assistant_memory"; defaultValue: "" }
    ConfigurationValue { id: todosConfig; key: "/SailorAI/assistant_todos_enabled"; defaultValue: true }

    function isOn(v) { return v === true || v === "true" }

    // One line of state: which sources are on, folder and note counts, and whether the
    // assistant may write anywhere. Folders are counted as ChatPage uses them (enabled and
    // complete). Claude Generated
    function sourcesSummary() {
        var folders = LLMApi.usableFolders(LLMApi.parseAssistantFolders(foldersConfig.value, {
            enabled: isOn(legacyEnabled.value), server: legacyServer.value, user: legacyUser.value,
            password: legacyPassword.value, root: legacyRoot.value, writeAllowed: isOn(legacyWrite.value)
        }))
        var notes = LLMApi.parseMemory(memoryConfig.value).length
        var calendar = isOn(calendarConfig.value)
        var on = []
        var off = []
        if (calendar) on.push(qsTr("Calendar")); else off.push(qsTr("Calendar"))
        if (isOn(mailConfig.value)) on.push(qsTr("Mail")); else off.push(qsTr("Mail"))
        if (folders.length > 0) on.push(qsTr("%n folder(s)", "", folders.length)); else off.push(qsTr("Folders"))
        if (isOn(chatsConfig.value)) on.push(qsTr("Chat history")); else off.push(qsTr("Chat history"))
        // The to-do list is on by default, so it does not count for the first-run hint. Claude Generated
        if (on.length === 0 && notes === 0)
            return qsTr("Nothing switched on yet. Tap to choose what the assistant may read.")
        if (isOn(todosConfig.value)) on.push(qsTr("To-dos (%n open)", "", openTodoCount)); else off.push(qsTr("To-dos"))
        // Calendar writing: into which calendar (cached name; the chat checks the live list). Claude Generated
        var calWrite = ""
        if (calendar && isOn(calendarWriteConfig.value)) {
            calWrite = String(calendarNotebookConfig.value || "")
                    ? qsTr("new events into “%1”").arg(String(calendarNotebookNameConfig.value || "") || qsTr("(unnamed calendar)"))
                    : qsTr("new events: no calendar chosen")
        }
        var writes = false
        for (var i = 0; i < folders.length && !writes; i++)
            if (folders[i].type === "nextcloud" && folders[i].writeAllowed === true) writes = true
        var parts = on.slice()
        if (notes > 0) parts.push(qsTr("%n note(s)", "", notes))
        if (off.length > 0) parts.push(qsTr("off: %1").arg(off.join(", ")))
        if (calWrite) parts.push(calWrite)
        if (calendar && isOn(calendarModifyConfig.value)) parts.push(qsTr("may change or delete events"))   // Claude Generated
        if (writes) parts.push(qsTr("may write files"))
        return parts.join(" · ")
    }

    // Pulley "New assistant task": the task editor with the assistant switch on and the last
    // used model, as in setupBriefing() but empty. Claude Generated
    function createAssistantTask() {
        var dlg = pageStack.push(Qt.resolvedUrl("TaskEditPage.qml"), {
            "taskAliasId": lastAliasConfig.value,
            "taskModel": lastModelConfig.value,
            "taskAssistant": true
        })
        dlg.accepted.connect(function() {
            app.database.createTask(dlg.taskName.trim(), dlg.taskPrompt.trim(), dlg.taskAliasId, dlg.taskModel,
                                    dlg.taskWebSearch, dlg.taskAutoWebFetch, dlg.taskAssistant, dlg.taskSchedule, dlg.taskDest,
                                    dlg.taskBackground)
            assistantTab.checkBriefing()
        })
    }

    function checkBriefing() {
        var tasks = app.database.loadTasks()
        var ids = []
        var scheduled = []
        for (var i = 0; i < tasks.length; i++) {
            if (tasks[i].assistant !== 1) continue
            ids.push(tasks[i].id)
            if (tasks[i].schedule) scheduled.push(tasks[i].name + " " + tasks[i].schedule)
        }
        assistantTaskIds = ids
        hasBriefing = ids.length > 0
        scheduledSummary = scheduled.join(", ")
    }

    // Due assistant tasks; reads app.dueTaskIds, so a binding follows the scheduler. Claude Generated
    function dueCount() {
        var n = 0
        for (var i = 0; i < assistantTaskIds.length; i++)
            if (app.dueTaskIds.indexOf(assistantTaskIds[i]) !== -1) n++
        return n
    }

    // Earlier days can be deleted like chats elsewhere (UX_REVIEW F11). Uses the existing
    // database functions. Claude Generated
    function deleteDay(conversationId) {
        app.cancelChat(conversationId)   // an answer still running there stops first (keep generating)
        if (app.database.deleteConversation(conversationId)) {
            DebugLogger.logInfo("AssistantTab", "Deleted assistant day: " + conversationId)
        } else {
            DebugLogger.logError("AssistantTab", "Failed to delete assistant day: " + conversationId)
        }
        reload()
    }

    // The default instruction of the morning briefing (sent to the model, so kept in English)
    readonly property string briefingPrompt:
        "Prepare my morning briefing. 1) Calendar: my events today and tomorrow, with times. "
        + "2) Mail: the newest mails since yesterday evening (use mail_list, with unread_only where useful, and mail_search if needed); "
        + "group them by importance, name sender and subject and say in one sentence what each is about and whether I need to reply or act. "
        + "3) Point out requests for appointments or answers that are still open. "
        // Claude Generated: to-dos (only new briefing tasks; existing ones keep their text)
        + "4) To-dos: name my overdue open to-dos and those due today (use todo_list). "
        + "Keep it short, use bullet points, and do not take any action."

    function setupBriefing() {
        var dlg = pageStack.push(Qt.resolvedUrl("TaskEditPage.qml"), {
            "taskName": qsTr("Morning briefing"),
            "taskPrompt": briefingPrompt,
            "taskAliasId": lastAliasConfig.value,
            "taskModel": lastModelConfig.value,
            "taskAssistant": true,
            "taskSchedule": "07:30",
            // Decision "A" of Dec 22, 2026: the briefing starts by itself at its time. Claude Generated
            "taskBackground": true
        })
        dlg.accepted.connect(function() {
            app.database.createTask(dlg.taskName.trim(), dlg.taskPrompt.trim(), dlg.taskAliasId, dlg.taskModel,
                                    dlg.taskWebSearch, dlg.taskAutoWebFetch, dlg.taskAssistant, dlg.taskSchedule, dlg.taskDest,
                                    dlg.taskBackground)
            assistantTab.checkBriefing()
        })
    }

    function openDay(day, title) {
        var id = app.database.findOrCreateAssistantDay(day, title)
        if (id <= 0) return
        // app.openChat: keep generating; a day that is still answering is shown again. Claude Generated
        app.openChat({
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

    // The scheduler changes the due tasks while the tab is shown. Claude Generated
    Connections {
        target: app
        onDueTaskIdsChanged: assistantTab.reviewCount = app.pendingActions().length
    }
    // A proposal card was added or decided. Claude Generated
    Connections {
        target: app.database
        onProposalDataChanged: assistantTab.reviewCount = app.pendingActions().length
        // A to-do was suggested, accepted or dismissed (in a chat's run, the To-dos tab or the
        // dashboard); also keeps "To-dos (N open)" of the Sources row current. Claude Generated
        onTodoDataChanged: {
            assistantTab.reviewCount = app.pendingActions().length
            assistantTab.openTodoCount = app.database.todoCounts(Qt.formatDate(new Date(), "yyyy-MM-dd")).open
        }
    }

    ListModel { id: daysModel }

    // Read by the host to move its tab strip with this list (UX_REVIEW F1). Claude Generated
    property alias flickable: listView

    SilicaListView {
        id: listView
        anchors.fill: parent
        model: daysModel

        // Only this tab's entries; About moved into Settings (UX_REVIEW F7). Claude Generated
        PullDownMenu {
            MenuItem {
                text: qsTr("Settings")
                onClicked: pageStack.push(Qt.resolvedUrl("SettingsPage.qml"))
            }
            MenuItem {
                text: qsTr("Assistant settings")
                onClicked: pageStack.push(Qt.resolvedUrl("AssistantSettingsPage.qml"))
            }
            MenuItem {
                text: qsTr("Tasks")
                onClicked: if (assistantTab.hostPage) assistantTab.hostPage.openTasks()
            }
            // The action dashboard is also reachable with nothing waiting ("Done today"); the
            // row on top appears only while something waits. Claude Generated
            MenuItem {
                text: qsTr("To review")
                onClicked: if (assistantTab.hostPage) assistantTab.hostPage.openReview()
            }
            MenuItem {
                text: qsTr("New assistant task")
                onClicked: assistantTab.createAssistantTask()
            }
        }

        header: Column {
            width: listView.width

            // Room for the host's tab strip, which replaces the PageHeader (UX_REVIEW F1). Claude Generated
            Item { width: 1; height: assistantTab.hostPage ? assistantTab.hostPage.tabBarHeight : Theme.itemSizeLarge }

            // Everything that waits for the user's confirmation (ReviewPage). Claude Generated
            BackgroundItem {
                id: reviewRow
                visible: assistantTab.reviewCount > 0
                width: parent.width
                height: visible ? Theme.itemSizeSmall : 0
                onClicked: if (assistantTab.hostPage) assistantTab.hostPage.openReview()

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: Theme.horizontalPageMargin
                    anchors.right: reviewArrow.left
                    anchors.rightMargin: Theme.paddingMedium
                    truncationMode: TruncationMode.Fade
                    color: Theme.highlightColor
                    text: qsTr("%n to review", "", assistantTab.reviewCount)
                }
                Image {
                    id: reviewArrow
                    anchors.right: parent.right
                    anchors.rightMargin: Theme.horizontalPageMargin
                    anchors.verticalCenter: parent.verticalCenter
                    source: "image://theme/icon-m-right?" + Theme.highlightColor
                }
            }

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
                              : qsTr("Start today's chat")
                    }
                }
            }

            // Sources: everything the assistant may see, at a glance; tap opens its settings
            // (UX_REVIEW F6, section 4). Also the first-run guidance. Claude Generated
            BackgroundItem {
                id: sourcesRow
                width: parent.width
                height: Math.max(Theme.itemSizeMedium, sourcesColumn.height + 2 * Theme.paddingMedium)
                onClicked: pageStack.push(Qt.resolvedUrl("AssistantSettingsPage.qml"))

                Column {
                    id: sourcesColumn
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: Theme.horizontalPageMargin
                    anchors.right: sourcesArrow.left
                    anchors.rightMargin: Theme.paddingMedium

                    Label {
                        width: parent.width
                        truncationMode: TruncationMode.Fade
                        color: sourcesRow.highlighted ? Theme.highlightColor : Theme.primaryColor
                        text: qsTr("Sources")
                    }
                    Label {
                        width: parent.width
                        wrapMode: Text.WordWrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: Theme.secondaryColor
                        text: assistantTab.sourcesSummary()
                    }
                }
                Image {
                    id: sourcesArrow
                    anchors.right: parent.right
                    anchors.rightMargin: Theme.horizontalPageMargin
                    anchors.verticalCenter: parent.verticalCenter
                    source: "image://theme/icon-m-right?" + (sourcesRow.highlighted ? Theme.highlightColor : Theme.primaryColor)
                }
                // Hint "assistant_sources": a tap mark on this row while the hint line shows. Claude Generated
                Loader {
                    anchors.centerIn: parent
                    active: sourcesHint.showing
                    sourceComponent: TapInteractionHint { loops: 3 }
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

            // One row for the assistant tasks; the list, run history and editing are on the Tasks
            // page (no second list here). "Due now" stays visible in the second line. Claude Generated
            BackgroundItem {
                id: tasksRow
                visible: assistantTab.hasBriefing
                width: parent.width
                height: visible ? Math.max(Theme.itemSizeMedium, tasksColumn.height + 2 * Theme.paddingMedium) : 0
                onClicked: if (assistantTab.hostPage) assistantTab.hostPage.openTasks()

                readonly property int due: assistantTab.dueCount()

                Column {
                    id: tasksColumn
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: Theme.horizontalPageMargin
                    anchors.right: tasksArrow.left
                    anchors.rightMargin: Theme.paddingMedium

                    Label {
                        width: parent.width
                        truncationMode: TruncationMode.Fade
                        color: tasksRow.highlighted ? Theme.highlightColor : Theme.primaryColor
                        text: qsTr("Tasks (%1)").arg(assistantTab.assistantTaskIds.length)
                    }
                    Label {
                        width: parent.width
                        truncationMode: TruncationMode.Fade
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: tasksRow.due > 0 ? Theme.highlightColor : Theme.secondaryColor
                        text: tasksRow.due > 0
                              ? qsTr("%n due now", "", tasksRow.due)
                              : (assistantTab.scheduledSummary !== "" ? assistantTab.scheduledSummary : qsTr("no scheduled task"))
                    }
                }
                Image {
                    id: tasksArrow
                    anchors.right: parent.right
                    anchors.rightMargin: Theme.horizontalPageMargin
                    anchors.verticalCenter: parent.verticalCenter
                    source: "image://theme/icon-m-right?" + (tasksRow.highlighted ? Theme.highlightColor : Theme.primaryColor)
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

    // Hint "assistant_sources" (CLAUDE.md "Hints"): one line about the Sources row, which decides
    // what the assistant may read. Shown when this tab is in front. Claude Generated
    AppHint {
        id: sourcesHint
        anchors.fill: parent
        hintName: "assistant_sources"
        when: !!assistantTab.hostPage && assistantTab.hostPage.status === PageStatus.Active
              && assistantTab.hostPage.currentTab === assistantTab
        text: qsTr("Sources: what the assistant may read")
    }
}
