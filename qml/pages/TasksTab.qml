// Copyright (C) 2024 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// The Tasks tab: list of task templates, each runnable in one tap. Root is an Item, not a
// Page, because it lives inside the tab host's SlideshowView. Claude Generated.

import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/LLMApi.js" as LLMApi
import "../js/DebugLogger.js" as DebugLogger
import "../js/TaskRunner.js" as TaskRunner

Item {
    id: tasksTab
    anchors.fill: parent

    // Back-reference to the host Page, set by the host's Loader.onLoaded. Claude Generated
    property var hostPage: null

    function reload() {
        tasksModel.clear();
        var tasks = app.database.loadTasks();
        for (var i = 0; i < tasks.length; i++) {
            tasksModel.append(tasks[i]);
        }
        DebugLogger.logInfo("TasksTab", "Loaded " + tasksModel.count + " tasks");
    }

    function createTask() {
        var dlg = pageStack.push(Qt.resolvedUrl("TaskEditPage.qml"), {})
        dlg.accepted.connect(function() {
            app.database.createTask(dlg.taskName.trim(), dlg.taskPrompt.trim(),
                                    dlg.taskAliasId, dlg.taskModel, dlg.taskWebSearch, dlg.taskAutoWebFetch,
                                    dlg.taskAssistant, dlg.taskSchedule, dlg.taskDest)
            reload()
        })
    }

    function runTask(task) {
        // Guard against a since-deleted provider (see TaskRunsPage.runNow). Claude Generated
        if (LLMApi.getProviderAliases().indexOf(task.provider_alias) === -1) {
            pageStack.push(Qt.resolvedUrl("../dialogs/InfoDialog.qml"), {
                "title": qsTr("Provider unavailable"),
                "message": qsTr("This task's provider is no longer configured. Edit the task and pick a model.")
            })
            return
        }
        TaskRunner.runTask(pageStack, app.database, task)
    }

    Component.onCompleted: reload()

    ListModel { id: tasksModel }

    // Read by the host to move its tab strip with this list (UX_REVIEW F1). Claude Generated
    property alias flickable: listView

    SilicaListView {
        id: listView
        anchors.fill: parent
        model: tasksModel

        PullDownMenu {
            MenuItem {
                text: qsTr("Settings")
                onClicked: pageStack.push(Qt.resolvedUrl("SettingsPage.qml"))
            }
            MenuItem {
                text: qsTr("About")
                onClicked: pageStack.push(Qt.resolvedUrl("AboutPage.qml"))
            }
            MenuItem {
                text: qsTr("New task")
                onClicked: createTask()
            }
        }

        // Room for the host's tab strip, which replaces the PageHeader (UX_REVIEW F1). Claude Generated
        header: Item {
            width: listView.width
            height: hostPage ? hostPage.tabBarHeight : Theme.itemSizeLarge
        }

        delegate: ListItem {
            id: taskRow
            width: listView.width
            contentHeight: Theme.itemSizeLarge

            property bool providerAvailable: LLMApi.getProviderAliases().indexOf(model.provider_alias) !== -1

            onClicked: pageStack.push(Qt.resolvedUrl("TaskRunsPage.qml"), {
                "taskId": model.id,
                "labelHost": hostPage
            })

            Column {
                anchors.left: parent.left
                anchors.leftMargin: Theme.horizontalPageMargin
                anchors.right: runButton.left
                anchors.rightMargin: Theme.paddingMedium
                anchors.verticalCenter: parent.verticalCenter
                spacing: Theme.paddingSmall

                Label {
                    width: parent.width
                    text: model.name
                    font.pixelSize: Theme.fontSizeMedium
                    color: taskRow.highlighted ? Theme.highlightColor : Theme.primaryColor
                    truncationMode: TruncationMode.Fade
                }
                Label {
                    width: parent.width
                    text: model.prompt || ""
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    truncationMode: TruncationMode.Fade
                }
                Row {
                    width: parent.width
                    spacing: Theme.paddingMedium
                    Label {
                        // A width, so a long model name fades instead of running under the
                        // run count or off the row (UX_REVIEW F15). Claude Generated
                        width: parent.width - (runCountLabel.visible ? runCountLabel.width + parent.spacing : 0)
                        truncationMode: TruncationMode.Fade
                        text: {
                            var alias = LLMApi.getProviderAlias(model.provider_alias);
                            var providerName = alias ? alias.name : (model.provider_alias || qsTr("No model"));
                            return model.model_name ? providerName + " (" + model.model_name + ")" : providerName;
                        }
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: taskRow.providerAvailable ? Theme.highlightColor : Theme.errorColor
                    }
                    Label {
                        id: runCountLabel
                        visible: (model.run_count || 0) > 0
                        text: qsTr("%1 runs").arg(model.run_count)
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: Theme.secondaryColor
                    }
                }
            }

            // Run is the primary action, so it is a one-tap button, not buried in the menu.
            IconButton {
                id: runButton
                anchors.right: parent.right
                anchors.rightMargin: Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
                icon.source: "image://theme/icon-m-play"
                enabled: taskRow.providerAvailable
                opacity: enabled ? 1.0 : 0.4
                onClicked: runTask(model)
            }

            menu: ContextMenu {
                MenuItem {
                    text: qsTr("Run")
                    onClicked: runTask(model)
                }
                MenuItem {
                    text: qsTr("Edit")
                    onClicked: {
                        var dlg = pageStack.push(Qt.resolvedUrl("TaskEditPage.qml"), {
                            "taskId": model.id,
                            "taskName": model.name,
                            "taskPrompt": model.prompt,
                            "taskAliasId": model.provider_alias || "",
                            "taskModel": model.model_name || "",
                            "taskWebSearch": model.web_search === undefined ? -1 : model.web_search,
                            "taskAutoWebFetch": model.auto_web_fetch === undefined ? -1 : model.auto_web_fetch,
                            "taskAssistant": model.assistant === 1,
                            "taskSchedule": model.schedule || "",
                            "taskDest": model.dest || "day"
                        })
                        var rowId = model.id
                        dlg.accepted.connect(function() {
                            app.database.updateTask(rowId, dlg.taskName.trim(), dlg.taskPrompt.trim(),
                                                    dlg.taskAliasId, dlg.taskModel, dlg.taskWebSearch, dlg.taskAutoWebFetch,
                                                    dlg.taskAssistant, dlg.taskSchedule, dlg.taskDest)
                            reload()
                        })
                    }
                }
                MenuItem {
                    text: qsTr("Delete")
                    onClicked: {
                        var listItem = parent.parent.parent;
                        var rowId = model.id;
                        listItem.remorseAction(qsTr("Deleting task"), function() {
                            app.database.deleteTask(rowId);
                            reload();
                        });
                    }
                }
            }
        }

        ViewPlaceholder {
            enabled: tasksModel.count === 0
            text: qsTr("No tasks yet")
            hintText: qsTr("Pull down and tap 'New task' to create one")
        }

        VerticalScrollDecorator {}
    }
}
