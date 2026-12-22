// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// "Change" on an event proposal card: title, start and end (date + time, Silica pickers), all
// day, location. The caller fills it with setFromPayload(payload) and reads eventArgs() (the
// calendar_create argument format) on accepted; js/Proposals.js updateEventProposal validates
// and stores it. The calendar is not chosen here: accepting always uses the calendar chosen in
// Settings → Assistant. Claude Generated.

import QtQuick 2.0
import Sailfish.Silica 1.0

Dialog {
    id: dialog

    // Claude Generated: every page follows the device orientation (CLAUDE.md "Orientation")
    allowedOrientations: Orientation.All

    property alias eventTitle: titleField.text
    property alias eventLocation: locationField.text
    property string startDay: ""     // YYYY-MM-DD
    property string startTime: "09:00"
    property string endDay: ""
    property string endTime: "10:00"
    property bool allDay: false
    property string calendarName: ""
    // the line under the fields; "" = the text for a new event. Claude Generated
    property string note: ""

    function _pad2(n) { return (n < 10 ? "0" : "") + n }
    function _date(day, time) {
        var m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(day)
        if (!m) return null
        var t = /^(\d{2}):(\d{2})$/.exec(time || "")
        return new Date(parseInt(m[1], 10), parseInt(m[2], 10) - 1, parseInt(m[3], 10),
                        t && !allDay ? parseInt(t[1], 10) : 0, t && !allDay ? parseInt(t[2], 10) : 0)
    }

    // payload of a proposal row (CalendarTools.js calendarProposalPayload)
    function setFromPayload(p) {
        p = p || {}
        eventTitle = String(p.title || "")
        eventLocation = String(p.location || "")
        allDay = p.allDay === true
        calendarName = String(p.calendarName || "")
        var s = String(p.start || ""), e = String(p.end || "")
        startDay = s.substring(0, 10)
        if (s.length >= 16) startTime = s.substring(11, 16)
        endDay = e ? e.substring(0, 10) : startDay
        if (e.length >= 16) endTime = e.substring(11, 16)
    }

    // { title, start, end, all_day, location } for updateEventProposal; notes are kept by the caller
    function eventArgs() {
        return { title: eventTitle.trim(), start: allDay ? startDay : startDay + "T" + startTime,
                 end: allDay ? endDay : endDay + "T" + endTime, all_day: allDay, location: eventLocation.trim() }
    }

    readonly property bool rangeOk: {
        var s = _date(startDay, startTime), e = _date(endDay, endTime)
        return !!s && !!e && e.getTime() >= s.getTime()
    }
    canAccept: titleField.text.trim().length > 0 && rangeOk

    Component { id: datePickerComponent; DatePickerDialog { allowedOrientations: Orientation.All } }
    Component { id: timePickerComponent; TimePickerDialog { allowedOrientations: Orientation.All } }

    function chooseDate(which) {
        var picker = pageStack.push(datePickerComponent, { date: _date(which === "start" ? startDay : endDay, "00:00") || new Date() })
        picker.accepted.connect(function() {
            var d = Qt.formatDate(picker.date, "yyyy-MM-dd")
            if (which === "start") {
                // moving the start moves an end that would fall before it
                if (dialog.endDay === "" || dialog.endDay < d || dialog.endDay === dialog.startDay) dialog.endDay = d
                dialog.startDay = d
            } else {
                dialog.endDay = d
            }
        })
    }

    function chooseTime(which) {
        var t = which === "start" ? startTime : endTime
        var picker = pageStack.push(timePickerComponent, { hour: parseInt(t.substring(0, 2), 10), minute: parseInt(t.substring(3, 5), 10) })
        picker.accepted.connect(function() {
            var v = _pad2(picker.hour) + ":" + _pad2(picker.minute)
            if (which === "start") dialog.startTime = v
            else dialog.endTime = v
        })
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width

            DialogHeader {
                title: qsTr("Change event")
                acceptText: qsTr("Save")
            }

            // Claude Generated: landscape: the form keeps a readable width, centred; the header
            // stays full width (CLAUDE.md "Orientation")
            Column {
                width: Math.min(parent.width, app.contentMaxWidth)
                anchors.horizontalCenter: parent.horizontalCenter

                TextField {
                    id: titleField
                    width: parent.width
                    label: qsTr("Title")
                    placeholderText: qsTr("Title")
                    EnterKey.iconSource: "image://theme/icon-m-enter-close"
                    EnterKey.onClicked: focus = false
                }

                TextSwitch {
                    text: qsTr("All day")
                    checked: dialog.allDay
                    onClicked: dialog.allDay = checked
                }

                Row {
                    width: parent.width
                    ValueButton {
                        width: dialog.allDay ? parent.width : parent.width * 0.6
                        label: qsTr("Start")
                        value: dialog.startDay ? Qt.formatDate(dialog._date(dialog.startDay, "00:00"), "ddd dd.MM.yyyy") : qsTr("None")
                        onClicked: dialog.chooseDate("start")
                    }
                    ValueButton {
                        visible: !dialog.allDay
                        width: visible ? parent.width * 0.4 : 0
                        label: qsTr("Time")
                        value: dialog.startTime
                        onClicked: dialog.chooseTime("start")
                    }
                }

                Row {
                    width: parent.width
                    ValueButton {
                        width: dialog.allDay ? parent.width : parent.width * 0.6
                        label: qsTr("End")
                        value: dialog.endDay ? Qt.formatDate(dialog._date(dialog.endDay, "00:00"), "ddd dd.MM.yyyy") : qsTr("None")
                        onClicked: dialog.chooseDate("end")
                    }
                    ValueButton {
                        visible: !dialog.allDay
                        width: visible ? parent.width * 0.4 : 0
                        label: qsTr("Time")
                        value: dialog.endTime
                        onClicked: dialog.chooseTime("end")
                    }
                }

                Label {
                    visible: !dialog.rangeOk
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    wrapMode: Text.WordWrap
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.errorColor
                    text: qsTr("The end is before the start.")
                }

                TextField {
                    id: locationField
                    width: parent.width
                    label: qsTr("Location")
                    placeholderText: qsTr("Location (optional)")
                    EnterKey.iconSource: "image://theme/icon-m-enter-close"
                    EnterKey.onClicked: focus = false
                }

                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    wrapMode: Text.WordWrap
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    text: dialog.note !== "" ? dialog.note
                          : qsTr("The event goes into the calendar chosen in Settings → Assistant (now: %1).")
                            .arg(dialog.calendarName || qsTr("none"))
                }
            }
        }

        VerticalScrollDecorator {}
    }
}
