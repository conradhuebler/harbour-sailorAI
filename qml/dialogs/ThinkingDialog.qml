import QtQuick 2.0
import Sailfish.Silica 1.0

// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Claude Generated. The model's thinking of one answer, collapsed to one line in the chat bubble:
// the whole text, selectable, with "Copy" in the pulley.

Dialog {
    id: dialog

    property string thinking: ""

    canAccept: false
    allowedOrientations: Orientation.All

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: contentColumn.height

        VerticalScrollDecorator {}

        PullDownMenu {
            MenuItem {
                text: qsTr("Copy to clipboard")
                enabled: dialog.thinking.length > 0
                onClicked: Clipboard.text = dialog.thinking
            }
        }

        Column {
            id: contentColumn
            width: parent.width
            spacing: Theme.paddingMedium

            DialogHeader {
                title: qsTr("Thinking")
                cancelText: qsTr("Close")
            }

            // Landscape: readable width, centred; the header stays full width (CLAUDE.md "Orientation")
            Column {
                width: Math.min(parent.width, app.contentMaxWidth)
                anchors.horizontalCenter: parent.horizontalCenter

                TextArea {
                    width: parent.width
                    readOnly: true
                    text: dialog.thinking
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.primaryColor
                    labelVisible: false
                }
            }
        }
    }
}
