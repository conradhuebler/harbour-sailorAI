// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Settings -> Assistant -> "Calendar for new events": the phone's calendars; tapping a writable
// one makes it the only calendar the assistant may add events to (calendar_create). Read-only
// calendars are shown dimmed with the reason; the first row clears the choice. Writes
// /SailorAI/assistant_calendar_write_notebook (uid) and ..._name (display cache only). Claude Generated.

import QtQuick 2.0
import Sailfish.Silica 1.0
import Nemo.Configuration 1.0
import "../components"

Page {
    id: page

    // Claude Generated: every page follows the device orientation (CLAUDE.md "Orientation")
    allowedOrientations: Orientation.All

    ConfigurationValue { id: notebookConfig; key: "/SailorAI/assistant_calendar_write_notebook"; defaultValue: "" }
    ConfigurationValue { id: notebookNameConfig; key: "/SailorAI/assistant_calendar_write_notebook_name"; defaultValue: "" }

    CalendarNotebooks { id: notebooks }

    // Rows: one "none" entry, then the calendars, writable first. Claude Generated
    readonly property var rows: {
        var rev = notebooks.revision // dependency
        var list = notebooks.notebooks()
        list.sort(function(a, b) {
            if (a.readOnly !== b.readOnly) return a.readOnly ? 1 : -1
            return a.name.localeCompare(b.name)
        })
        return [{ uid: "", name: "", none: true }].concat(list)
    }

    function choose(uid, name) {
        notebookConfig.value = uid
        notebookNameConfig.value = name
        pageStack.pop()
    }

    SilicaListView {
        id: listView
        anchors.fill: parent
        model: page.rows

        header: Column {
            width: listView.width
            PageHeader { title: qsTr("Calendar for new events") }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WordWrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryHighlightColor
                text: qsTr("The assistant adds events only to this calendar. It still reads all calendars.")
            }
            Item { width: 1; height: Theme.paddingLarge }
        }

        delegate: BackgroundItem {
            id: row
            width: listView.width
            height: Theme.itemSizeMedium
            enabled: modelData.none === true || modelData.readOnly !== true
            highlighted: down || (modelData.uid === String(notebookConfig.value || ""))
            onClicked: page.choose(modelData.uid, modelData.name)

            Rectangle {
                id: dot
                anchors.left: parent.left
                anchors.leftMargin: Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
                width: Theme.paddingMedium
                height: Theme.itemSizeExtraSmall * 0.6
                radius: width / 2
                visible: modelData.none !== true
                color: modelData.color ? modelData.color : Theme.secondaryColor
                opacity: row.enabled ? 1.0 : Theme.opacityLow
            }

            Column {
                anchors.left: dot.right
                anchors.leftMargin: Theme.paddingMedium
                anchors.right: parent.right
                anchors.rightMargin: Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
                opacity: row.enabled ? 1.0 : Theme.opacityLow

                Label {
                    width: parent.width
                    truncationMode: TruncationMode.Fade
                    color: row.highlighted ? Theme.highlightColor : Theme.primaryColor
                    text: modelData.none === true ? qsTr("None") : (modelData.name || qsTr("(unnamed calendar)"))
                }
                Label {
                    width: parent.width
                    truncationMode: TruncationMode.Fade
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: row.highlighted ? Theme.secondaryHighlightColor : Theme.secondaryColor
                    text: modelData.none === true
                          ? qsTr("The assistant does not create events")
                          : modelData.readOnly === true
                            ? qsTr("Read only: the app cannot add events here")
                            : modelData.isDefault === true ? qsTr("Default calendar") : (modelData.description || "")
                }
            }
        }

        ViewPlaceholder {
            enabled: page.rows.length <= 1
            text: notebooks.available ? qsTr("No calendars found") : qsTr("The calendar list is not available")
            hintText: qsTr("The app needs the Calendar permission. Without a calendar, the assistant cannot create events.")
        }

        VerticalScrollDecorator {}
    }
}
