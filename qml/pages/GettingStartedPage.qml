// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Claude Generated: "Getting started" (Settings → About): a short list of the settings a new
// setup needs, each row opening the existing settings page. Links only: no state is read and
// nothing is marked as done (CLAUDE.md "Hints").

import QtQuick 2.0
import Sailfish.Silica 1.0

Page {
    id: page

    allowedOrientations: Orientation.All

    // Claude Generated: providers and the model for new chats are on the Settings page itself.
    // About is opened from Settings, so go back to that page when it is below; otherwise open it.
    function openSettings() {
        var below = pageStack.find(function(p) { return p.isSettingsPage === true })
        if (below) pageStack.pop(below)
        else pageStack.push(Qt.resolvedUrl("SettingsPage.qml"))
    }

    SilicaListView {
        anchors.fill: parent

        header: PageHeader {
            title: qsTr("Getting started")
        }

        // page: "" = the Settings page itself
        model: [
            { title: qsTr("Add a provider"), text: qsTr("Settings: a provider with its API key, or an Ollama server"), page: "" },
            { title: qsTr("Model for new chats"), text: qsTr("Settings: the model every new chat starts with"), page: "" },
            { title: qsTr("Assistant sources"), text: qsTr("What the assistant may read: calendar, mail, chats, to-dos, folders"), page: "AssistantSettingsPage.qml" },
            { title: qsTr("Calendar for new events"), text: qsTr("The one calendar the assistant may write to"), page: "CalendarPickerPage.qml" },
            { title: qsTr("Notifications"), text: qsTr("Off by default: to-do reminders, new mail, finished tasks"), page: "NotificationSettingsPage.qml" }
        ]

        delegate: BackgroundItem {
            id: row
            width: parent.width
            height: Math.max(Theme.itemSizeMedium, rowColumn.height + 2 * Theme.paddingMedium)
            onClicked: {
                if (modelData.page === "") page.openSettings()
                else pageStack.push(Qt.resolvedUrl(modelData.page))
            }

            Column {
                id: rowColumn
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: Theme.horizontalPageMargin
                anchors.right: rowArrow.left
                anchors.rightMargin: Theme.paddingMedium

                Label {
                    width: parent.width
                    truncationMode: TruncationMode.Fade
                    color: row.highlighted ? Theme.highlightColor : Theme.primaryColor
                    text: modelData.title
                }
                Label {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    text: modelData.text
                }
            }
            Image {
                id: rowArrow
                anchors.right: parent.right
                anchors.rightMargin: Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
                source: "image://theme/icon-m-right?" + (row.highlighted ? Theme.highlightColor : Theme.primaryColor)
            }
        }

        VerticalScrollDecorator {}
    }
}
