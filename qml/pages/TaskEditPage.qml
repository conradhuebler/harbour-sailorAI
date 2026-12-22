// Copyright (C) 2024 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Create or edit a task: a named prompt plus its own provider/model and optional
// per-task web-tool overrides. A Dialog (not a Page) so accept/cancel is native and
// canAccept gates on a non-empty name and prompt. Claude Generated.

import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/LLMApi.js" as LLMApi

Dialog {
    id: dialog

    // Claude Generated: every page follows the device orientation (CLAUDE.md "Orientation")
    allowedOrientations: Orientation.All

    // Inputs / outputs (read back by the caller on accepted). taskId 0 = create.
    property int taskId: 0
    property alias taskName: nameField.text
    property alias taskPrompt: promptField.text
    property string taskAliasId: ""
    property string taskModel: ""
    // Tri-state: -1 inherit global, 0 off, 1 on. ComboBox index maps 0/1/2 -> -1/1/0.
    property int taskWebSearch: -1
    property int taskAutoWebFetch: -1
    // Assistant tasks run in the assistant's day conversation (with its tools); a daily time
    // "HH:MM" starts them automatically while the app is running. Claude Generated
    property bool taskAssistant: false
    // Stored as "HH:MM" (24 h, zero-padded) or "" for no schedule; chosen with the Silica
    // TimePickerDialog instead of typed (UX_REVIEW F13). Claude Generated
    property string taskSchedule: ""
    // Where an assistant task writes its result: "day" = today's assistant conversation, "own" = its own conversation
    property string taskDest: "day"
    // Claude Generated (decision "A", Dec 22, 2026): a scheduled assistant task starts at its time
    // also while the Assistant is not in front (app in the background or another page in front).
    // Off: it waits until the Assistant tab or today's assistant chat is in front (old rule).
    property bool taskBackground: true
    readonly property bool scheduleValid: taskSchedule.length === 0 || /^([01]\d|2[0-3]):[0-5]\d$/.test(taskSchedule)
    // The time offered when the daily run is switched on and none is set yet
    readonly property string defaultSchedule: "07:30"

    // Same pattern as Sailfish.Calendar's TimeRangeSelector (Component + push)
    Component {
        id: timePickerComponent
        TimePickerDialog { allowedOrientations: Orientation.All }
    }

    function _pad2(n) { return (n < 10 ? "0" : "") + n; }

    // Open the system time picker on the current (or default) time and store "HH:MM". Claude Generated
    function chooseScheduleTime() {
        var t = scheduleValid && taskSchedule.length ? taskSchedule : defaultSchedule;
        var picker = pageStack.push(timePickerComponent, {
            hour: parseInt(t.substring(0, 2), 10),
            minute: parseInt(t.substring(3, 5), 10)
        });
        picker.accepted.connect(function() {
            taskSchedule = _pad2(picker.hour) + ":" + _pad2(picker.minute);
        });
    }

    canAccept: taskName.trim().length > 0 && taskPrompt.trim().length > 0 && (!taskAssistant || scheduleValid)

    function _triStateToIndex(v) { return v === 1 ? 1 : (v === 0 ? 2 : 0); }
    function _indexToTriState(i) { return i === 1 ? 1 : (i === 2 ? 0 : -1); }

    function providerLabel() {
        if (!taskAliasId || !taskModel) return qsTr("Not set");
        var alias = LLMApi.getProviderAlias(taskAliasId);
        return (alias ? alias.name : taskAliasId) + " · " + taskModel;
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingMedium

            DialogHeader {
                title: taskId > 0 ? qsTr("Edit task") : qsTr("New task")
                acceptText: qsTr("Save")
            }

            // Claude Generated: landscape: the form keeps a readable width, centred; the header
            // stays full width (CLAUDE.md "Orientation")
            Column {
                width: Math.min(parent.width, app.contentMaxWidth)
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Theme.paddingMedium

                TextField {
                    id: nameField
                    width: parent.width
                    label: qsTr("Task name")
                    placeholderText: qsTr("e.g. Weekly news digest")
                    EnterKey.iconSource: "image://theme/icon-m-enter-next"
                    EnterKey.onClicked: promptField.forceActiveFocus()
                }

                TextArea {
                    id: promptField
                    width: parent.width
                    label: qsTr("Prompt")
                    placeholderText: qsTr("The instruction sent every time this task runs")
                }

                ValueButton {
                    width: parent.width
                    label: qsTr("Model")
                    value: providerLabel()
                    onClicked: {
                        // No 1 ms Timer needed here (unlike ConversationListPage): this handler
                        // only assigns local properties, it does not push another page while the
                        // picker is popping. Claude Generated
                        var picker = pageStack.push(Qt.resolvedUrl("ModelPickerPage.qml"), {
                            "headerTitle": qsTr("Model for this task"),
                            "selectedAliasId": taskAliasId,
                            "selectedModel": taskModel
                        })
                        picker.modelSelected.connect(function(aliasId, model) {
                            taskAliasId = aliasId
                            taskModel = model
                        })
                    }
                }

                TextSwitch {
                    id: assistantSwitch
                    text: qsTr("Assistant task")
                    description: qsTr("Uses the assistant's tools (folders, calendar, mail, chats) and shows the result in the assistant chat chosen below.")
                    checked: taskAssistant
                    onClicked: taskAssistant = checked
                }

                TextSwitch {
                    id: dailySwitch
                    visible: taskAssistant
                    text: qsTr("Run every day")
                    description: qsTr("Only while the app is running.")
                    checked: taskSchedule.length > 0
                    automaticCheck: false
                    onClicked: taskSchedule = checked ? "" : defaultSchedule
                }

                ValueButton {
                    visible: taskAssistant && taskSchedule.length > 0
                    width: parent.width
                    label: qsTr("Time")
                    value: taskSchedule
                    valueColor: scheduleValid ? Theme.highlightColor : Theme.errorColor
                    onClicked: chooseScheduleTime()
                }

                TextSwitch {
                    id: backgroundSwitch
                    visible: taskAssistant && taskSchedule.length > 0
                    text: qsTr("Start in the background")
                    description: qsTr("Starts at its time while the app is running, also in the background or with another page in front. Off: it waits until the Assistant tab is in front.")
                    checked: taskBackground
                    onClicked: taskBackground = checked
                }

                ComboBox {
                    id: destCombo
                    visible: taskAssistant
                    width: parent.width
                    label: qsTr("Show result in")
                    currentIndex: taskDest === "own" ? 1 : 0
                    menu: ContextMenu {
                        MenuItem { text: qsTr("Today's assistant chat") }
                        MenuItem { text: qsTr("A separate chat") }
                    }
                    onCurrentIndexChanged: taskDest = currentIndex === 1 ? "own" : "day"
                }

                ComboBox {
                    id: webSearchCombo
                    width: parent.width
                    label: qsTr("Web search")
                    currentIndex: _triStateToIndex(taskWebSearch)
                    menu: ContextMenu {
                        MenuItem { text: qsTr("As in Settings") }
                        MenuItem { text: qsTr("On") }
                        MenuItem { text: qsTr("Off") }
                    }
                    onCurrentIndexChanged: taskWebSearch = _indexToTriState(currentIndex)
                }

                ComboBox {
                    id: autoFetchCombo
                    width: parent.width
                    label: qsTr("Auto-fetch URLs")
                    currentIndex: _triStateToIndex(taskAutoWebFetch)
                    menu: ContextMenu {
                        MenuItem { text: qsTr("As in Settings") }
                        MenuItem { text: qsTr("On") }
                        MenuItem { text: qsTr("Off") }
                    }
                    onCurrentIndexChanged: taskAutoWebFetch = _indexToTriState(currentIndex)
                }
            }
        }

        VerticalScrollDecorator {}
    }
}
