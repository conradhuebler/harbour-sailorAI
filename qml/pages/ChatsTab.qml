// Copyright (C) 2024 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// The Chats tab: the conversation list plus the New Chat / Describe / Translate actions.
// Root is an Item, not a Page, because it lives inside the tab host's SlideshowView; the
// host (ConversationListPage) keeps all the shared plumbing and this reaches it via
// hostPage. Claude Generated.

import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../js/LLMApi.js" as LLMApi
import "../js/DebugLogger.js" as DebugLogger
import "../js/DateUtils.js" as DateUtils

Item {
    id: chatsTab
    anchors.fill: parent

    property var hostPage: null
    // Rows shown (after the filter) and all rows of the chat list. The host's
    // updateCoverStatistics() reads totalCount, so the cover counts every chat. Claude Generated
    property alias count: conversationList.count
    property int totalCount: 0
    // Task runs among all rows; the filter entry in the pulley is offered only when > 0
    property int taskRunCount: 0

    // View filter "only task runs" (pulley). Runs of normal tasks are ordinary chats in this list
    // (label "Task: <name>"); the filter hides everything else. Not persisted: the app always
    // starts with all chats. Claude Generated
    property bool onlyTaskRuns: false
    onOnlyTaskRunsChanged: loadConversations()

    function loadConversations() {
        conversationList.clear();
        var conversations = app.database.loadConversations();
        var runs = 0;
        for (var i = 0; i < conversations.length; i++) {
            var c = conversations[i];
            // A string in every row, so the ListModel role keeps one type (kind is NULL for old rows)
            c.kind = c.kind || "";
            var isRun = c.kind === "task";
            if (isRun) runs++;
            if (onlyTaskRuns && !isRun) continue;
            c.section_key = DateUtils.getDateSectionKey(c.last_activity);
            conversationList.append(c);
        }
        totalCount = conversations.length;
        taskRunCount = runs;
        DebugLogger.logInfo("ChatsTab", "Loaded " + conversations.length + " conversations, " + runs
                            + " task runs, shown " + conversationList.count + " (onlyTaskRuns=" + onlyTaskRuns + ")");
        if (hostPage) hostPage.updateCoverStatistics();
    }

    function deleteConversation(conversationId) {
        // Keep generating: an answer still running in this chat is stopped first, so its page
        // does not save into a deleted conversation. Claude Generated
        app.cancelChat(conversationId);
        if (app.database.deleteConversation(conversationId)) {
            DebugLogger.logInfo("ChatsTab", "Deleted conversation: " + conversationId);
            loadConversations();
        } else {
            DebugLogger.logError("ChatsTab", "Failed to delete conversation: " + conversationId);
        }
    }

    ListModel { id: conversationList }

    // Read by the host to move its tab strip with this list (UX_REVIEW F1). Claude Generated
    property alias flickable: listView

    SilicaListView {
        id: listView
        anchors.fill: parent
        model: conversationList

        // Only this tab's entries; About moved into Settings (UX_REVIEW F7). "New chat with
        // model..." makes the long-press on New Chat visible. Claude Generated
        PullDownMenu {
            MenuItem {
                text: qsTr("Settings")
                onClicked: pageStack.push(Qt.resolvedUrl("SettingsPage.qml"))
            }
            MenuItem {
                text: qsTr("Tasks")
                onClicked: if (hostPage) hostPage.openTasks()
            }
            MenuItem {
                visible: chatsTab.onlyTaskRuns || chatsTab.taskRunCount > 0
                text: chatsTab.onlyTaskRuns ? qsTr("Show all chats") : qsTr("Show only task runs")
                onClicked: chatsTab.onlyTaskRuns = !chatsTab.onlyTaskRuns
            }
            MenuItem {
                visible: app.hasActiveProviders
                text: qsTr("New chat with model…")
                onClicked: hostPage.openModelPickerForNewChat()
            }
        }

        header: Column {
            width: listView.width

            // Room for the host's tab strip, which floats above the list and replaces the
            // PageHeader (UX_REVIEW F1). Claude Generated
            Item { width: 1; height: hostPage ? hostPage.tabBarHeight : Theme.itemSizeLarge }

            // First start without a usable provider (UX_REVIEW F2): say why nothing works
            // and lead to Settings, instead of three disabled buttons. Claude Generated
            Column {
                visible: !app.hasActiveProviders
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                spacing: Theme.paddingLarge

                Item { width: 1; height: Theme.paddingLarge }
                Label {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    horizontalAlignment: Text.AlignHCenter
                    font.pixelSize: Theme.fontSizeLarge
                    color: Theme.highlightColor
                    text: qsTr("No AI provider set up yet")
                }
                Label {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    horizontalAlignment: Text.AlignHCenter
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.secondaryHighlightColor
                    text: qsTr("To chat, add a provider with its API key (or a local Ollama server) in Settings.")
                }
                Button {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: qsTr("Open Settings")
                    onClicked: pageStack.push(Qt.resolvedUrl("SettingsPage.qml"))
                }
                Item { width: 1; height: Theme.paddingSmall }
            }

            Row {
                visible: app.hasActiveProviders
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Theme.itemSizeMedium

                Column {
                    spacing: Theme.paddingSmall
                    IconButton {
                        anchors.horizontalCenter: parent.horizontalCenter
                        icon.source: "image://theme/icon-m-chat"
                        enabled: app.hasActiveProviders
                        onClicked: hostPage.newConversation()
                        onPressAndHold: hostPage.openModelPickerForNewChat()
                    }
                    Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: qsTr("New Chat")
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: app.hasActiveProviders ? Theme.primaryColor : Theme.secondaryColor
                    }
                }

                Column {
                    spacing: Theme.paddingSmall
                    IconButton {
                        anchors.horizontalCenter: parent.horizontalCenter
                        icon.source: "image://theme/icon-m-camera"
                        enabled: app.hasActiveProviders
                        onClicked: hostPage.openPhotoAction(
                            qsTr("Please describe this photo in %1.").arg(Qt.locale().nativeLanguageName),
                            "Describe photo")
                    }
                    Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: qsTr("Describe")
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: app.hasActiveProviders ? Theme.primaryColor : Theme.secondaryColor
                    }
                }

                Column {
                    spacing: Theme.paddingSmall
                    IconButton {
                        anchors.horizontalCenter: parent.horizontalCenter
                        icon.source: "image://theme/icon-m-region"
                        enabled: app.hasActiveProviders
                        onClicked: hostPage.openPhotoAction(
                            qsTr("Please translate all text visible in this photo to %1.").arg(Qt.locale().nativeLanguageName),
                            "Translate photo")
                    }
                    Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: qsTr("Translate")
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: app.hasActiveProviders ? Theme.primaryColor : Theme.secondaryColor
                    }
                }
            }

            // Gap between the action buttons and the first conversation row.
            Item { width: 1; height: Theme.paddingLarge }

            // While the filter is on, say so; a tap shows all chats again. Claude Generated
            BackgroundItem {
                id: filterRow
                visible: chatsTab.onlyTaskRuns
                width: parent.width
                height: visible ? Theme.itemSizeSmall : 0
                onClicked: chatsTab.onlyTaskRuns = false

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    truncationMode: TruncationMode.Fade
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.highlightColor
                    text: qsTr("Only task runs. Tap to show all chats.")
                }
            }
        }

        section.property: "section_key"
        section.delegate: SectionHeader {
            text: hostPage ? hostPage.sectionLabel(section) : section
        }

        delegate: ListItem {
            width: listView.width
            contentHeight: Math.max(Theme.itemSizeLarge, rowColumn.height + 2 * Theme.paddingMedium)

            // Keep generating (Claude Generated): an answer is still running in this chat (its
            // page was left while generating). app.chatPagesRevision makes the binding follow
            // starts and ends.
            readonly property bool answerRunning: app.chatPagesRevision >= 0 && app.isChatGenerating(model.id)

            // app.openChat: shows the live page again while its answer runs. Claude Generated
            onClicked: {
                app.openChat({
                    "conversationId": model.id,
                    "conversationName": model.name
                });
            }

            Column {
                id: rowColumn
                anchors.left: parent.left
                anchors.leftMargin: Theme.horizontalPageMargin
                anchors.right: messageCountBadge.left
                anchors.rightMargin: Theme.paddingMedium
                anchors.verticalCenter: parent.verticalCenter
                spacing: Theme.paddingSmall

                // A task run is an ordinary chat with this small label (the task's current
                // name; a run of a since-deleted task has lost its tag and shows none). Claude Generated
                Label {
                    visible: model.kind === "task"
                    width: parent.width
                    truncationMode: TruncationMode.Fade
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryHighlightColor
                    text: qsTr("Task: %1").arg(model.task_name || "")
                }

                Label {
                    text: model.name && hostPage ? hostPage.displayConversationName(model.name) : qsTr("Conversation %1").arg(model.id)
                    width: parent.width
                    font.pixelSize: Theme.fontSizeMedium
                    color: Theme.primaryColor
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }

                Row {
                    width: parent.width
                    spacing: Theme.paddingMedium

                    Label {
                        id: timespanLabel
                        text: hostPage ? hostPage.formatConversationTimespan(model.first_activity, model.last_activity) : ""
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: Theme.secondaryColor
                    }

                    Label {
                        visible: !!model.last_provider && !!model.last_model
                        text: {
                            if (model.last_provider && model.last_model) {
                                var alias = LLMApi.getProviderAlias(model.last_provider);
                                var providerName = alias ? alias.name : model.last_provider;
                                return providerName + " (" + model.last_model + ")";
                            }
                            return "";
                        }
                        // A width, so a long model name fades instead of running off (F15)
                        width: parent.width - timespanLabel.width - parent.spacing
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: Theme.highlightColor
                        truncationMode: TruncationMode.Fade
                    }
                }
            }

            BusyIndicator {
                anchors.centerIn: messageCountBadge
                size: BusyIndicatorSize.ExtraSmall
                visible: answerRunning
                running: visible
            }

            Rectangle {
                id: messageCountBadge
                visible: !answerRunning && model.message_count > 0
                anchors.right: parent.right
                anchors.rightMargin: Theme.horizontalPageMargin
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(Theme.iconSizeSmall, countLabel.implicitWidth + Theme.paddingSmall * 2)
                height: Theme.iconSizeSmall
                radius: height / 2
                color: Theme.rgba(Theme.highlightBackgroundColor, 0.6)

                Label {
                    id: countLabel
                    anchors.centerIn: parent
                    text: model.message_count
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.highlightColor
                }
            }

            menu: ContextMenu {
                // Keep generating: stop the answer that still runs in this chat. Claude Generated
                MenuItem {
                    visible: answerRunning
                    text: qsTr("Cancel answer")
                    onClicked: app.cancelChat(model.id)
                }
                MenuItem {
                    text: qsTr("Rename")
                    onClicked: {
                        var dialog = pageStack.push(Qt.resolvedUrl("../dialogs/RenameDialog.qml"), {
                            "originalName": model.name || qsTr("Conversation %1").arg(model.id)
                        });
                        var rowId = model.id;
                        dialog.accepted.connect(function() {
                            if (app.database.updateConversationName(rowId, dialog.newName)) {
                                loadConversations();
                            }
                        });
                    }
                }
                MenuItem {
                    text: qsTr("Delete")
                    onClicked: {
                        var listItem = parent.parent.parent;
                        var rowId = model.id;
                        listItem.remorseAction(qsTr("Deleting chat"), function() {
                            deleteConversation(rowId);
                        });
                    }
                }
                MenuItem {
                    text: qsTr("Export")
                    onClicked: {
                        var displayName = model.name ? hostPage.displayConversationName(model.name) : qsTr("Conversation %1").arg(model.id)
                        pageStack.push(Qt.resolvedUrl("../dialogs/ExportDialog.qml"), {
                            "conversationId": model.id,
                            "conversationName": displayName
                        })
                    }
                }
            }
        }

        ViewPlaceholder {
            enabled: conversationList.count === 0 && app.hasActiveProviders && !chatsTab.onlyTaskRuns
            text: qsTr("No chats yet")
            hintText: qsTr("Tap 'New Chat' to start")
        }

        VerticalScrollDecorator {}
    }

    Component.onCompleted: loadConversations()

    // Hint "chats_pulley" (CLAUDE.md "Hints"): the pull-down menu peeks out once and a line says
    // what is in it. Comes after the host's tab swipe hint. PulleyAnimationHint is a MouseArea that
    // peeks the menu when tapped; here it has no size (it must not take taps) and is "tapped" by
    // emitting its signal. Only when the list is at its top (the hint checks that itself).
    // Claude Generated
    AppHint {
        id: pulleyHint
        anchors.fill: parent
        hintName: "chats_pulley"
        when: !!chatsTab.hostPage && chatsTab.hostPage.status === PageStatus.Active
              && chatsTab.hostPage.currentTab === chatsTab && !chatsTab.hostPage.tabSwipeHintBusy
        text: qsTr("Pull down for settings and new chat options")
        gesture: Component {
            Item {
                PulleyAnimationHint {
                    width: 0
                    height: 0
                    flickable: listView
                    Component.onCompleted: if (menu && menu.enabled && menu.visible) clicked(null)
                }
            }
        }
    }
}
