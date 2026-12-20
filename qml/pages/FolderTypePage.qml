// Copyright (C) 2025 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Step 1 of "Add folder": on this device or in Nextcloud. Claude Generated.

import QtQuick 2.0
import Sailfish.Silica 1.0

Page {
    id: page

    signal chosen(string type)

    Column {
        width: parent.width

        PageHeader { title: qsTr("Add folder") }

        BackgroundItem {
            width: parent.width
            height: Theme.itemSizeLarge
            onClicked: { page.chosen("local"); pageStack.pop() }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                Label { width: parent.width; text: "📱  " + qsTr("This device") }
                Label {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    text: qsTr("A folder in Documents, Downloads or on the memory card. Read only.")
                }
            }
        }

        BackgroundItem {
            width: parent.width
            height: Theme.itemSizeLarge
            onClicked: { page.chosen("nextcloud"); pageStack.pop() }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                Label { width: parent.width; text: "☁  " + qsTr("Nextcloud") }
                Label {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    text: qsTr("A folder in your Nextcloud. Login with an app password or QR code.")
                }
            }
        }
    }
}
