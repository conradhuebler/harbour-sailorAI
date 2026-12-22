// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Confirmation before a note audit (docs/ASSISTANT.md "Memory", "Note audit"): what is sent, to
// which model, about how many tokens, and that nothing changes without a tap on a card. Accepting
// starts the audit (the caller calls app.startNoteAudit()). Claude Generated (Dec 22, 2026).

import QtQuick 2.0
import Sailfish.Silica 1.0

Dialog {
    id: dialog

    // every page follows the device orientation (CLAUDE.md "Orientation")
    allowedOrientations: Orientation.All

    property int noteCount: 0
    property int pinnedCount: 0
    property int requestCount: 0
    property int tokens: 0
    property string modelText: ""     // "<model> (<provider>)"

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingLarge

            DialogHeader {
                title: qsTr("Audit notes")
                acceptText: qsTr("Start")
            }

            // landscape: readable width, centred (CLAUDE.md "Orientation")
            Column {
                width: Math.min(parent.width, app.contentMaxWidth)
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Theme.paddingLarge

                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    wrapMode: Text.WordWrap
                    color: Theme.highlightColor
                    text: qsTr("The model reads all your notes and suggests merging duplicates, removing outdated notes and fixing notes that contradict each other or are too long.")
                }
                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    wrapMode: Text.WordWrap
                    font.pixelSize: Theme.fontSizeSmall
                    text: qsTr("Cost: %n request(s) with all %1 notes, about %2 tokens sent, to %3 (the model for new chats).", "", dialog.requestCount)
                          .arg(dialog.noteCount).arg(dialog.tokens).arg(dialog.modelText)
                }
                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    wrapMode: Text.WordWrap
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.secondaryColor
                    text: qsTr("Nothing is changed by the audit: every suggestion becomes a card in “To review” that you apply, edit or dismiss.")
                          + (dialog.pinnedCount > 0 ? " " + qsTr("Pinned notes are sent as well, but the model may only suggest changing them with a reason.") : "")
                          + " " + qsTr("It runs in the background; you can leave this page or stop it.")
                }
            }
        }
    }
}
