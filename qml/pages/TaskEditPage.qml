// Copyright (C) 2024 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Create or edit a task: a named prompt plus its own provider/model and optional
// per-task web-tool overrides. A Dialog (not a Page) so accept/cancel is native and
// canAccept gates on a non-empty name and prompt. Claude Generated.

import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/LLMApi.js" as LLMApi

Dialog {
    id: dialog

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
    property alias taskSchedule: scheduleField.text
    // Where an assistant task writes its result: "day" = today's assistant conversation, "own" = its own conversation
    property string taskDest: "day"
    readonly property bool scheduleValid: scheduleField.text.length === 0 || /^([01]\d|2[0-3]):[0-5]\d$/.test(scheduleField.text)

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
                text: qsTr("Run in the assistant")
                description: qsTr("Uses the assistant's tools (folders, calendar, mail, chats) and adds the result to today's assistant conversation.")
                checked: taskAssistant
                onClicked: taskAssistant = checked
            }

            TextField {
                id: scheduleField
                visible: taskAssistant
                width: parent.width
                label: scheduleValid ? qsTr("Run daily at (HH:MM, only while the app is running)") : qsTr("Use the form HH:MM, e.g. 07:30")
                placeholderText: "07:30"
                inputMethodHints: Qt.ImhDigitsOnly | Qt.ImhNoPredictiveText
                color: scheduleValid ? Theme.primaryColor : Theme.errorColor
                EnterKey.iconSource: "image://theme/icon-m-enter-close"
                EnterKey.onClicked: focus = false
            }

            ComboBox {
                id: destCombo
                visible: taskAssistant
                width: parent.width
                label: qsTr("Result goes to")
                currentIndex: taskDest === "own" ? 1 : 0
                menu: ContextMenu {
                    MenuItem { text: qsTr("Today's assistant chat") }
                    MenuItem { text: qsTr("Its own conversation") }
                }
                onCurrentIndexChanged: taskDest = currentIndex === 1 ? "own" : "day"
            }

            ComboBox {
                id: webSearchCombo
                width: parent.width
                label: qsTr("Web search")
                currentIndex: _triStateToIndex(taskWebSearch)
                menu: ContextMenu {
                    MenuItem { text: qsTr("Inherit global") }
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
                    MenuItem { text: qsTr("Inherit global") }
                    MenuItem { text: qsTr("On") }
                    MenuItem { text: qsTr("Off") }
                }
                onCurrentIndexChanged: taskAutoWebFetch = _indexToTriState(currentIndex)
            }
        }

        VerticalScrollDecorator {}
    }
}
