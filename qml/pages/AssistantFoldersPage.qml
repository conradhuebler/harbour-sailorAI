// Copyright (C) 2025 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Settings → Assistant → Folders: the folders (on this device or in Nextcloud) the assistant
// may read. Stored as JSON in /SailorAI/assistant_folders. Adding a device folder opens the
// system folder picker at once and then the edit dialog with path and name filled in
// (UX_REVIEW F12). Claude Generated.

import QtQuick 2.0
import Sailfish.Silica 1.0
import Nemo.Configuration 1.0
import Sailfish.Pickers 1.0
import "../js/LLMApi.js" as LLMApi

Page {
    id: page

    // Claude Generated: every page follows the device orientation (CLAUDE.md "Orientation")
    allowedOrientations: Orientation.All

    ConfigurationValue { id: foldersConfig; key: "/SailorAI/assistant_folders"; defaultValue: "" }
    // Fallback: the single-Nextcloud settings of the first version (migrated on first save)
    ConfigurationValue { id: legacyEnabled; key: "/SailorAI/nextcloud_enabled"; defaultValue: false }
    ConfigurationValue { id: legacyServer; key: "/SailorAI/nextcloud_server"; defaultValue: "" }
    ConfigurationValue { id: legacyUser; key: "/SailorAI/nextcloud_user"; defaultValue: "" }
    ConfigurationValue { id: legacyPassword; key: "/SailorAI/nextcloud_app_password"; defaultValue: "" }
    ConfigurationValue { id: legacyRoot; key: "/SailorAI/nextcloud_root"; defaultValue: "" }
    ConfigurationValue { id: legacyWrite; key: "/SailorAI/nextcloud_write_allowed"; defaultValue: false }

    property var folders: []

    function load() {
        var legacy = {
            enabled: legacyEnabled.value === true || legacyEnabled.value === "true",
            server: legacyServer.value, user: legacyUser.value, password: legacyPassword.value,
            root: legacyRoot.value,
            writeAllowed: legacyWrite.value === true || legacyWrite.value === "true"
        }
        folders = LLMApi.parseAssistantFolders(foldersConfig.value, legacy)
        foldersModel.clear()
        for (var i = 0; i < folders.length; i++) {
            foldersModel.append({ name: folders[i].name, type: folders[i].type, path: folders[i].path || "",
                           enabled: folders[i].enabled !== false })
        }
    }

    function save() {
        foldersConfig.value = JSON.stringify(folders)
        load()
    }

    // A name the model can use to address the folder; must be unique
    function uniqueName(base, ignoreIndex) {
        var name = base
        var n = 2
        var taken = true
        while (taken) {
            taken = false
            for (var i = 0; i < folders.length; i++) {
                if (i !== ignoreIndex && folders[i].name.toLowerCase() === name.toLowerCase()) {
                    taken = true
                    name = base + " " + n
                    n++
                    break
                }
            }
        }
        return name
    }

    function edit(index, type, path) {
        var entry = index >= 0 ? folders[index]
                               : { type: type, name: path ? path.substring(path.lastIndexOf("/") + 1) : "",
                                   path: path || "", enabled: true, writeAllowed: false }
        var dlg = pageStack.push(Qt.resolvedUrl("../dialogs/FolderEditDialog.qml"), { entry: entry, isNew: index < 0 })
        dlg.accepted.connect(function() {
            var result = dlg.result()
            result.name = page.uniqueName(result.name, index)
            if (index >= 0) {
                result.id = folders[index].id
                folders[index] = result
            } else {
                result.id = String(Date.now())
                folders.push(result)
            }
            page.save()
        })
    }

    function remove(index) {
        folders.splice(index, 1)
        save()
    }

    Component.onCompleted: load()

    // Device folder: the picker returns to this page (its acceptDestination) and sets
    // selectedPath while it is still animating; the edit dialog is pushed once this page is
    // active again, never during the transition. Cancelling the picker leaves it empty.
    // Claude Generated
    property string pendingLocalPath: ""

    function addDeviceFolder() {
        pendingLocalPath = ""
        pageStack.push(localPicker)
    }

    onStatusChanged: {
        if (status === PageStatus.Active && pendingLocalPath.length > 0) {
            var path = pendingLocalPath
            pendingLocalPath = ""
            edit(-1, "local", path)
        }
    }

    Component {
        id: localPicker

        FolderPickerPage {
            dialogTitle: qsTr("Choose folder")
            onSelectedPathChanged: if (selectedPath.length > 0) page.pendingLocalPath = selectedPath
        }
    }

    ListModel { id: foldersModel }

    SilicaListView {
        anchors.fill: parent
        model: foldersModel

        PullDownMenu {
            // Two direct entries instead of a separate type page (UX_REVIEW F12). Claude Generated
            MenuItem {
                text: qsTr("Add Nextcloud folder")
                onClicked: page.edit(-1, "nextcloud")
            }
            MenuItem {
                text: qsTr("Add device folder")
                onClicked: page.addDeviceFolder()
            }
        }

        header: Column {
            width: parent.width

            PageHeader { title: qsTr("Folders") }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WordWrap
                bottomPadding: Theme.paddingLarge
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: qsTr("Folders the assistant may read, on this device or in Nextcloud. It sees nothing outside them.")
            }
        }

        delegate: ListItem {
            id: item
            contentHeight: Theme.itemSizeMedium
            onClicked: page.edit(index, model.type)

            menu: ContextMenu {
                MenuItem {
                    text: qsTr("Remove")
                    onClicked: item.remorseDelete(function() { page.remove(index) })
                }
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin

                Label {
                    width: parent.width
                    truncationMode: TruncationMode.Fade
                    color: model.enabled ? Theme.primaryColor : Theme.secondaryColor
                    text: (model.type === "nextcloud" ? "☁  " : "📱  ") + model.name
                }
                Label {
                    width: parent.width
                    truncationMode: TruncationMode.Fade
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    text: (model.type === "nextcloud" ? qsTr("Nextcloud") : qsTr("This device"))
                          + " · " + (model.path.length ? model.path : "/")
                          + (model.enabled ? "" : " · " + qsTr("off"))
                }
            }
        }

        ViewPlaceholder {
            enabled: foldersModel.count === 0
            text: qsTr("No folders yet")
            hintText: qsTr("Pull down to add a folder")
        }

        VerticalScrollDecorator {}
    }
}
