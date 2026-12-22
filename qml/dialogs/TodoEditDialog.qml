// Copyright (C) 2025 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// New or edit one to-do: title, optional due date (Silica DatePickerDialog, with a clear
// option), optional due time (Silica TimePickerDialog, only with a date; the app notifies at
// that time) and a free-text note. The source reference (mail or chat id) is shown, not edited.
// The caller reads todoTitle / todoDue ("YYYY-MM-DD" or "") / todoDueTime ("HH:MM" 24 h or "")
// / todoNotes on accepted. Clearing the date clears the time.
// Claude Generated.

import QtQuick 2.0
import Sailfish.Silica 1.0

Dialog {
    id: dialog

    // Claude Generated: every page follows the device orientation (CLAUDE.md "Orientation")
    allowedOrientations: Orientation.All

    property bool isNew: true
    property alias todoTitle: titleField.text
    property alias todoNotes: notesField.text
    property string todoDue: ""
    // "HH:MM" (24 h) or "": meaningful only with todoDue. Claude Generated
    property string todoDueTime: ""
    property string todoSource: ""
    property string todoOrigin: "user"
    readonly property int titleMax: 200
    readonly property int notesMax: 2000

    canAccept: titleField.text.trim().length > 0 && titleField.text.length <= titleMax
               && notesField.text.length <= notesMax

    // Same pattern as the time picker in TaskEditPage (Component + push)
    Component {
        id: datePickerComponent
        DatePickerDialog { allowedOrientations: Orientation.All }
    }

    Component {
        id: timePickerComponent
        TimePickerDialog { allowedOrientations: Orientation.All }
    }

    function _pad2(n) { return (n < 10 ? "0" : "") + n }

    // The system time picker (12/24 h as the phone's setting, Silica's default hourMode) on the
    // current due time or 09:00; stored as "HH:MM" 24 h. Claude Generated
    function chooseDueTime() {
        var t = /^\d\d:\d\d$/.test(todoDueTime) ? todoDueTime : "09:00"
        var picker = pageStack.push(timePickerComponent, {
            hour: parseInt(t.substring(0, 2), 10),
            minute: parseInt(t.substring(3, 5), 10)
        })
        picker.accepted.connect(function() {
            dialog.todoDueTime = _pad2(picker.hour) + ":" + _pad2(picker.minute)
        })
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

            // Claude Generated: landscape: the form keeps a readable width, centred; the header
            // stays full width (CLAUDE.md "Orientation")
            Column {
                width: Math.min(parent.width, app.contentMaxWidth)
                anchors.horizontalCenter: parent.horizontalCenter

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

                // Claude Generated: date and time side by side with one clear button, instead of two
                // stacked full-width buttons and two "Clear" buttons.
                Row {
                    id: dueRow
                    width: parent.width

                    ValueButton {
                        width: dialog.todoDue !== "" ? (dueRow.width - clearDue.width) * 0.58 : dueRow.width * 0.58
                        label: qsTr("Due date")
                        value: dialog.todoDue ? Qt.formatDate(dialog._dueDate(), "dd.MM.yyyy") : qsTr("None")
                        onClicked: dialog.chooseDueDate()
                    }

                    ValueButton {
                        width: dialog.todoDue !== "" ? (dueRow.width - clearDue.width) * 0.42 : dueRow.width * 0.42
                        label: qsTr("Time")
                        enabled: dialog.todoDue !== ""
                        value: dialog.todoDue === "" ? "–" : dialog.todoDueTime !== "" ? dialog.todoDueTime : qsTr("None")
                        onClicked: dialog.chooseDueTime()
                    }

                    IconButton {
                        id: clearDue
                        visible: dialog.todoDue !== ""
                        width: visible ? Theme.itemSizeSmall : 0
                        height: Theme.itemSizeSmall
                        icon.source: "image://theme/icon-m-clear"
                        // clears the time first, then the date (clearing the date clears both)
                        onClicked: {
                            if (dialog.todoDueTime !== "") dialog.todoDueTime = ""
                            else dialog.todoDue = ""
                        }
                    }
                }

                Label {
                    visible: dialog.todoDue !== "" && dialog.todoDueTime !== ""
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    wrapMode: Text.WordWrap
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    text: qsTr("You get a notification at this time if to-do notifications are on (Settings → Notifications).")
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
        }

        VerticalScrollDecorator {}
    }
}
