// Copyright (C) 2024 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Chat options (docs/UX_REVIEW.md F3): the four toggles that used to be unlabeled icons in the
// chat's input row, as labelled switches. Each description says what the switch changes: this
// chat (or this task run) only, or all chats. The state lives in ChatPage (chatPage), which also
// applies the change, so the existing rules stay in one place (run-local web overrides in a task
// run, Markdown as a per-session override, date/time and web toggles as app-wide settings).
// Claude Generated.

import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/DebugLogger.js" as DebugLogger

Page {
    id: optionsPage

    allowedOrientations: Orientation.All

    // The ChatPage these options belong to (set by the push)
    property var chatPage: null

    Component.onCompleted: {
        if (!chatPage) DebugLogger.logError("ChatOptionsPage", "Opened without a chat page")
        else DebugLogger.logInfo("ChatOptionsPage", "Opened: webSearch=" + chatPage.webSearchEnabled + " (local=" + chatPage.webSearchIsLocal
                                 + "), autoFetch=" + chatPage.autoWebFetch + ", markdown=" + chatPage.markdownRenderingEnabled
                                 + ", dateTime=" + chatPage.includeDateTimeInSystemPrompt)
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        VerticalScrollDecorator {}

        Column {
            id: column
            width: parent.width

            PageHeader {
                title: qsTr("Chat options")
            }

            SectionHeader {
                visible: webSearchSwitch.visible || autoFetchSwitch.visible
                text: qsTr("Web")
            }

            TextSwitch {
                id: webSearchSwitch
                visible: !!chatPage && chatPage.currentAliasSupportsWebTools
                automaticCheck: false
                checked: !!chatPage && chatPage.webSearchEnabled
                text: qsTr("Web search")
                description: chatPage && chatPage.webSearchIsLocal
                             ? qsTr("The model may search the web. Applies to this task run only.")
                             : qsTr("The model may search the web. Applies to all chats.")
                onClicked: chatPage.setWebSearch(!checked)
            }

            TextSwitch {
                id: autoFetchSwitch
                visible: !!chatPage && chatPage.currentAliasSupportsWebFetch
                automaticCheck: false
                checked: !!chatPage && chatPage.autoWebFetch
                text: qsTr("Read linked pages automatically")
                description: chatPage && chatPage.autoFetchIsLocal
                             ? qsTr("Links in your message and the top search results are read in full before the answer. Applies to this task run only.")
                             : qsTr("Links in your message and the top search results are read in full before the answer. Applies to all chats.")
                onClicked: chatPage.setAutoWebFetch(!checked)
            }

            SectionHeader {
                text: qsTr("Display and context")
            }

            TextSwitch {
                id: markdownSwitch
                automaticCheck: false
                checked: !!chatPage && chatPage.markdownRenderingEnabled
                text: qsTr("Formatted text (Markdown)")
                description: qsTr("Shows headings, lists, tables and code formatted. Applies to this chat only, until you leave it.")
                onClicked: chatPage.setMarkdownRendering(!checked)
            }

            TextSwitch {
                id: dateTimeSwitch
                automaticCheck: false
                // The assistant always gets the date and time; the switch has no effect there
                enabled: !!chatPage && !chatPage.assistantMode
                checked: !!chatPage && (chatPage.assistantMode || chatPage.includeDateTimeInSystemPrompt)
                text: qsTr("Tell the model the date and time")
                description: chatPage && chatPage.assistantMode
                             ? qsTr("The assistant always gets the current date and time.")
                             : qsTr("Adds the current date and time to every request. Applies to all chats.")
                onClicked: chatPage.setIncludeDateTime(!checked)
            }
        }
    }
}
