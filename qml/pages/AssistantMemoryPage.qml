// Copyright (C) 2025 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Settings → Assistant → Notes: the notes the assistant keeps (variable part of its system
// prompt). Read, edit, delete and add by hand; the assistant itself can only propose notes
// (proposal cards in the chat and in "To review"; their Save appends through the same
// LLMApi.memoryAddNote as "Add note" here). Stored as JSON in /SailorAI/assistant_memory.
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

    property var items: []

    function load() {
        items = LLMApi.parseMemory(memoryConfig.value)
        notesModel.clear()
        for (var i = 0; i < items.length; i++) notesModel.append({ text: items[i].text, added: items[i].added || "" })
    }

    function save() {
        memoryConfig.value = JSON.stringify(items)
        load()
    }

    function edit(index) {
        var dlg = pageStack.push(Qt.resolvedUrl("../dialogs/MemoryEditDialog.qml"), { "note": index >= 0 ? items[index].text : "" })
        dlg.accepted.connect(function() {
            var text = LLMApi.memoryNormalize(dlg.note)
            if (index >= 0) {
                items[index].text = text
            } else {
                // the one append rule, shared with the note proposal cards (Proposals.js). Claude Generated
                var add = LLMApi.memoryAddNote(items, text, Qt.formatDate(new Date(), "yyyy-MM-dd"))
                if (!add.ok) {
                    // Say why instead of dropping the note silently (docs/UX_REVIEW.md F10). Claude Generated
                    Notices.show(page.noRoomText(add.code))
                    DebugLogger.logNormal("AssistantMemoryPage", "Note not added (" + text.length + " characters, "
                                          + items.length + " notes): " + LLMApi.memoryProblemText(add.code))
                    return
                }
                items = add.items
            }
            page.save()
        })
    }

    // Claude Generated: translated reason for a note that does not fit (code of
    // LLMApi.memoryAddProblem, whose English text is addressed to the model)
    function noRoomText(code) {
        if (code === "long")
            return qsTr("Not added: a note can have at most %1 characters.").arg(LLMApi.MEMORY_MAX_NOTE)
        if (code === "count")
            return qsTr("Not added: there are already %1 notes. Delete one first.").arg(LLMApi.MEMORY_MAX_ITEMS)
        if (code === "duplicate")
            return qsTr("Not added: this note already exists.")
        if (code === "empty")
            return qsTr("Not added: the note is empty.")
        return qsTr("Not added: the notes are full (%1 characters). Shorten or delete a note first.").arg(LLMApi.MEMORY_MAX_TOTAL)
    }

    function remove(index) {
        items.splice(index, 1)
        save()
    }

    Component.onCompleted: load()

    ListModel { id: notesModel }

    SilicaListView {
        anchors.fill: parent
        model: notesModel

        PullDownMenu {
            MenuItem {
                text: qsTr("Add note")
                onClicked: page.edit(-1)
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
                text: qsTr("Notes the assistant keeps for every conversation. It can only propose a note; nothing is saved without your confirmation. %1 of %2 characters used.")
                      .arg(LLMApi.memoryTotalChars(page.items)).arg(LLMApi.MEMORY_MAX_TOTAL)
            }
        }

        delegate: ListItem {
            id: noteRow
            contentHeight: Math.max(Theme.itemSizeMedium, noteColumn.height + 2 * Theme.paddingMedium)
            onClicked: page.edit(index)

            menu: ContextMenu {
                MenuItem {
                    text: qsTr("Remove")
                    onClicked: noteRow.remorseDelete(function() { page.remove(index) })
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
                    visible: model.added.length > 0
                    width: parent.width
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    text: model.added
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
