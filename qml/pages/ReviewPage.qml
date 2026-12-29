// Copyright (C) 2025 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// "To review", the action dashboard (docs/ASSISTANT.md "To review: the action dashboard"): the one
// place for everything that waits for the user's decision. The rows come from
// app.pendingActions() (harbour-sailorAI.qml), the same source as the cover's "%n action(s)
// required" and the Assistant tab's "%n to review" row; below them "Done today" (the last
// decisions of today, read from the tables). Opened by the cover action Review and from the
// Assistant tab (row and pulley).
//
// Many rows start in a chat (a proposal card under an answer, a to-do suggested by a tool call)
// and can be decided there as well. So this page keeps NO state of its own:
//   - every button calls the app function of its kind (app.acceptProposal / editProposal /
//     dismissProposal through ProposalView, app.acceptTodoSuggestion / dismissTodoSuggestion /
//     acceptTodoDone / rejectTodoDone, app.runTaskNow), the same ones the chat card and the
//     To-dos tab call;
//   - the list follows the database signals (proposalDataChanged, todoDataChanged) and
//     app.dueTaskIds, and is read again whenever the page comes to the front;
//   - each row names the chat it came from; a tap on that line opens it (app.openConversation).
// A new kind gets its section title in sectionTitle() and its buttons in the delegate; the pure
// rules (order, counts, bulk ids, origin, "Done today") are in js/ReviewLogic.js. Claude Generated.

import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/DebugLogger.js" as DebugLogger
import "../js/ReviewLogic.js" as ReviewLogic
import "../components"

Page {
    id: page
    allowedOrientations: Orientation.All

    // { kind: rows } of the pending rows, for the section headers and the pulley. Claude Generated
    property var counts: ({})
    property int pendingCount: 0
    // Bumped on every reload: bindings that read the database per row (ProposalView) follow it
    property int revision: 0
    property var _pendingRows: []

    // Claude Generated: the pending rows and "Done today" as model rows (every role in every row)
    function buildRows() {
        var out = []
        var rows = app.pendingActions()
        _pendingRows = rows
        counts = ReviewLogic.sectionCounts(rows)
        pendingCount = rows.length
        for (var i = 0; i < rows.length; i++) {
            var r = rows[i]
            var o = ReviewLogic.originOf(r, r.conversationId > 0 ? app.database.conversationInfo(r.conversationId) : null)
            out.push({ key: r.kind + ":" + r.id, kind: r.kind, rowId: r.id, title: r.title || "",
                       detail: r.detail || "", due: r.due || "", when: r.when || 0,
                       conversationId: o.conversationId, messageId: o.messageId,
                       originType: o.type, originName: o.name, outcome: "", proposalKind: "", source: "" })
        }
        var since = ReviewLogic.dayStart(new Date())
        var done = ReviewLogic.doneToday(app.database.loadDecidedProposals(since, ReviewLogic.DONE_TODAY_LIMIT + 5),
                                         app.database.loadTodosDoneAcceptedSince(since, ReviewLogic.DONE_TODAY_LIMIT),
                                         since, ReviewLogic.DONE_TODAY_LIMIT)
        for (var j = 0; j < done.length; j++) {
            var d = done[j]
            var od = ReviewLogic.originOf({ kind: "done-today", conversationId: d.conversationId, messageId: d.messageId, fromAudit: d.fromAudit },
                                          d.conversationId > 0 ? app.database.conversationInfo(d.conversationId) : null)
            out.push({ key: "done-today:" + d.source + ":" + d.id, kind: "done-today", rowId: d.id, title: d.title,
                       detail: "", due: "", when: d.when || 0,
                       conversationId: od.conversationId, messageId: od.messageId,
                       originType: od.type, originName: od.name, outcome: d.outcome, proposalKind: d.proposalKind,
                       source: d.source })
        }
        return out
    }

    // Claude Generated: bring the model to `rows` without clearing it: rows that stay keep their
    // delegate (a running remorse timer, the scroll position), gone rows are removed, new ones
    // inserted at their place.
    function reload() {
        var rows = buildRows()
        var wanted = {}
        var i
        for (i = 0; i < rows.length; i++) wanted[rows[i].key] = true
        for (i = reviewModel.count - 1; i >= 0; i--)
            if (!wanted[reviewModel.get(i).key]) reviewModel.remove(i)
        for (i = 0; i < rows.length; i++) {
            if (i < reviewModel.count && reviewModel.get(i).key === rows[i].key) {
                reviewModel.set(i, rows[i])
                continue
            }
            var at = -1
            for (var k = i + 1; k < reviewModel.count; k++)
                if (reviewModel.get(k).key === rows[i].key) { at = k; break }
            if (at >= 0) {
                reviewModel.move(at, i, 1)
                reviewModel.set(i, rows[i])
            } else {
                reviewModel.insert(i, rows[i])
            }
        }
        revision++
        DebugLogger.logInfo("ReviewPage", "Loaded " + pendingCount + " rows to review, "
                            + (reviewModel.count - pendingCount) + " done today")
    }

    function sectionTitle(kind) {
        var n = counts[kind] || 0
        if (kind === "done-today") return qsTr("Done today")
        var name = kind
        if (kind === "todo-proposed") name = qsTr("Suggested to-dos")
        else if (kind === "todo-done") name = qsTr("Suggested as done")
        else if (kind === "task-due") name = qsTr("Due assistant tasks")
        else if (kind === "proposal-event") name = qsTr("Event proposals")
        else if (kind === "proposal-note") name = qsTr("Note proposals")
        else if (kind === "proposal-note-change") name = qsTr("Note changes")   // Claude Generated
        else if (kind === "proposal-mail") name = qsTr("Mail drafts")   // Claude Generated (Dec 23, 2026)
        return n > 0 ? name + " (" + n + ")" : name
    }

    // due: 'YYYY-MM-DD[ HH:MM]' of a suggested to-do, shown before its source. Claude Generated
    function detailText(kind, detail, due) {
        if (kind === "todo-proposed") {
            var parts = []
            if (due) parts.push(qsTr("Due %1").arg(due))
            if (detail !== "") parts.push(qsTr("Source: %1").arg(detail))
            return parts.join(" · ")
        }
        if (kind === "todo-done" && detail !== "") return qsTr("Due %1").arg(detail)
        return ""
    }

    // Claude Generated: "14:05" for today, else the short date and the time; "" when unknown
    function whenText(ms) {
        if (!(ms > 0)) return ""
        var d = new Date(ms)
        var time = Qt.formatTime(d, "hh:mm")
        if (ReviewLogic.dayStart(d) === ReviewLogic.dayStart(new Date())) return time
        return Qt.formatDate(d, Qt.DefaultLocaleShortDate) + " " + time
    }

    // Chat names as the Chats tab shows them ("Conversation 3" translated), when the tab host is
    // below this page. Claude Generated
    function chatName(name) {
        var host = pageStack.previousPage(page)
        return host && host.displayConversationName ? host.displayConversationName(name) : name
    }

    // Claude Generated: the origin line of a row: where it came from and when
    function originText(originType, originName, when, detail) {
        var text
        if (originType === "assistant") text = qsTr("From: %1").arg(originName)
        else if (originType === "task") text = qsTr("From task: %1").arg(originName)
        else if (originType === "chat") text = qsTr("From chat: %1").arg(chatName(originName))
        else if (originType === "schedule") text = detail !== "" ? qsTr("Scheduled task, daily at %1").arg(detail) : qsTr("Scheduled task")
        else if (originType === "audit") text = qsTr("From the note audit")   // Claude Generated
        else text = qsTr("No chat")
        var t = whenText(when)
        return t !== "" ? text + " · " + t : text
    }

    // Claude Generated: one line for a decision of today
    function doneText(source, proposalKind, outcome, title) {
        if (source === "todo") return qsTr("To-do marked done: %1").arg(title)
        if (outcome === "dismissed") return qsTr("Proposal dismissed: %1").arg(title)
        if (outcome === "unconfirmed") return qsTr("Sent, not confirmed: %1").arg(title)
        if (proposalKind === "note") return qsTr("Note saved: %1").arg(title)
        // Claude Generated (Dec 22, 2026)
        if (proposalKind === "note_update") return qsTr("Note changed: %1").arg(title)
        if (proposalKind === "note_remove") return qsTr("Note removed: %1").arg(title)
        if (proposalKind === "note_merge") return qsTr("Notes merged: %1").arg(title)
        if (proposalKind === "mail_draft") return qsTr("Draft saved: %1").arg(title)   // Claude Generated (Dec 23, 2026)
        if (proposalKind === "event_update") return qsTr("Event changed: %1").arg(title)
        if (proposalKind === "event_delete") return qsTr("Event deleted: %1").arg(title)
        return qsTr("Event added: %1").arg(title)
    }

    // Claude Generated: tap on a row's origin. app.openConversation goes through app.openChat, so
    // a page that is still answering in that chat is shown again, never a second one.
    function openOrigin(conversationId, messageId) {
        if (!(conversationId > 0)) return
        if (!app.openConversation(conversationId, messageId)) reloadTimer.restart()
    }

    // Claude Generated: a to-do decision of a row: the app function of that decision (shared with
    // the To-dos tab). The database signal reloads the list; the timer also covers a tap on a row
    // that was decided elsewhere a moment ago (no change, no signal).
    function decide(appFunction, id) {
        app[appFunction](id)
        reloadTimer.restart()
    }

    // Due task, "Run now": app.runTaskNow, as the play button on the Tasks page (counts as today's
    // scheduled run, so the scheduler does not start it again).
    function runTask(taskId) {
        var tasks = app.database.loadTasks()
        var task = null
        for (var i = 0; i < tasks.length; i++) if (tasks[i].id === taskId) task = tasks[i]
        if (!task) { reloadTimer.restart(); return }
        app.runTaskNow(task)
    }

    // Claude Generated: "Dismiss all" of one kind, after the remorse countdown. Only for kinds
    // where dismissing drops a suggestion and writes nothing outside the app
    // (ReviewLogic.BULK_DISMISS_KINDS); the ids are those shown at the tap. Never a bulk accept.
    function dismissAll(kind) {
        var ids = ReviewLogic.bulkDismissIds(_pendingRows, kind)
        if (ids.length === 0) return
        var text = kind === "proposal-event" ? qsTr("Dismissing %n event proposal(s)", "", ids.length)
                 : kind === "proposal-note" ? qsTr("Dismissing %n note proposal(s)", "", ids.length)
                 : kind === "proposal-note-change" ? qsTr("Dismissing %n note change(s)", "", ids.length)
                 : kind === "proposal-mail" ? qsTr("Dismissing %n mail draft(s)", "", ids.length)
                                             : qsTr("Dismissing %n suggested to-do(s)", "", ids.length)
        bulkRemorse.execute(text, function() {
            if (kind === "proposal-event" || kind === "proposal-note" || kind === "proposal-note-change" || kind === "proposal-mail") app.dismissProposals(ids)
            else app.dismissTodoSuggestions(ids)
            reloadTimer.restart()
        })
    }

    RemorsePopup { id: bulkRemorse }

    // The list is brought up to date by a zero-interval timer, outside the handler of a delegate
    // that the update may remove (Qt 5.6 has no Qt.callLater).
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

    // A proposal or a to-do was added or decided: here, in a chat, in the To-dos tab or by a
    // background run. Under a chat opened from here the page is not active; it then reloads when
    // it comes back to the front (onStatusChanged). Claude Generated
    Connections {
        target: app.database
        onProposalDataChanged: if (page.status === PageStatus.Active) reloadTimer.restart()
        onTodoDataChanged: if (page.status === PageStatus.Active) reloadTimer.restart()
    }

    ListModel { id: reviewModel }

    SilicaListView {
        id: listView
        anchors.fill: parent
        model: reviewModel

        // Bulk: only "Dismiss all", per kind, each with the remorse countdown. Claude Generated
        PullDownMenu {
            // no empty pulley when there is nothing to dismiss
            visible: (page.counts["proposal-event"] || 0) + (page.counts["proposal-note"] || 0)
                     + (page.counts["proposal-note-change"] || 0) + (page.counts["proposal-mail"] || 0)
                     + (page.counts["todo-proposed"] || 0) > 0
            enabled: visible
            MenuItem {
                visible: (page.counts["todo-proposed"] || 0) > 0
                text: qsTr("Dismiss all suggested to-dos")
                onClicked: page.dismissAll("todo-proposed")
            }
            MenuItem {
                visible: (page.counts["proposal-event"] || 0) > 0
                text: qsTr("Dismiss all event proposals")
                onClicked: page.dismissAll("proposal-event")
            }
            // Claude Generated
            MenuItem {
                visible: (page.counts["proposal-note"] || 0) > 0
                text: qsTr("Dismiss all note proposals")
                onClicked: page.dismissAll("proposal-note")
            }
            // Claude Generated (Dec 22, 2026)
            MenuItem {
                visible: (page.counts["proposal-note-change"] || 0) > 0
                text: qsTr("Dismiss all note changes")
                onClicked: page.dismissAll("proposal-note-change")
            }
            // Claude Generated (Dec 23, 2026): dismissing a draft writes nothing to the mail account
            MenuItem {
                visible: (page.counts["proposal-mail"] || 0) > 0
                text: qsTr("Dismiss all mail drafts")
                onClicked: page.dismissAll("proposal-mail")
            }
        }

        header: Column {
            width: listView.width
            PageHeader { title: qsTr("To review") }
            // Nothing pending, but decisions of today below: the placeholder would cover them
            Label {
                visible: page.pendingCount === 0 && reviewModel.count > 0
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                height: visible ? implicitHeight + Theme.paddingLarge : 0
                wrapMode: Text.Wrap
                color: Theme.highlightColor
                text: qsTr("Nothing waits for you")
            }
        }

        section.property: "kind"
        // page.revision: the counts change without the section changing
        section.delegate: SectionHeader { text: page.revision >= 0 ? page.sectionTitle(section) : "" }

        delegate: ListItem {
            id: row
            width: listView.width
            contentHeight: body.height + 2 * Theme.paddingMedium

            readonly property bool isTask: model.kind === "task-due"
            // Event and note proposals use the chat's card with its own buttons. Claude Generated
            readonly property bool isProposal: model.kind === "proposal-event" || model.kind === "proposal-note" || model.kind === "proposal-note-change"
                                               || model.kind === "proposal-mail"
            readonly property bool isDone: model.kind === "done-today"
            readonly property bool hasChat: model.conversationId > 0

            Column {
                id: body
                // width rule of CLAUDE.md "Orientation": cards and buttons stay readable in landscape
                width: Math.min(parent.width - 2 * Theme.horizontalPageMargin, app.contentMaxWidth)
                anchors.centerIn: parent
                spacing: Theme.paddingSmall

                ProposalView {
                    visible: row.isProposal
                    width: parent.width
                    // the same card and buttons as in the chat; read again on every reload
                    proposal: row.isProposal && page.revision >= 0 ? app.database.getProposal(model.rowId) : null
                }

                Label {
                    visible: !row.isProposal
                    width: parent.width
                    wrapMode: Text.Wrap
                    maximumLineCount: row.isDone ? 2 : 3
                    elide: Text.ElideRight
                    font.pixelSize: row.isDone ? Theme.fontSizeSmall : Theme.fontSizeMedium
                    color: row.isDone ? Theme.secondaryColor : Theme.primaryColor
                    text: row.isDone ? page.doneText(model.source, model.proposalKind, model.outcome, model.title) : model.title
                }
                Label {
                    visible: !row.isProposal && !row.isDone && text !== ""
                    width: parent.width
                    truncationMode: TruncationMode.Fade
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    text: page.detailText(model.kind, model.detail, model.due)
                }

                // Origin: the chat (or task run, or assistant day) the row came from, and when. A
                // tap opens that chat, at the message of the card when there is one. Claude Generated
                BackgroundItem {
                    id: originItem
                    width: parent.width
                    height: Math.max(originLabel.height + 2 * Theme.paddingSmall, row.hasChat ? Theme.itemSizeExtraSmall : 0)
                    enabled: row.hasChat
                    onClicked: page.openOrigin(model.conversationId, model.messageId)

                    Label {
                        id: originLabel
                        anchors.left: parent.left
                        anchors.right: originArrow.visible ? originArrow.left : parent.right
                        anchors.rightMargin: originArrow.visible ? Theme.paddingSmall : 0
                        anchors.verticalCenter: parent.verticalCenter
                        truncationMode: TruncationMode.Fade
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: !row.hasChat ? Theme.secondaryColor
                               : originItem.highlighted ? Theme.highlightColor : Theme.primaryColor
                        text: page.revision >= 0 ? page.originText(model.originType, model.originName, model.when, row.isTask ? model.detail : "") : ""
                    }
                    Image {
                        id: originArrow
                        visible: row.hasChat
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: Theme.iconSizeSmall
                        height: Theme.iconSizeSmall
                        source: "image://theme/icon-m-right?" + (originItem.highlighted ? Theme.highlightColor : Theme.primaryColor)
                    }
                }

                // Compact buttons, as on the proposal card (ProposalCard.qml)
                Row {
                    visible: !row.isProposal && !row.isDone
                    spacing: Theme.paddingSmall

                    Button {
                        width: (body.width - Theme.paddingSmall) / 2
                        height: Theme.itemSizeExtraSmall
                        text: row.isTask ? qsTr("Run now") : qsTr("Accept")
                        onClicked: {
                            if (model.kind === "todo-proposed") page.decide("acceptTodoSuggestion", model.rowId)
                            else if (model.kind === "todo-done") page.decide("acceptTodoDone", model.rowId)
                            else if (row.isTask) page.runTask(model.rowId)
                        }
                    }
                    Button {
                        width: (body.width - Theme.paddingSmall) / 2
                        height: Theme.itemSizeExtraSmall
                        text: model.kind === "todo-proposed" ? qsTr("Dismiss")
                              : model.kind === "todo-done" ? qsTr("Reject") : qsTr("Later")
                        onClicked: {
                            if (model.kind === "todo-proposed") {
                                var rowId = model.rowId
                                row.remorseAction(qsTr("Dismissing suggestion"), function() { page.decide("dismissTodoSuggestion", rowId) })
                            } else if (model.kind === "todo-done") {
                                page.decide("rejectTodoDone", model.rowId)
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
            text: qsTr("Nothing waits for you")
            hintText: qsTr("Suggestions and proposals of the assistant and due tasks appear here.")
        }

        VerticalScrollDecorator {}
    }
}
