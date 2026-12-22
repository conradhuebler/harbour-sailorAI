// Copyright (C) 2025 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Settings → Assistant → Notes: the notes the assistant keeps (a selection goes into its system
// prompt, js/MemorySelect.js). Read, edit, pin, delete and add by hand; the assistant itself can only propose notes
// (proposal cards in the chat and in "To review"; their Save appends through the same
// LLMApi.memoryAddNote as "Add note" here). Stored as JSON in /SailorAI/assistant_memory.
// "Audit notes" (Dec 22, 2026): asks the model for new-chat to review all notes (dialog with the
// cost first); the job runs in the app (app.noteAudit) and only creates proposals in "To review".
// Claude Generated.

import QtQuick 2.0
import Sailfish.Silica 1.0
import Nemo.Configuration 1.0
import "../js/LLMApi.js" as LLMApi
import "../js/DebugLogger.js" as DebugLogger

Page {
    id: page

    // Claude Generated: every page follows the device orientation (CLAUDE.md "Orientation")
    allowedOrientations: Orientation.All

    ConfigurationValue { id: memoryConfig; key: "/SailorAI/assistant_memory"; defaultValue: "" }
    // Characters of notes per request (Settings -> Assistant), for the header line. Claude Generated
    ConfigurationValue { id: memoryBudgetConfig; key: "/SailorAI/assistant_memory_budget"; defaultValue: 2000 }

    property var items: []

    // Rows by note id (not by position): pinned notes first (LLMApi.memoryDisplayOrder). Claude Generated
    function load() {
        items = LLMApi.parseMemory(memoryConfig.value)
        notesModel.clear()
        var shown = LLMApi.memoryDisplayOrder(items)
        for (var i = 0; i < shown.length; i++)
            notesModel.append({ noteId: shown[i].id, text: shown[i].text, added: shown[i].added || "", pinned: shown[i].pinned === true })
    }

    // The one writer (LLMApi.memorySerialize): the first save migrates old entries. Claude Generated
    function save() {
        memoryConfig.value = LLMApi.memorySerialize(items)
        load()
    }

    function findNote(id) {
        for (var i = 0; i < items.length; i++) if (items[i].id === id) return items[i]
        return null
    }

    // id: the note to edit, "" for a new one
    function edit(id) {
        var note = id ? findNote(id) : null
        var dlg = pageStack.push(Qt.resolvedUrl("../dialogs/MemoryEditDialog.qml"), {
                                     "note": note ? note.text : "",
                                     "showPinned": true,
                                     "pinned": note ? note.pinned === true : false,
                                     "maxChars": LLMApi.MEMORY_MAX_NOTE })
        dlg.accepted.connect(function() {
            var text = LLMApi.memoryNormalize(dlg.note)
            var res
            if (note) {
                res = LLMApi.memoryUpdateNote(items, id, text, dlg.pinned)
            } else {
                // the one append rule, shared with the note proposal cards (Proposals.js). Claude Generated
                res = LLMApi.memoryAddNote(items, text, Qt.formatDate(new Date(), "yyyy-MM-dd"))
                if (res.ok && dlg.pinned) res.items = LLMApi.memorySetPinned(res.items, res.items[res.items.length - 1].id, true)
            }
            if (!res.ok) {
                // Say why instead of dropping the note silently (docs/UX_REVIEW.md F10). Claude Generated
                Notices.show(page.noRoomText(res.code))
                DebugLogger.logNormal("AssistantMemoryPage", "Note not " + (note ? "changed" : "added") + " (" + text.length + " characters, "
                                      + items.length + " notes): " + LLMApi.memoryProblemText(res.code))
                return
            }
            items = res.items
            page.save()
        })
    }

    // Claude Generated: pin or unpin one note (pinned = always in the assistant's requests)
    function setPinned(id, pinned) {
        items = LLMApi.memorySetPinned(items, id, pinned)
        save()
    }

    // Claude Generated: translated reason for a note that does not fit (code of
    // LLMApi.memoryAddProblem / memoryUpdateNote, whose English text is addressed to the model)
    function noRoomText(code) {
        if (code === "long")
            return qsTr("Not saved: a note can have at most %1 characters.").arg(LLMApi.MEMORY_MAX_NOTE)
        if (code === "count")
            return qsTr("Not added: there are already %1 notes. Delete one first.").arg(LLMApi.MEMORY_MAX_ITEMS)
        if (code === "duplicate")
            return qsTr("Not saved: this note already exists.")
        if (code === "empty")
            return qsTr("Not saved: the note is empty.")
        if (code === "missing")
            return qsTr("Not saved: the note no longer exists.")
        return qsTr("Not saved: the notes have reached the storage limit (%1 characters in all). Shorten or delete notes first.").arg(LLMApi.MEMORY_MAX_TOTAL)
    }

    function remove(id) {
        items = LLMApi.memoryRemoveNote(items, id)
        save()
    }

    Component.onCompleted: load()

    // The notes change when a change card is applied elsewhere (To review, a chat). Claude Generated
    Connections {
        target: memoryConfig
        onValueChanged: page.load()
    }

    // Claude Generated (Dec 22, 2026): the audit dialog with the cost, then app.startNoteAudit()
    function confirmAudit() {
        if (app.noteAudit.running) return
        var m = app.noteAuditModel()
        if (!m) {
            Notices.show(qsTr("No model for new chats is set. Choose one in Settings, then start the audit again."))
            return
        }
        var est = LLMApi.memoryAuditEstimate(items, Qt.formatDate(new Date(), "yyyy-MM-dd"))
        var dlg = pageStack.push(Qt.resolvedUrl("../dialogs/NoteAuditDialog.qml"), {
                                     "noteCount": est.notes, "pinnedCount": LLMApi.memoryPinnedCount(items),
                                     "requestCount": est.chunks, "tokens": est.tokens,
                                     "modelText": m.model + " (" + m.aliasName + ")" })
        dlg.accepted.connect(function() {
            DebugLogger.logInfo("AssistantMemoryPage", "Note audit confirmed: " + est.notes + " notes, " + est.chunks + " request(s), ~" + est.tokens + " tokens")
            app.startNoteAudit()
        })
    }

    // Claude Generated: the state line of the audit row
    function auditStateText() {
        var job = app.noteAudit
        if (job.running) return qsTr("Running: part %1 of %2, %n suggestion(s) so far. Tap to stop.", "", job.created).arg(job.chunkIndex).arg(job.chunkCount)
        var r = job.lastResult
        if (!r) return qsTr("Asks the model for new chats to find duplicates, outdated and contradicting notes. You decide on every suggestion.")
        if (r.cancelled) return qsTr("Stopped. %n suggestion(s), tap to open To review.", "", r.created)
        if (!r.ok) return qsTr("Last audit failed: %1").arg(r.error === "unreadable answer" ? qsTr("the model's answer could not be read") : r.error)
        if (r.created > 0) return qsTr("Last audit: %n suggestion(s), tap to open To review.", "", r.created)
        return qsTr("Last audit: nothing to change.")
    }

    // Claude Generated: tap on the audit row: stop a running audit, open To review after one with
    // suggestions, otherwise start one
    function auditRowTapped() {
        var job = app.noteAudit
        if (job.running) { app.stopNoteAudit(); return }
        if (job.lastResult && job.lastResult.created > 0) { pageStack.push(Qt.resolvedUrl("ReviewPage.qml")); return }
        confirmAudit()
    }

    ListModel { id: notesModel }

    SilicaListView {
        anchors.fill: parent
        model: notesModel

        PullDownMenu {
            // Claude Generated (Dec 22, 2026)
            MenuItem {
                visible: app.noteAudit.running || notesModel.count > 0
                text: app.noteAudit.running ? qsTr("Stop audit") : qsTr("Audit notes…")
                onClicked: app.noteAudit.running ? app.stopNoteAudit() : page.confirmAudit()
            }
            MenuItem {
                text: qsTr("Add note")
                onClicked: page.edit("")
            }
        }

        header: Column {
            width: parent.width

            PageHeader { title: qsTr("Notes") }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WordWrap
                bottomPadding: Theme.paddingLarge
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                // Claude Generated (Dec 22, 2026): counts and the per-request budget
                text: qsTr("%n note(s), %1 pinned; the assistant sees up to about %2 characters of them per request.", "", page.items.length)
                      .arg(LLMApi.memoryPinnedCount(page.items)).arg(LLMApi.memoryBudgetValue(memoryBudgetConfig.value))
                      + " " + qsTr("Pinned notes are always included, the others when they fit the conversation; the assistant can search all of them. It can only propose a note; nothing is saved without your confirmation.")
            }

            // Claude Generated (Dec 22, 2026): the note audit: start, progress (tap = Stop), result (tap = To review)
            BackgroundItem {
                visible: notesModel.count > 0 || app.noteAudit.running || app.noteAudit.lastResult !== null
                width: parent.width
                height: auditColumn.height + 2 * Theme.paddingMedium
                onClicked: page.auditRowTapped()

                Column {
                    id: auditColumn
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin - (auditBusy.visible ? auditBusy.width + Theme.paddingMedium : 0)
                    anchors.verticalCenter: parent.verticalCenter
                    Label {
                        width: parent.width
                        color: Theme.highlightColor
                        text: app.noteAudit.running ? qsTr("Audit running") : qsTr("Audit notes")
                    }
                    Label {
                        width: parent.width
                        wrapMode: Text.WordWrap
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: Theme.secondaryHighlightColor
                        text: page.auditStateText()
                    }
                }
                BusyIndicator {
                    id: auditBusy
                    visible: app.noteAudit.running
                    running: visible
                    size: BusyIndicatorSize.Small
                    anchors.right: parent.right
                    anchors.rightMargin: Theme.horizontalPageMargin
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }

        delegate: ListItem {
            id: noteRow
            contentHeight: Math.max(Theme.itemSizeMedium, noteColumn.height + 2 * Theme.paddingMedium)
            onClicked: page.edit(model.noteId)

            menu: ContextMenu {
                // Claude Generated
                MenuItem {
                    text: model.pinned ? qsTr("Unpin") : qsTr("Pin (always include)")
                    onClicked: page.setPinned(model.noteId, !model.pinned)
                }
                MenuItem {
                    text: qsTr("Remove")
                    onClicked: {
                        var id = model.noteId
                        noteRow.remorseDelete(function() { page.remove(id) })
                    }
                }
            }

            Column {
                id: noteColumn
                anchors.verticalCenter: parent.verticalCenter
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin

                Label {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    text: model.text
                }
                Label {
                    visible: text.length > 0
                    width: parent.width
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: model.pinned ? Theme.highlightColor : Theme.secondaryColor
                    // Claude Generated: "Pinned" before the date
                    text: (model.pinned ? qsTr("Pinned") : "") + (model.pinned && model.added.length > 0 ? " · " : "") + model.added
                }
            }
        }

        ViewPlaceholder {
            enabled: notesModel.count === 0
            text: qsTr("No notes yet")
            hintText: qsTr("Pull down to add a note")
        }

        VerticalScrollDecorator {}
    }
}
