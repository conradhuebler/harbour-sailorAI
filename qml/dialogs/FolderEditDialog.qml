// Copyright (C) 2025 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Add or edit one assistant folder (local or Nextcloud). The caller reads result() on accepted.
// Order: Nextcloud login (QR first), folder, name, switches (UX_REVIEW F12). Claude Generated.

import QtQuick 2.0
import Sailfish.Silica 1.0
import Sailfish.Pickers 1.0
import "../js/LLMApi.js" as LLMApi
import "../components"

Dialog {
    id: dialog

    // Claude Generated: every page follows the device orientation (CLAUDE.md "Orientation")
    allowedOrientations: Orientation.All

    // { type, name, path, enabled, writeAllowed, server, user, password }
    property var entry: ({})
    property bool isNew: true
    property bool isCloud: entry.type === "nextcloud"

    property string statusText: ""
    property bool busy: false

    canAccept: nameField.text.trim().length > 0 && pathField.text.trim().length > 0
               && (!isCloud || (serverField.text.trim().length > 0 && userField.text.trim().length > 0
                                && passwordField.text.length > 0))

    function result() {
        var r = {
            type: entry.type,
            name: nameField.text.trim(),
            path: pathField.text.trim(),
            enabled: enabledSwitch.checked
        }
        if (isCloud) {
            r.server = serverField.text.trim()
            r.user = userField.text.trim()
            r.password = passwordField.text
            r.writeAllowed = writeSwitch.checked
        }
        return r
    }

    LocalDirLister { id: lister }

    // Check that the folder can be read; also run by itself after a folder was chosen, so a
    // wrong app password shows up here and not only in the chat (UX_REVIEW F12). Claude Generated
    function testAccess() {
        if (busy || pathField.text.trim().length === 0) return
        busy = true
        statusText = ""
        LLMApi.folderTestConnection(result(), lister.list, function(ok, message, count) {
            dialog.busy = false
            dialog.statusText = ok
                ? qsTr("Access works: %n item(s) in the folder.", "", count)
                : qsTr("Access failed: %1").arg(message)
        })
    }

    // A device folder added from the folder list arrives with its path already chosen
    Component.onCompleted: if (isNew && !isCloud && pathField.text.trim().length > 0) testAccess()

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        VerticalScrollDecorator {}

        Column {
            id: column
            width: parent.width

            DialogHeader {
                title: dialog.isNew ? qsTr("Add folder") : qsTr("Edit folder")
                acceptText: qsTr("Save")
            }

            // Claude Generated: landscape: the form keeps a readable width, centred; the header
            // stays full width (CLAUDE.md "Orientation")
            Column {
                width: Math.min(parent.width, app.contentMaxWidth)
                anchors.horizontalCenter: parent.horizontalCenter

                // --- Nextcloud login ---
                Button {
                    visible: dialog.isCloud
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: qsTr("Scan login QR code")
                    onClicked: {
                        var scan = pageStack.push(Qt.resolvedUrl("../pages/NextcloudQrScanPage.qml"))
                        scan.scanned.connect(function(server, user, password) {
                            serverField.text = server
                            userField.text = user
                            passwordField.text = password
                            dialog.statusText = qsTr("Login data received. Now choose the folder.")
                        })
                    }
                }

                TextField {
                    id: serverField
                    visible: dialog.isCloud
                    width: parent.width
                    label: qsTr("Server address")
                    placeholderText: "https://cloud.example.org"
                    inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoPredictiveText
                    text: entry.server || ""
                    EnterKey.iconSource: "image://theme/icon-m-enter-next"
                    EnterKey.onClicked: userField.focus = true
                }

                TextField {
                    id: userField
                    visible: dialog.isCloud
                    width: parent.width
                    label: qsTr("User name")
                    inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
                    text: entry.user || ""
                    EnterKey.iconSource: "image://theme/icon-m-enter-next"
                    EnterKey.onClicked: passwordField.focus = true
                }

                PasswordField {
                    id: passwordField
                    visible: dialog.isCloud
                    width: parent.width
                    label: qsTr("App password")
                    text: entry.password || ""
                    EnterKey.iconSource: "image://theme/icon-m-enter-close"
                    EnterKey.onClicked: focus = false
                }

                // --- Folder path (both types) ---
                TextField {
                    id: pathField
                    width: parent.width
                    label: dialog.isCloud ? qsTr("Folder in Nextcloud") : qsTr("Folder on this device")
                    placeholderText: dialog.isCloud ? "Obsidian/Wissen" : "/home/defaultuser/Documents/Notes"
                    inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
                    text: entry.path || ""
                    EnterKey.iconSource: "image://theme/icon-m-enter-close"
                    EnterKey.onClicked: focus = false
                }

                Button {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: qsTr("Choose folder")
                    enabled: !dialog.isCloud || (serverField.text.length > 0 && userField.text.length > 0 && passwordField.text.length > 0)
                    onClicked: {
                        if (dialog.isCloud) {
                            var pick = pageStack.push(Qt.resolvedUrl("../pages/NextcloudFolderPage.qml"), {
                                cfg: { server: serverField.text.trim(), user: userField.text.trim(), password: passwordField.text },
                                path: pathField.text.trim()
                            })
                            pick.picked.connect(function(path) {
                                pathField.text = path
                                if (nameField.text.trim().length === 0 && path.length > 0)
                                    nameField.text = path.substring(path.lastIndexOf("/") + 1)
                                dialog.testAccess()
                            })
                        } else {
                            pageStack.push(localPicker)
                        }
                    }
                }

                // Name after the folder: it is filled from the chosen folder (UX_REVIEW F12)
                TextField {
                    id: nameField
                    width: parent.width
                    label: qsTr("Name (the assistant uses it)")
                    placeholderText: qsTr("e.g. Notes")
                    text: entry.name || ""
                    EnterKey.iconSource: "image://theme/icon-m-enter-close"
                    EnterKey.onClicked: focus = false
                }

                TextSwitch {
                    id: enabledSwitch
                    text: qsTr("Available to the assistant")
                    checked: entry.enabled !== false
                }

                Button {
                    anchors.horizontalCenter: parent.horizontalCenter
                    enabled: !dialog.busy && pathField.text.trim().length > 0
                    text: qsTr("Test access")
                    onClicked: dialog.testAccess()
                }

                BusyIndicator {
                    anchors.horizontalCenter: parent.horizontalCenter
                    running: dialog.busy
                    size: BusyIndicatorSize.Small
                }

                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    wrapMode: Text.WordWrap
                    visible: text.length > 0
                    color: Theme.highlightColor
                    text: dialog.statusText
                }

                TextSwitch {
                    id: writeSwitch
                    visible: dialog.isCloud
                    text: qsTr("Allow the assistant to create files")
                    description: qsTr("Off by default. When on, the assistant may create new text files in the folder; it replaces an existing file only when it explicitly says so.")
                    checked: entry.writeAllowed === true
                }
            }
        }
    }

    Component {
        id: localPicker

        FolderPickerPage {
            dialogTitle: qsTr("Choose folder")
            onSelectedPathChanged: {
                pathField.text = selectedPath
                if (nameField.text.trim().length === 0 && selectedPath.length > 0)
                    nameField.text = selectedPath.substring(selectedPath.lastIndexOf("/") + 1)
                dialog.testAccess()
            }
        }
    }
}
