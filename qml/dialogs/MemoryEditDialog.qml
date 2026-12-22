// Copyright (C) 2025 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// One assistant-memory note: edit a note or add one by hand (Settings → Assistant → Notes), and
// "Edit" on a note proposal card (harbour-sailorAI.qml editProposal; the card's Save writes it).
// Claude Generated.

import QtQuick 2.0
import Sailfish.Silica 1.0

Dialog {
    id: dialog

    // Claude Generated: every page follows the device orientation (CLAUDE.md "Orientation")
    allowedOrientations: Orientation.All

    property alias note: noteField.text
    property string title: qsTr("Note")
    property int maxChars: 500
    // Claude Generated (Dec 22, 2026): "Always include" switch, only on the notes page (showPinned);
    // a proposal card's Edit has no switch (new notes start unpinned)
    property bool showPinned: false
    property alias pinned: pinnedSwitch.checked

    canAccept: noteField.text.trim().length > 0 && noteField.text.length <= maxChars

    // Claude Generated: scrollable, so the note stays reachable in landscape with the keyboard open
    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width

            DialogHeader {
                title: dialog.title
                acceptText: qsTr("Save")
                cancelText: qsTr("Cancel")
            }

            // Claude Generated: landscape: the form keeps a readable width, centred; the header
            // stays full width (CLAUDE.md "Orientation")
            Column {
                width: Math.min(parent.width, app.contentMaxWidth)
                anchors.horizontalCenter: parent.horizontalCenter

                TextArea {
                    id: noteField
                    width: parent.width
                    label: qsTr("%1 of %2 characters").arg(text.length).arg(dialog.maxChars)
                    placeholderText: qsTr("e.g. Mails from my line manager are always important")
                    color: text.length > dialog.maxChars ? Theme.errorColor : Theme.primaryColor
                }

                TextSwitch {
                    id: pinnedSwitch
                    visible: dialog.showPinned
                    text: qsTr("Always include")
                    description: qsTr("A pinned note goes into every assistant request. The others are included when they fit the conversation.")
                }
            }
        }

        VerticalScrollDecorator {}
    }
}
