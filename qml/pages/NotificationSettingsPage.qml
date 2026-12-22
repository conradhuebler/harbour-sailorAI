// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Settings -> Notifications: which events give a system notification, the background wake
// and its interval, quiet hours, "show details", and the row to the mail watch. Every switch
// is off by default; keys in docs/ASSISTANT.md "Notifications". The notifications themselves
// come from components/NotificationService.qml (owned by harbour-sailorAI.qml). Claude Generated.

import QtQuick 2.0
import Sailfish.Silica 1.0
import Nemo.Configuration 1.0

Page {
    id: page

    // Claude Generated: every page follows the device orientation (CLAUDE.md "Orientation")
    allowedOrientations: Orientation.All

    ConfigurationValue { id: dueConfig; key: "/SailorAI/notify_due_enabled"; defaultValue: false }
    ConfigurationValue { id: runConfig; key: "/SailorAI/notify_run_enabled"; defaultValue: false }
    ConfigurationValue { id: todoConfig; key: "/SailorAI/notify_todo_enabled"; defaultValue: false }
    ConfigurationValue { id: answerConfig; key: "/SailorAI/notify_answer_enabled"; defaultValue: false }
    ConfigurationValue { id: mailConfig; key: "/SailorAI/mailwatch_enabled"; defaultValue: false }
    ConfigurationValue { id: rateConfig; key: "/SailorAI/mailwatch_rate_enabled"; defaultValue: false }
    ConfigurationValue { id: rateModelConfig; key: "/SailorAI/mailwatch_rate_model"; defaultValue: "" }
    ConfigurationValue { id: wakeConfig; key: "/SailorAI/notify_wake_enabled"; defaultValue: false }
    ConfigurationValue { id: wakeMinutesConfig; key: "/SailorAI/notify_wake_minutes"; defaultValue: 15 }
    ConfigurationValue { id: quietConfig; key: "/SailorAI/notify_quiet_enabled"; defaultValue: false }
    ConfigurationValue { id: quietStartConfig; key: "/SailorAI/notify_quiet_start"; defaultValue: "22:00" }
    ConfigurationValue { id: quietEndConfig; key: "/SailorAI/notify_quiet_end"; defaultValue: "07:00" }
    ConfigurationValue { id: detailsConfig; key: "/SailorAI/notify_show_details"; defaultValue: true }

    function isOn(v) { return v === true || v === "true" }

    readonly property bool anyOn: isOn(dueConfig.value) || isOn(runConfig.value) || isOn(todoConfig.value)
                                  || isOn(answerConfig.value) || isOn(mailConfig.value)
    readonly property var minuteChoices: [5, 15, 30, 60]

    function mailState() {
        if (!isOn(mailConfig.value)) return qsTr("Off")
        return isOn(rateConfig.value) && String(rateModelConfig.value || "") !== ""
               ? qsTr("Rules + model rating") : qsTr("Rules")
    }

    Component {
        id: timePickerComponent
        TimePickerDialog { allowedOrientations: Orientation.All }
    }

    function _pad2(n) { return (n < 10 ? "0" : "") + n }

    // The system time picker on the stored "HH:MM"; the choice is stored as "HH:MM"
    function chooseTime(config, fallback) {
        var t = /^\d\d:\d\d$/.test(String(config.value)) ? String(config.value) : fallback
        var picker = pageStack.push(timePickerComponent, {
            hour: parseInt(t.substring(0, 2), 10),
            minute: parseInt(t.substring(3, 5), 10)
        })
        picker.accepted.connect(function() {
            config.value = _pad2(picker.hour) + ":" + _pad2(picker.minute)
        })
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingSmall

            PageHeader { title: qsTr("Notifications") }

            // Claude Generated: landscape: the form keeps a readable width, centred; the header
            // stays full width (CLAUDE.md "Orientation")
            Column {
                width: Math.min(parent.width, app.contentMaxWidth)
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Theme.paddingSmall

                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    wrapMode: Text.WordWrap
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryHighlightColor
                    text: qsTr("Works only while the app is running, also in the background. A closed app cannot notify.")
                }

                SectionHeader { text: qsTr("App events") }

                TextSwitch {
                    text: qsTr("Task due")
                    description: qsTr("A scheduled assistant task is due but waits until you open the Assistant tab.")
                    checked: isOn(dueConfig.value)
                    onClicked: dueConfig.value = checked
                }
                TextSwitch {
                    text: qsTr("Scheduled task finished")
                    description: qsTr("A scheduled task, e.g. the morning briefing, has finished while the app was in the background.")
                    checked: isOn(runConfig.value)
                    onClicked: runConfig.value = checked
                }
                TextSwitch {
                    text: qsTr("To-dos")
                    description: qsTr("A reminder at the due time of a to-do that has one (on the minute while the app runs, otherwise at the next background check), and once a day for each open to-do whose due date has passed.")
                    checked: isOn(todoConfig.value)
                    onClicked: todoConfig.value = checked
                }
                TextSwitch {
                    text: qsTr("Answer finished")
                    description: qsTr("An answer has finished while the app was minimised.")
                    checked: isOn(answerConfig.value)
                    onClicked: answerConfig.value = checked
                }

                SectionHeader { text: qsTr("Mail") }

                BackgroundItem {
                    id: mailRow
                    width: parent.width
                    height: Theme.itemSizeMedium
                    onClicked: pageStack.push(Qt.resolvedUrl("MailWatchPage.qml"))

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: Theme.horizontalPageMargin
                        anchors.right: mailArrow.left
                        anchors.rightMargin: Theme.paddingMedium

                        Label {
                            width: parent.width
                            truncationMode: TruncationMode.Fade
                            color: mailRow.highlighted ? Theme.highlightColor : Theme.primaryColor
                            text: qsTr("Mail watch")
                        }
                        Label {
                            width: parent.width
                            truncationMode: TruncationMode.Fade
                            font.pixelSize: Theme.fontSizeExtraSmall
                            color: Theme.secondaryColor
                            text: page.mailState()
                        }
                    }
                    Image {
                        id: mailArrow
                        anchors.right: parent.right
                        anchors.rightMargin: Theme.horizontalPageMargin
                        anchors.verticalCenter: parent.verticalCenter
                        source: "image://theme/icon-m-right?" + (mailRow.highlighted ? Theme.highlightColor : Theme.primaryColor)
                    }
                }

                SectionHeader { text: qsTr("Checks") }

                ComboBox {
                    label: qsTr("Check every")
                    width: parent.width
                    description: qsTr("How often to-dos and mail are checked.")
                    currentIndex: {
                        var i = page.minuteChoices.indexOf(parseInt(wakeMinutesConfig.value, 10))
                        return i >= 0 ? i : 1
                    }
                    menu: ContextMenu {
                        Repeater {
                            model: page.minuteChoices
                            MenuItem {
                                text: qsTr("%n minute(s)", "", modelData)
                                onClicked: wakeMinutesConfig.value = modelData
                            }
                        }
                    }
                }

                TextSwitch {
                    text: qsTr("Check while the screen is off")
                    description: page.anyOn
                                 ? qsTr("Wakes the phone briefly at this interval, so notifications also come with the screen off. Uses a little battery.")
                                 : qsTr("Switch on a notification above first.")
                    enabled: page.anyOn
                    checked: isOn(wakeConfig.value)
                    onClicked: wakeConfig.value = checked
                }

                SectionHeader { text: qsTr("Presentation") }

                TextSwitch {
                    text: qsTr("Show details in notifications")
                    description: qsTr("Sender and subject of mails, names of tasks and to-dos. When off, notifications only say what happened.")
                    checked: isOn(detailsConfig.value)
                    onClicked: detailsConfig.value = checked
                }

                TextSwitch {
                    id: quietSwitch
                    text: qsTr("Quiet hours")
                    description: qsTr("During these hours notifications go to the Events view without a pop-up.")
                    checked: isOn(quietConfig.value)
                    onClicked: quietConfig.value = checked
                }

                ValueButton {
                    width: parent.width
                    enabled: quietSwitch.checked
                    label: qsTr("From")
                    value: String(quietStartConfig.value)
                    onClicked: page.chooseTime(quietStartConfig, "22:00")
                }

                ValueButton {
                    width: parent.width
                    enabled: quietSwitch.checked
                    label: qsTr("Until")
                    value: String(quietEndConfig.value)
                    onClicked: page.chooseTime(quietEndConfig, "07:00")
                }

                SectionHeader { text: qsTr("Test") }

                Button {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: qsTr("Send a test notification")
                    enabled: typeof app !== "undefined" && app.notifier !== null
                    onClicked: app.notifier.notify("test", qsTr("SailorAI test"),
                                                   qsTr("Tap to open the Assistant tab."), { slot: "test", page: "assistant" })
                }

                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    wrapMode: Text.WordWrap
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    text: (typeof app !== "undefined" && app.notifier !== null)
                          ? qsTr("Shows a notification now, also when every switch above is off.")
                          : qsTr("Notifications are not available on this device.")
                }

                Item { width: parent.width; height: Theme.paddingLarge }
            }
        }

        VerticalScrollDecorator {}
    }
}
