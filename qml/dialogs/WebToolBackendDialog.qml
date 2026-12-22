// Copyright (C) 2024 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Per-backend web-tool configuration (enable + API key), opened by tapping a backend
// row in the Settings "Web tools" priority list. Claude Generated.

import QtQuick 2.0
import Sailfish.Silica 1.0

Dialog {
    id: dialog

    // Claude Generated: every page follows the device orientation (CLAUDE.md "Orientation")
    allowedOrientations: Orientation.All

    // Inputs / outputs (read back by SettingsPage on accepted)
    property string backendName: ""
    property string provider: ""
    property bool searchEnabled: true
    property bool fetchEnabled: true
    property alias apiKey: keyField.text

    // Provider-specific labelling supplied by the caller
    property string keyLabel: qsTr("API key (optional)")
    property string keyPlaceholder: ""
    property string keyHelp: ""

    // Optional one-tap import of a key from a configured chat provider (Ollama). Empty = hidden.
    property string importKey: ""
    property string importLabel: ""

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height

        VerticalScrollDecorator {}

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingMedium

            DialogHeader {
                title: backendName
                acceptText: qsTr("Save")
            }

            // Claude Generated: landscape: the form keeps a readable width, centred; the header
            // stays full width (CLAUDE.md "Orientation")
            Column {
                width: Math.min(parent.width, app.contentMaxWidth)
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Theme.paddingMedium

                TextSwitch {
                    id: searchSwitch
                    text: qsTr("Web search")
                    description: qsTr("Use this backend for web_search (finding pages).")
                    checked: searchEnabled
                    onCheckedChanged: searchEnabled = checked
                }

                TextSwitch {
                    id: fetchSwitch
                    text: qsTr("Web fetch")
                    description: qsTr("Use this backend for web_fetch (reading a page).")
                    checked: fetchEnabled
                    onCheckedChanged: fetchEnabled = checked
                }

                TextField {
                    id: keyField
                    width: parent.width
                    label: keyLabel
                    placeholderText: keyPlaceholder
                    echoMode: TextInput.Password
                    inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText | Qt.ImhSensitiveData
                }

                // One-tap import from a configured Ollama chat provider (decoupled key). Claude Generated
                Button {
                    visible: importKey.length > 0
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: importLabel
                    onClicked: keyField.text = importKey
                }

                Label {
                    visible: keyHelp.length > 0
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    text: keyHelp
                    wrapMode: Text.WordWrap
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                }
            }
        }
    }
}
