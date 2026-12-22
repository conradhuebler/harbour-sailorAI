// Copyright (C) 2025 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// The To-dos tab: the user's to-do list, filled by hand and by the assistant
// (docs/ASSISTANT.md "To-dos"). Sections: Suggested (waiting for the user's tap: items an
// unattended run proposed, and items the assistant suggests are done), Open (due date first,
// within a day timed items by time, items without a date last), Done (collapsed, the latest 30). Root is an Item, not a Page,
// because it lives inside the tab host's SlideshowView. Claude Generated.

import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/DebugLogger.js" as DebugLogger

Item {
    id: todoTab
    anchors.fill: parent

    // Back-reference to the host Page, set by the host's Loader.onLoaded
    property var hostPage: null

    property bool showDone: false
    property int doneCount: 0
    property int openCount: 0
    property string todayIso: ""
    readonly property int doneLimit: 30

    function isoDay(date) {
        return Qt.formatDate(date, "yyyy-MM-dd")
    }

    function _append(rows, section, skipDonePending) {
        for (var i = 0; i < rows.length; i++) {
            if (skipDonePending && rows[i].done_proposed === 1) continue
            var r = rows[i]
            r.section = section
            todoModel.append(r)
        }
    }

    function reload() {
        todayIso = isoDay(new Date())
        todoModel.clear()
        var db = app.database
        _append(db.loadTodos("proposed", -1), "suggested", false)
        _append(db.loadTodos("suggestedDone", -1), "suggested", false)
        // Items with a pending "done" suggestion are listed once, under Suggested
        _append(db.loadTodos("open", -1), "open", true)
        var counts = db.todoCounts(todayIso)
        doneCount = counts.done
        openCount = counts.open
        if (showDone) _append(db.loadTodos("done", doneLimit), "done", false)
        DebugLogger.logInfo("TodoTab", "Loaded " + todoModel.count + " to-do rows (" + counts.open + " open, "
                            + counts.suggested + " suggested, " + counts.done + " done)")
    }

    function sectionTitle(key) {
        if (key === "suggested") return qsTr("Suggested")
        if (key === "open") return qsTr("Open")
        if (key === "done") return qsTr("Done")
        return key
    }

    function _date(iso) {
        var m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(iso || "")
        return m ? new Date(parseInt(m[1], 10), parseInt(m[2], 10) - 1, parseInt(m[3], 10)) : null
    }

    function formatDue(iso) {
        var d = _date(iso)
        if (!d) return iso
        if (iso === todayIso) return qsTr("today")
        var tomorrow = new Date()
        tomorrow.setDate(tomorrow.getDate() + 1)
        if (iso === isoDay(tomorrow)) return qsTr("tomorrow")
        return Qt.formatDate(d, "ddd dd.MM.yyyy")
    }

    // "<date>, HH:MM" with a due time, else the date alone. Claude Generated
    function formatDueWithTime(iso, time) {
        return time ? qsTr("%1, %2").arg(formatDue(iso)).arg(time) : formatDue(iso)
    }

    // The secondary line of a row: due date, done date, source. Claude Generated
    function metaText(item) {
        var parts = []
        if (item.status === "done") {
            parts.push(item.done_at ? qsTr("Done %1").arg(Qt.formatDate(new Date(item.done_at), "dd.MM.yyyy")) : qsTr("Done"))
            if (item.done_by === "assistant") parts.push(qsTr("suggested by the assistant"))
        } else if (item.due) {
            var when = formatDueWithTime(item.due, item.due_time)
            parts.push(item.due < todayIso ? qsTr("Overdue: %1").arg(when) : qsTr("Due %1").arg(when))
        }
        if (item.source) parts.push(qsTr("Source: %1").arg(item.source))
        return parts.join(" · ")
    }

    function createTodo() {
        var dlg = pageStack.push(Qt.resolvedUrl("../dialogs/TodoEditDialog.qml"), { "isNew": true })
        dlg.accepted.connect(function() {
            app.database.createTodo(dlg.todoTitle, dlg.todoNotes, dlg.todoDue, "user", "open", "", dlg.todoDueTime)
            todoTab.reload()
        })
    }

    function editTodo(item) {
        var rowId = item.id
        var dlg = pageStack.push(Qt.resolvedUrl("../dialogs/TodoEditDialog.qml"), {
            "isNew": false,
            "todoTitle": item.title,
            "todoNotes": item.notes,
            "todoDue": item.due,
            "todoDueTime": item.due_time || "",
            "todoSource": item.source,
            "todoOrigin": item.origin
        })
        dlg.accepted.connect(function() {
            app.database.updateTodo(rowId, dlg.todoTitle, dlg.todoNotes, dlg.todoDue, dlg.todoDueTime)
            todoTab.reload()
        })
    }

    // Every user action on a row goes through here. The list is rebuilt by a zero-interval
    // timer, outside the handler of the delegate that the rebuild destroys (Qt 5.6 has no
    // Qt.callLater), and keeps its scroll position. Claude Generated
    // method: name of an app.database function taking (id[, arg]); "" only rebuilds the list.
    function act(method, id, arg) {
        if (method && !app.database[method](id, arg)) DebugLogger.logError("TodoTab", "To-do " + id + ": " + method + " had no effect")
        keepPosition = true
        reloadTimer.restart()
    }

    // Claude Generated: the four decisions on the assistant's suggestions go through the app
    // (acceptTodoSuggestion, dismissTodoSuggestion, acceptTodoDone, rejectTodoDone), the same
    // functions the action dashboard (ReviewPage) calls: one function per decision.
    function decide(appFunction, id) {
        app[appFunction](id)
        keepPosition = true
        reloadTimer.restart()
    }

    property bool keepPosition: false

    Timer {
        id: reloadTimer
        interval: 0
        repeat: false
        onTriggered: {
            var offset = listView.contentY - listView.originY
            todoTab.reload()
            if (todoTab.keepPosition) {
                todoTab.keepPosition = false
                listView.contentY = listView.originY + Math.max(0, Math.min(offset, listView.contentHeight - listView.height))
            }
        }
    }

    Component.onCompleted: reload()

    // Refresh when the host page comes back to the front (after a chat or the dialog)
    Connections {
        target: todoTab.hostPage
        onStatusChanged: if (todoTab.hostPage && todoTab.hostPage.status === PageStatus.Active) todoTab.reload()
    }

    ListModel { id: todoModel }

    // Read by the host to move its tab strip with this list (UX_REVIEW F1)
    property alias flickable: listView

    SilicaListView {
        id: listView
        anchors.fill: parent
        model: todoModel

        PullDownMenu {
            MenuItem {
                text: qsTr("Settings")
                onClicked: pageStack.push(Qt.resolvedUrl("SettingsPage.qml"))
            }
            MenuItem {
                text: qsTr("New to-do")
                onClicked: todoTab.createTodo()
            }
        }

        // Room for the host's tab strip, which replaces the PageHeader (UX_REVIEW F1)
        header: Item {
            width: listView.width
            height: todoTab.hostPage ? todoTab.hostPage.tabBarHeight : Theme.itemSizeLarge
        }

        section.property: "section"
        section.delegate: SectionHeader { text: todoTab.sectionTitle(section) }

        delegate: ListItem {
            id: row
            width: listView.width
            contentHeight: Math.max(Theme.itemSizeMedium, content.height + 2 * Theme.paddingMedium)

            readonly property bool isDone: model.status === "done"
            readonly property bool isProposed: model.status === "proposed"
            readonly property bool donePending: model.status === "open" && model.done_proposed === 1
            readonly property bool overdue: model.status !== "done" && model.due !== "" && model.due < todoTab.todayIso
            // Assistant items get a visible delete button (one action, with the remorse timer)
            readonly property bool quickDelete: model.origin === "assistant" && !isDone && !isProposed

            function remove() {
                var rowId = model.id
                row.remorseAction(qsTr("Deleting to-do"), function() { todoTab.act("deleteTodo", rowId) })
            }
            // Dismiss of a suggested item: as on the action dashboard. Claude Generated
            function dismissSuggestion() {
                var rowId = model.id
                row.remorseAction(qsTr("Dismissing suggestion"), function() { todoTab.decide("dismissTodoSuggestion", rowId) })
            }

            onClicked: todoTab.editTodo(model)

            menu: ContextMenu {
                MenuItem {
                    visible: row.isProposed
                    text: qsTr("Accept")
                    // delayedClick: after the menu has closed, since the row is rebuilt
                    onDelayedClick: todoTab.decide("acceptTodoSuggestion", model.id)
                }
                MenuItem {
                    visible: row.donePending
                    text: qsTr("Accept: mark done")
                    onDelayedClick: todoTab.decide("acceptTodoDone", model.id)
                }
                MenuItem {
                    visible: row.donePending
                    text: qsTr("Reject: keep open")
                    onDelayedClick: todoTab.decide("rejectTodoDone", model.id)
                }
                MenuItem {
                    text: qsTr("Edit")
                    onClicked: todoTab.editTodo(model)
                }
                MenuItem {
                    text: row.isProposed ? qsTr("Dismiss") : qsTr("Delete")
                    onClicked: row.isProposed ? row.dismissSuggestion() : row.remove()
                }
            }

            // Tick off / untick: a whole-height touch target left of the text. A suggested new
            // item cannot be ticked off before it is accepted. Claude Generated
            BackgroundItem {
                id: checkArea
                visible: !row.isProposed
                width: Theme.itemSizeSmall
                height: row.contentHeight
                anchors.left: parent.left
                anchors.leftMargin: Theme.horizontalPageMargin - Theme.paddingMedium
                onClicked: {
                    todoTab.act("setTodoDone", model.id, !row.isDone)
                }

                Rectangle {
                    anchors.centerIn: parent
                    width: Theme.iconSizeSmall
                    height: width
                    radius: width / 2
                    color: row.isDone ? Theme.highlightColor : "transparent"
                    border.width: Math.max(2, Math.round(Theme.paddingSmall / 2))
                    border.color: checkArea.highlighted || row.isDone ? Theme.highlightColor
                                  : row.overdue ? Theme.errorColor : Theme.primaryColor

                    Image {
                        anchors.centerIn: parent
                        visible: row.isDone
                        source: "image://theme/icon-s-accept?" + Theme.highlightDimmerColor
                    }
                }
            }

            Column {
                id: content
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: row.isProposed ? parent.left : checkArea.right
                anchors.leftMargin: row.isProposed ? Theme.horizontalPageMargin : Theme.paddingSmall
                anchors.right: row.quickDelete ? deleteButton.left : parent.right
                anchors.rightMargin: row.quickDelete ? 0 : Theme.horizontalPageMargin
                spacing: Theme.paddingSmall / 2

                Label {
                    width: parent.width
                    text: model.title
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                    font.strikeout: row.isDone
                    color: row.isDone ? Theme.secondaryColor
                                      : row.highlighted ? Theme.highlightColor : Theme.primaryColor
                }

                Flow {
                    width: parent.width
                    spacing: Theme.paddingSmall
                    visible: badge.visible || metaLabel.text !== ""

                    // Origin badge
                    Rectangle {
                        id: badge
                        visible: model.origin === "assistant"
                        width: badgeLabel.width + 2 * Theme.paddingSmall
                        height: badgeLabel.height
                        radius: Theme.paddingSmall
                        color: Theme.rgba(Theme.highlightBackgroundColor, 0.3)

                        Label {
                            id: badgeLabel
                            anchors.centerIn: parent
                            font.pixelSize: Theme.fontSizeTiny
                            color: Theme.highlightColor
                            text: qsTr("Assistant")
                        }
                    }

                    Label {
                        id: metaLabel
                        width: Math.min(implicitWidth, parent.width)
                        wrapMode: Text.Wrap
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: row.overdue ? Theme.errorColor : Theme.secondaryColor
                        text: todoTab.metaText(model)
                    }
                }

                // The assistant's suggestion, with the answer as visible buttons
                Label {
                    visible: row.isProposed || row.donePending
                    width: parent.width
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.highlightColor
                    text: row.isProposed ? qsTr("Suggested by the assistant") : qsTr("Assistant suggests: done")
                }

                Row {
                    visible: row.isProposed || row.donePending
                    spacing: Theme.paddingMedium

                    Button {
                        // capped: not half a landscape screen wide (CLAUDE.md "Orientation")
                        width: Math.min((content.width - Theme.paddingMedium) / 2, Theme.buttonWidthLarge)
                        text: qsTr("Accept")
                        onClicked: todoTab.decide(row.isProposed ? "acceptTodoSuggestion" : "acceptTodoDone", model.id)
                    }
                    Button {
                        // capped: not half a landscape screen wide (CLAUDE.md "Orientation")
                        width: Math.min((content.width - Theme.paddingMedium) / 2, Theme.buttonWidthLarge)
                        text: row.isProposed ? qsTr("Dismiss") : qsTr("Reject")
                        onClicked: {
                            if (row.isProposed) row.dismissSuggestion()
                            else todoTab.decide("rejectTodoDone", model.id)
                        }
                    }
                }
            }

            IconButton {
                id: deleteButton
                visible: row.quickDelete
                width: visible ? Theme.itemSizeSmall : 0
                anchors.right: parent.right
                anchors.rightMargin: Theme.horizontalPageMargin - Theme.paddingMedium
                anchors.verticalCenter: parent.verticalCenter
                icon.source: "image://theme/icon-m-delete"
                onClicked: row.remove()
            }
        }

        // Done items stay collapsed until asked for; then the latest doneLimit are listed
        footer: Column {
            width: listView.width

            BackgroundItem {
                visible: todoTab.doneCount > 0
                width: parent.width
                height: visible ? Theme.itemSizeSmall : 0
                onClicked: { todoTab.showDone = !todoTab.showDone; todoTab.act("", 0) }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    horizontalAlignment: Text.AlignHCenter
                    font.pixelSize: Theme.fontSizeSmall
                    color: parent.highlighted ? Theme.highlightColor : Theme.secondaryHighlightColor
                    text: todoTab.showDone ? qsTr("Hide done items") : qsTr("Show done items (%1)").arg(todoTab.doneCount)
                }
            }

            Label {
                visible: todoTab.showDone && todoTab.doneCount > todoTab.doneLimit
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WordWrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: qsTr("Only the latest %1 are shown.").arg(todoTab.doneLimit)
            }

            Item { width: 1; height: Theme.paddingLarge }
        }

        ViewPlaceholder {
            enabled: todoModel.count === 0
            text: todoTab.doneCount > 0 ? qsTr("Nothing open") : qsTr("No to-dos yet")
            hintText: qsTr("Pull down to add one. The assistant can add to-dos too.")
        }

        VerticalScrollDecorator {}
    }
}
