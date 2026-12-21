// Copyright (C) 2024 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// The Chats tab: the conversation list plus the New Chat / Describe / Translate actions.
// Root is an Item, not a Page, because it lives inside the tab host's SlideshowView; the
// host (ConversationListPage) keeps all the shared plumbing and this reaches it via
// hostPage. Claude Generated.

import QtQuick 2.0
import Sailfish.Silica 1.0
import Nemo.Configuration 1.0
import "../js/LLMApi.js" as LLMApi
import "../js/DebugLogger.js" as DebugLogger
import "../js/DateUtils.js" as DateUtils

Item {
    id: chatsTab
    anchors.fill: parent

    property var hostPage: null
    // Read by the host's updateCoverStatistics() - the cover count is "visible chats".
    property alias count: conversationList.count

    // View filter, not a preference: task runs are hidden from the chat list by default.
    ConfigurationValue {
        id: showTaskRunsConfig
        key: "/SailorAI/show_task_runs"
        defaultValue: false
        onValueChanged: loadConversations()
    }
    property bool showTaskRuns: showTaskRunsConfig.value === true || showTaskRunsConfig.value === "true"

    function loadConversations() {
        conversationList.clear();
        var conversations = app.database.loadConversations(showTaskRuns);
        for (var i = 0; i < conversations.length; i++) {
            var c = conversations[i];
            c.section_key = DateUtils.getDateSectionKey(c.last_activity);
            conversationList.append(c);
        }
        DebugLogger.logInfo("ChatsTab", "Loaded " + conversations.length + " conversations (showTaskRuns=" + showTaskRuns + ")");
        if (hostPage) hostPage.updateCoverStatistics();
    }

    function deleteConversation(conversationId) {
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
                text: showTaskRuns ? qsTr("Hide task runs") : qsTr("Show task runs")
                onClicked: showTaskRunsConfig.value = !showTaskRuns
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
        }

        section.property: "section_key"
        section.delegate: SectionHeader {
            text: hostPage ? hostPage.sectionLabel(section) : section
        }

        delegate: ListItem {
            width: listView.width
            contentHeight: Theme.itemSizeLarge

            onClicked: {
                pageStack.push(Qt.resolvedUrl("ChatPage.qml"), {
                    "conversationId": model.id,
                    "conversationName": model.name
                });
            }

            Column {
                anchors.left: parent.left
                anchors.leftMargin: Theme.horizontalPageMargin
                anchors.right: messageCountBadge.left
                anchors.rightMargin: Theme.paddingMedium
                anchors.verticalCenter: parent.verticalCenter
                spacing: Theme.paddingSmall

                Label {
                    // A visible task-run marker, so showing runs does not look like an
                    // unexplained pile of new rows. Claude Generated
                    text: (model.kind === "task" ? "⟳ " : "")
                          + (model.name && hostPage ? hostPage.displayConversationName(model.name) : qsTr("Conversation %1").arg(model.id))
                    width: parent.width
                    font.pixelSize: Theme.fontSizeMedium
                    color: model.kind === "task" ? Theme.secondaryHighlightColor : Theme.primaryColor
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

            Rectangle {
                id: messageCountBadge
                visible: model.message_count > 0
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
            enabled: conversationList.count === 0 && app.hasActiveProviders
            text: qsTr("No chats yet")
            hintText: qsTr("Tap 'New Chat' to start")
        }

        VerticalScrollDecorator {}
    }

    Component.onCompleted: loadConversations()
}
