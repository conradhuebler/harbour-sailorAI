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

    canAccept: taskName.trim().length > 0 && taskPrompt.trim().length > 0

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
