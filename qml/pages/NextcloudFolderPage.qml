// Copyright (C) 2025 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Folder picker for Settings → Nextcloud: browses the folders of the Nextcloud account and
// returns the chosen path (relative to the user's files). Claude Generated.

import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/LLMApi.js" as LLMApi

Page {
    id: page

    // Claude Generated: every page follows the device orientation (CLAUDE.md "Orientation")
    allowedOrientations: Orientation.All

    // Login data from the settings page (server, user, password)
    property var cfg: ({})
    // Folder currently shown, e.g. "Obsidan/Wissen"; empty = top of the user's files
    property string path: ""
    property string errorText: ""
    property bool busy: false

    signal picked(string path)

    function parentPath() {
        var i = path.lastIndexOf("/")
        return i < 0 ? "" : path.substring(0, i)
    }

    function load() {
        busy = true
        errorText = ""
        var requested = path
        LLMApi.cloudListFolders(cfg, requested, function(names, err) {
            if (requested !== page.path) return // a newer navigation superseded this answer
            page.busy = false
            folderModel.clear()
            if (err) {
                page.errorText = err
                return
            }
            for (var i = 0; i < names.length; i++) folderModel.append({ name: names[i] })
        })
    }

    function enter(name) {
        path = path.length ? path + "/" + name : name
        load()
    }

    function up() {
        path = parentPath()
        load()
    }

    Component.onCompleted: load()

    ListModel { id: folderModel }

    SilicaListView {
        anchors.fill: parent
        model: folderModel

        PullDownMenu {
            MenuItem {
                text: qsTr("Use this folder")
                onClicked: {
                    page.picked(page.path)
                    pageStack.pop()
                }
            }
        }

        header: Column {
            width: parent.width

            PageHeader {
                title: qsTr("Choose folder")
                description: page.path.length ? page.path : qsTr("All files")
            }

            BackgroundItem {
                visible: page.path.length > 0
                width: parent.width
                onClicked: page.up()

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    x: Theme.horizontalPageMargin
                    color: highlighted ? Theme.highlightColor : Theme.primaryColor
                    text: "⬆  " + qsTr("Parent folder")
                }
            }
        }

        delegate: BackgroundItem {
            width: parent.width
            onClicked: page.enter(model.name)

            Label {
                anchors.verticalCenter: parent.verticalCenter
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                truncationMode: TruncationMode.Fade
                color: highlighted ? Theme.highlightColor : Theme.primaryColor
                text: "📁  " + model.name
            }
        }

        footer: Label {
            x: Theme.horizontalPageMargin
            width: parent.width - 2 * Theme.horizontalPageMargin
            wrapMode: Text.WordWrap
            topPadding: Theme.paddingLarge
            color: page.errorText.length ? Theme.errorColor : Theme.secondaryColor
            visible: !page.busy && (page.errorText.length > 0 || folderModel.count === 0)
            text: page.errorText.length ? qsTr("Could not read the folder: %1").arg(page.errorText)
                                        : qsTr("No subfolders. Pull down to use this folder.")
        }

        BusyIndicator {
            anchors.centerIn: parent
            running: page.busy
            size: BusyIndicatorSize.Large
        }

        VerticalScrollDecorator {}
    }
}
