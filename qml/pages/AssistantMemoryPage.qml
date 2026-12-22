// Copyright (C) 2025 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Settings → Assistant → Notes: the notes the assistant keeps (variable part of its system
// prompt). Read, edit, delete and add by hand; the assistant itself can only propose notes
// that the user confirms. Stored as JSON in /SailorAI/assistant_memory. Claude Generated.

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
            var text = dlg.note.replace(/\s+/g, " ").trim()
            if (index >= 0) {
                items[index].text = text
            } else {
                var reason = LLMApi.memoryRoomFor(items, text)
                if (reason) {
                    // Say why instead of dropping the note silently (docs/UX_REVIEW.md F10). Claude Generated
                    Notices.show(page.noRoomText(text))
                    DebugLogger.logNormal("AssistantMemoryPage", "Note not added (" + text.length + " characters, "
                                          + items.length + " notes): " + reason)
                    return
                }
                items.push({ id: String(Date.now()), text: text, added: Qt.formatDate(new Date(), "yyyy-MM-dd") })
            }
            page.save()
        })
    }

    // Claude Generated: translated reason for a note that does not fit (same checks and order as
    // LLMApi.memoryRoomFor, whose text is addressed to the model)
    function noRoomText(text) {
        if (text.length > LLMApi.MEMORY_MAX_NOTE)
            return qsTr("Not added: a note can have at most %1 characters.").arg(LLMApi.MEMORY_MAX_NOTE)
        if (items.length >= LLMApi.MEMORY_MAX_ITEMS)
            return qsTr("Not added: there are already %1 notes. Delete one first.").arg(LLMApi.MEMORY_MAX_ITEMS)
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
