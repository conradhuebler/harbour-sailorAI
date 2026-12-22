// Copyright (C) 2025 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// "To review": everything that waits for the user's confirmation, in one list with the row's
// own actions. The rows come from app.pendingActions() (harbour-sailorAI.qml), the same source
// as the cover's "%n action(s) required" and the Assistant tab's "%n to review" row. Opened by
// the cover action Review and from the Assistant tab. A new kind gets its section title in
// sectionTitle() and its buttons in the delegate. Claude Generated.

import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/DebugLogger.js" as DebugLogger
import "../js/LLMApi.js" as LLMApi
import "../js/TaskRunner.js" as TaskRunner
import "../components"

Page {
    id: page
    allowedOrientations: Orientation.All

    function reload() {
        reviewModel.clear()
        var rows = app.pendingActions()
        for (var i = 0; i < rows.length; i++)
            reviewModel.append({ kind: rows[i].kind, rowId: rows[i].id, title: rows[i].title || "",
                                 detail: rows[i].detail || "", due: rows[i].due || "" })
        DebugLogger.logInfo("ReviewPage", "Loaded " + reviewModel.count + " rows to review")
    }

    function sectionTitle(kind) {
        if (kind === "todo-proposed") return qsTr("Suggested to-dos")
        if (kind === "todo-done") return qsTr("Suggested as done")
        if (kind === "task-due") return qsTr("Due assistant tasks")
        if (kind === "proposal-event") return qsTr("Event proposals")
        return kind
    }

    // due: 'YYYY-MM-DD[ HH:MM]' of a suggested to-do, shown before its source. Claude Generated
    function detailText(kind, detail, due) {
        if (kind === "todo-proposed") {
            var parts = []
            if (due) parts.push(qsTr("Due %1").arg(due))
            if (detail !== "") parts.push(qsTr("Source: %1").arg(detail))
            return parts.join(" · ")
        }
        if (detail === "") return ""
        if (kind === "todo-done") return qsTr("Due %1").arg(detail)
        if (kind === "task-due") return qsTr("daily at %1").arg(detail)
        return detail
    }

    // To-do actions: the same SimpleDatabase accessors as the rows of the To-dos tab. The list
    // is rebuilt by a zero-interval timer, outside the handler of the delegate that the rebuild
    // destroys (Qt 5.6 has no Qt.callLater).
    function todoAction(method, id) {
        if (!app.database[method](id)) DebugLogger.logError("ReviewPage", "To-do " + id + ": " + method + " had no effect")
        else DebugLogger.logInfo("ReviewPage", "To-do " + id + ": " + method)
        reloadTimer.restart()
    }

    // Due task, "Run now": as the play button on the Tasks page (counts as today's scheduled
    // run, so the scheduler does not start it again).
    function runTask(taskId) {
        var tasks = app.database.loadTasks()
        var task = null
        for (var i = 0; i < tasks.length; i++) if (tasks[i].id === taskId) task = tasks[i]
        if (!task) { reloadTimer.restart(); return }
        if (LLMApi.getProviderAliases().indexOf(task.provider_alias) === -1) {
            pageStack.push(Qt.resolvedUrl("../dialogs/InfoDialog.qml"), {
                "title": qsTr("Provider unavailable"),
                "message": qsTr("This task's provider is no longer configured. Edit the task and pick a model.")
            })
            return
        }
        app.database.markTaskAutoRun(task.id, Qt.formatDate(new Date(), "yyyy-MM-dd"))
        app.dueTaskIds = app.dueTaskIds.filter(function(id) { return id !== task.id })
        DebugLogger.logInfo("ReviewPage", "Due task '" + task.name + "' run from the review page")
        TaskRunner.runTask(app, app.database, task, false)
    }

    Timer {
        id: reloadTimer
        interval: 0
        repeat: false
        onTriggered: page.reload()
    }

    onStatusChanged: if (status === PageStatus.Activating) reload()

    // The scheduler can add or clear due tasks while the page is open
    Connections {
        target: app
        onDueTaskIdsChanged: if (page.status === PageStatus.Active) reloadTimer.restart()
    }

    // A proposal card was decided (here or in a chat) or a new one arrived. Claude Generated
    Connections {
        target: app.database
        onProposalDataChanged: if (page.status === PageStatus.Active) reloadTimer.restart()
    }

    ListModel { id: reviewModel }

    SilicaListView {
        id: listView
        anchors.fill: parent
        model: reviewModel

        header: PageHeader { title: qsTr("To review") }

        section.property: "kind"
        section.delegate: SectionHeader { text: page.sectionTitle(section) }

        delegate: ListItem {
            id: row
            width: listView.width
            contentHeight: (isProposal ? proposalView.height : content.height) + 2 * Theme.paddingMedium

            readonly property bool isTask: model.kind === "task-due"
            // Event proposals use the chat's card with its own buttons. Claude Generated
            readonly property bool isProposal: model.kind === "proposal-event"

            ProposalView {
                id: proposalView
                visible: row.isProposal
                // width rule of CLAUDE.md "Orientation": cards and buttons stay readable in landscape
                width: Math.min(parent.width - 2 * Theme.horizontalPageMargin, app.contentMaxWidth)
                anchors.centerIn: parent
                proposal: row.isProposal ? app.database.getProposal(model.rowId) : null
            }

            Column {
                id: content
                visible: !row.isProposal
                // width rule of CLAUDE.md "Orientation": cards and buttons stay readable in landscape
                width: Math.min(parent.width - 2 * Theme.horizontalPageMargin, app.contentMaxWidth)
                anchors.centerIn: parent
                spacing: Theme.paddingSmall

                Label {
                    width: parent.width
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                    text: model.title
                }
                Label {
                    visible: text !== ""
                    width: parent.width
                    truncationMode: TruncationMode.Fade
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    text: page.detailText(model.kind, model.detail, model.due)
                }
                Row {
                    spacing: Theme.paddingMedium

                    Button {
                        width: (content.width - Theme.paddingMedium) / 2
                        text: row.isTask ? qsTr("Run now") : qsTr("Accept")
                        onClicked: {
                            if (model.kind === "todo-proposed") page.todoAction("acceptProposedTodo", model.rowId)
                            else if (model.kind === "todo-done") page.todoAction("acceptTodoDoneProposal", model.rowId)
                            else if (row.isTask) page.runTask(model.rowId)
                        }
                    }
                    Button {
                        width: (content.width - Theme.paddingMedium) / 2
                        text: model.kind === "todo-proposed" ? qsTr("Dismiss")
                              : model.kind === "todo-done" ? qsTr("Reject") : qsTr("Later")
                        onClicked: {
                            if (model.kind === "todo-proposed") {
                                var rowId = model.rowId
                                row.remorseAction(qsTr("Deleting to-do"), function() { page.todoAction("deleteTodo", rowId) })
                            } else if (model.kind === "todo-done") {
                                page.todoAction("rejectTodoDoneProposal", model.rowId)
                            } else {
                                // Later: the task stays due (row, cover count, "Due now" on the
                                // Tasks page and the Assistant tab's Tasks row stay); the scheduler starts it once the
                                // Assistant tab or today's assistant chat is in front.
                                DebugLogger.logInfo("ReviewPage", "Due task " + model.rowId + " left for later")
                                pageStack.pop()
                            }
                        }
                    }
                }
            }
        }

        ViewPlaceholder {
            enabled: reviewModel.count === 0
            text: qsTr("Nothing to review")
            hintText: qsTr("Suggestions and proposals of the assistant and due tasks appear here.")
        }

        VerticalScrollDecorator {}
    }
}
