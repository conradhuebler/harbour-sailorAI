// Copyright (C) 2025 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// New or edit one to-do: title, optional due date (Silica DatePickerDialog, with a clear
// option) and a free-text note. The source reference (mail or chat id) is shown, not edited.
// The caller reads todoTitle / todoDue ("YYYY-MM-DD" or "") / todoNotes on accepted.
// Claude Generated.

import QtQuick 2.0
import Sailfish.Silica 1.0

Dialog {
    id: dialog

    property bool isNew: true
    property alias todoTitle: titleField.text
    property alias todoNotes: notesField.text
    property string todoDue: ""
    property string todoSource: ""
    property string todoOrigin: "user"
    readonly property int titleMax: 200
    readonly property int notesMax: 2000

    canAccept: titleField.text.trim().length > 0 && titleField.text.length <= titleMax
               && notesField.text.length <= notesMax

    // Same pattern as the time picker in TaskEditPage (Component + push)
    Component {
        id: datePickerComponent
        DatePickerDialog {}
    }

    function _dueDate() {
        var m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(todoDue)
        return m ? new Date(parseInt(m[1], 10), parseInt(m[2], 10) - 1, parseInt(m[3], 10)) : null
    }

    // Opens the system date picker on the current due date (or today) and stores "YYYY-MM-DD".
    // Claude Generated
    function chooseDueDate() {
        var picker = pageStack.push(datePickerComponent, { date: _dueDate() || new Date() })
        picker.accepted.connect(function() {
            dialog.todoDue = Qt.formatDate(picker.date, "yyyy-MM-dd")
        })
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width

            DialogHeader {
                title: dialog.isNew ? qsTr("New to-do") : qsTr("Edit to-do")
                acceptText: qsTr("Save")
            }

            Label {
                visible: dialog.todoOrigin === "assistant"
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WordWrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryHighlightColor
                bottomPadding: Theme.paddingMedium
                text: qsTr("Added by the assistant.")
            }

            TextField {
                id: titleField
                width: parent.width
                label: text.length > dialog.titleMax
                       ? qsTr("Title: %1 of %2 characters").arg(text.length).arg(dialog.titleMax)
                       : qsTr("Title")
                placeholderText: qsTr("What needs doing?")
                color: text.length > dialog.titleMax ? Theme.errorColor : Theme.primaryColor
                focus: dialog.isNew
                EnterKey.iconSource: "image://theme/icon-m-enter-close"
                EnterKey.onClicked: focus = false
            }

            ValueButton {
                label: qsTr("Due date")
                value: dialog.todoDue ? Qt.formatDate(dialog._dueDate(), "ddd dd.MM.yyyy") : qsTr("None")
                onClicked: dialog.chooseDueDate()
            }

            Button {
                visible: dialog.todoDue !== ""
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Clear due date")
                onClicked: dialog.todoDue = ""
            }

            TextArea {
                id: notesField
                width: parent.width
                label: qsTr("Notes: %1 of %2 characters").arg(text.length).arg(dialog.notesMax)
                placeholderText: qsTr("Notes (optional)")
                color: text.length > dialog.notesMax ? Theme.errorColor : Theme.primaryColor
            }

            Label {
                visible: dialog.todoSource !== ""
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WordWrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: qsTr("Source: %1").arg(dialog.todoSource)
            }
        }

        VerticalScrollDecorator {}
    }
}
