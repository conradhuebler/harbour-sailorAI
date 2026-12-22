// Copyright (C) 2025 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// One assistant-memory note. Used to confirm a proposal of the assistant ("Remember this?"),
// to edit a note and to add one by hand. The note can be changed before it is accepted.
// Claude Generated.

import QtQuick 2.0
import Sailfish.Silica 1.0

Dialog {
    id: dialog

    // Claude Generated: every page follows the device orientation (CLAUDE.md "Orientation")
    allowedOrientations: Orientation.All

    property alias note: noteField.text
    // true: the assistant proposed the note and waits for the answer
    property bool proposal: false
    property string title: proposal ? qsTr("Remember this?") : qsTr("Note")
    property int maxChars: 300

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
                acceptText: dialog.proposal ? qsTr("Remember") : qsTr("Save")
                cancelText: dialog.proposal ? qsTr("Don't remember") : qsTr("Cancel")
            }

            // Claude Generated: landscape: the form keeps a readable width, centred; the header
            // stays full width (CLAUDE.md "Orientation")
            Column {
                width: Math.min(parent.width, app.contentMaxWidth)
                anchors.horizontalCenter: parent.horizontalCenter

                Label {
                    visible: dialog.proposal
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    wrapMode: Text.WordWrap
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    bottomPadding: Theme.paddingMedium
                    text: qsTr("The assistant suggests keeping this note for every future conversation. You can change it first.")
                }

                TextArea {
                    id: noteField
                    width: parent.width
                    label: qsTr("%1 of %2 characters").arg(text.length).arg(dialog.maxChars)
                    placeholderText: qsTr("e.g. Mails from my line manager are always important")
                    color: text.length > dialog.maxChars ? Theme.errorColor : Theme.primaryColor
                }
            }
        }

        VerticalScrollDecorator {}
    }
}
