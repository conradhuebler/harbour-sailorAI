// Copyright (C) 2024 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// History of one task's runs. Each run is an ordinary conversation, so tapping it reopens
// the full chat. The pulley runs the task again or edits it. Claude Generated.

import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/LLMApi.js" as LLMApi
import "../js/DebugLogger.js" as DebugLogger
import "../js/DateUtils.js" as DateUtils
import "../js/TaskRunner.js" as TaskRunner

Page {
    id: page

    // Claude Generated: every page follows the device orientation (CLAUDE.md "Orientation")
    allowedOrientations: Orientation.All

    objectName: "taskRunsPage"

    property int taskId: 0
    property var task: null   // full row, so we can run and edit from here
    // The tab host (ConversationListPage), passed in by TasksPage; only
    // its sectionLabel() is used, so the date headers read like the chat list's (UX_REVIEW
    // F14) without copying the strings into this file's translation context. Claude Generated
    property var labelHost: null

    function reload() {
        // Re-read the task so an edit made from this page is reflected. Claude Generated
        var tasks = app.database.loadTasks();
        for (var i = 0; i < tasks.length; i++) {
            if (tasks[i].id === taskId) { task = tasks[i]; break; }
        }
        runsModel.clear();
        var runs = app.database.loadTaskRuns(taskId);
        for (var j = 0; j < runs.length; j++) {
            var r = runs[j];
            r.section_key = DateUtils.getDateSectionKey(r.last_activity);
            runsModel.append(r);
        }
    }

    function runNow() {
        if (!task) return;
        // Guard: a task pinned to a since-deleted provider would silently fall through to
        // the global default. Refuse instead of running on a surprise model. Claude Generated
        if (LLMApi.getProviderAliases().indexOf(task.provider_alias) === -1) {
            pageStack.push(Qt.resolvedUrl("../dialogs/InfoDialog.qml"), {
                "title": qsTr("Provider unavailable"),
                "message": qsTr("This task's provider is no longer configured. Edit the task and pick a model.")
            });
            return;
        }
        // A due scheduled task run by hand counts as today's scheduled run (as on the Tasks
        // page), so the scheduler does not start it a second time. Claude Generated
        if (app.dueTaskIds.indexOf(task.id) !== -1) {
            app.database.markTaskAutoRun(task.id, Qt.formatDate(new Date(), "yyyy-MM-dd"));
            app.dueTaskIds = app.dueTaskIds.filter(function(id) { return id !== task.id });
            DebugLogger.logInfo("TaskRunsPage", "Due task '" + task.name + "' run by hand");
        }
        TaskRunner.runTask(app, app.database, task, false);
    }

    onStatusChanged: {
        // Refresh when returning from a run or an edit. Claude Generated
        if (status === PageStatus.Active) reload();
    }

    Component.onCompleted: reload()

    ListModel { id: runsModel }

    SilicaListView {
        id: listView
        anchors.fill: parent
        model: runsModel
        clip: true

        PullDownMenu {
            MenuItem {
                text: qsTr("Edit task")
                onClicked: {
                    var dlg = pageStack.push(Qt.resolvedUrl("TaskEditPage.qml"), {
                        "taskId": task.id,
                        "taskName": task.name,
                        "taskPrompt": task.prompt,
                        "taskAliasId": task.provider_alias || "",
                        "taskModel": task.model_name || "",
                        "taskWebSearch": task.web_search === undefined ? -1 : task.web_search,
                        "taskAutoWebFetch": task.auto_web_fetch === undefined ? -1 : task.auto_web_fetch,
                        "taskAssistant": task.assistant === 1,
                        "taskSchedule": task.schedule || "",
                        "taskDest": task.dest || "day",
                        "taskBackground": task.background !== 0
                    })
                    dlg.accepted.connect(function() {
                        app.database.updateTask(task.id, dlg.taskName.trim(), dlg.taskPrompt.trim(),
                                                dlg.taskAliasId, dlg.taskModel, dlg.taskWebSearch, dlg.taskAutoWebFetch,
                                                dlg.taskAssistant, dlg.taskSchedule, dlg.taskDest, dlg.taskBackground)
                        reload()
                    })
                }
            }
            MenuItem {
                text: qsTr("Run now")
                onClicked: runNow()
            }
        }

        header: Column {
            width: listView.width

            PageHeader {
                title: task ? task.name : qsTr("Task")
            }

            Label {
                visible: !!task && !!task.prompt
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                text: task ? task.prompt : ""
                wrapMode: Text.WordWrap
                maximumLineCount: 4
                elide: Text.ElideRight
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
            }

            Item { width: 1; height: Theme.paddingLarge }
        }

        section.property: "section_key"
        section.delegate: SectionHeader {
            // getDateSectionKey returns a stable key ("today", "month:2026-11"); the host maps
            // it to a translated header. Claude Generated
            text: labelHost && labelHost.sectionLabel ? labelHost.sectionLabel(section) : section
        }

        delegate: ListItem {
            width: listView.width
            contentHeight: Theme.itemSizeMedium

            // app.openChat: keep generating, reuses a run that is still answering. Claude Generated
            onClicked: app.openChat({
                "conversationId": model.id,
                "conversationName": model.name
            })

            Column {
                anchors.left: parent.left
                anchors.leftMargin: Theme.horizontalPageMargin
                anchors.right: runBadge.left
                anchors.rightMargin: Theme.paddingMedium
                anchors.verticalCenter: parent.verticalCenter

                Label {
                    width: parent.width
                    text: Qt.formatDateTime(new Date(model.last_activity), "dd.MM.yyyy hh:mm")
                    font.pixelSize: Theme.fontSizeSmall
                    color: highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    visible: !!model.last_provider && !!model.last_model
                    width: parent.width
                    text: {
                        if (model.last_provider && model.last_model) {
                            var alias = LLMApi.getProviderAlias(model.last_provider);
                            return (alias ? alias.name : model.last_provider) + " (" + model.last_model + ")";
                        }
                        return "";
                    }
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.highlightColor
                    elide: Text.ElideRight
                }
            }

            Rectangle {
                id: runBadge
                visible: model.message_count > 0
                anchors.right: parent.right
                anchors.rightMargin: Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(Theme.iconSizeSmall, badgeLabel.implicitWidth + Theme.paddingSmall * 2)
                height: Theme.iconSizeSmall
                radius: height / 2
                color: Theme.rgba(Theme.highlightBackgroundColor, 0.6)
                Label {
                    id: badgeLabel
                    anchors.centerIn: parent
                    text: model.message_count
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.highlightColor
                }
            }

            menu: ContextMenu {
                MenuItem {
                    text: qsTr("Delete")
                    onClicked: {
                        var listItem = parent.parent.parent;
                        // Capture the id now: the delegate's model may be gone when the
                        // remorse timer fires. Claude Generated
                        var rowId = model.id;
                        listItem.remorseAction(qsTr("Deleting run"), function() {
                            app.cancelChat(rowId);   // an answer still running there stops first
                            app.database.deleteConversation(rowId);
                            reload();
                        });
                    }
                }
            }
        }

        ViewPlaceholder {
            enabled: runsModel.count === 0
            text: qsTr("No runs yet")
            hintText: qsTr("Pull down and tap 'Run now' to start")
        }

        VerticalScrollDecorator {}
    }
}
