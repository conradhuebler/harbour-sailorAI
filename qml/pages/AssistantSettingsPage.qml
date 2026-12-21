// Copyright (C) 2025 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Assistant settings: what the assistant may read (calendar, mail, chat history, folders),
// and what it remembers (notes, previous-day summary). Compaction moved to Settings -> Chat.
// Moved out of SettingsPage.qml (UX_REVIEW F6, F8, section 4); every ConfigurationValue key
// and default is unchanged. Reached from Settings, the Assistant tab's Sources row and its
// pulley. Claude Generated.

import QtQuick 2.0
import Sailfish.Silica 1.0
import Nemo.Configuration 1.0
import "../js/LLMApi.js" as LLMApi

Page {
    id: page

    ConfigurationValue { id: assistantChatsConfig; key: "/SailorAI/assistant_chats_enabled"; defaultValue: false }
    ConfigurationValue { id: assistantMailConfig; key: "/SailorAI/assistant_mail_enabled"; defaultValue: false }
    ConfigurationValue { id: assistantCalendarConfig; key: "/SailorAI/assistant_calendar_enabled"; defaultValue: false }
    ConfigurationValue { id: assistantCalendarWriteConfig; key: "/SailorAI/assistant_calendar_write"; defaultValue: false }
    // To-do list (docs/ASSISTANT.md "To-dos"), on by default. Claude Generated
    ConfigurationValue { id: assistantTodosConfig; key: "/SailorAI/assistant_todos_enabled"; defaultValue: true }
    // The previous-day summary. Compaction of long conversations is no longer an assistant
    // setting: it applies to every chat (switch in Settings -> Chat, window per provider;
    // docs/ASSISTANT.md "Compaction"). Claude Generated
    ConfigurationValue { id: assistantCarryOverConfig; key: "/SailorAI/assistant_carry_over"; defaultValue: true }
    // Read only here, for the state lines of the Folders and Notes rows (same keys and
    // defaults as AssistantFoldersPage / AssistantMemoryPage / ChatPage)
    ConfigurationValue { id: foldersConfig; key: "/SailorAI/assistant_folders"; defaultValue: "" }
    ConfigurationValue { id: legacyEnabled; key: "/SailorAI/nextcloud_enabled"; defaultValue: false }
    ConfigurationValue { id: legacyServer; key: "/SailorAI/nextcloud_server"; defaultValue: "" }
    ConfigurationValue { id: legacyUser; key: "/SailorAI/nextcloud_user"; defaultValue: "" }
    ConfigurationValue { id: legacyPassword; key: "/SailorAI/nextcloud_app_password"; defaultValue: "" }
    ConfigurationValue { id: legacyRoot; key: "/SailorAI/nextcloud_root"; defaultValue: "" }
    ConfigurationValue { id: legacyWrite; key: "/SailorAI/nextcloud_write_allowed"; defaultValue: false }
    ConfigurationValue { id: memoryConfig; key: "/SailorAI/assistant_memory"; defaultValue: "" }

    function isOn(v) { return v === true || v === "true" }

    // The folders the assistant can really use (enabled and complete), as ChatPage computes
    // them. Bound to the config values, so the row updates when coming back. Claude Generated
    readonly property var usableFolders: LLMApi.usableFolders(LLMApi.parseAssistantFolders(foldersConfig.value, {
        enabled: isOn(legacyEnabled.value), server: legacyServer.value, user: legacyUser.value,
        password: legacyPassword.value, root: legacyRoot.value, writeAllowed: isOn(legacyWrite.value)
    }))
    readonly property var notes: LLMApi.parseMemory(memoryConfig.value)

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingSmall

            PageHeader { title: qsTr("Assistant") }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WordWrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryHighlightColor
                text: qsTr("Everything the assistant reads is sent to the AI provider of the chat. It is used only in the Assistant tab.")
            }

            SectionHeader { text: qsTr("What the assistant may read") }

            TextSwitch {
                id: assistantCalendarSwitch
                text: qsTr("Calendar access")
                description: qsTr("The assistant may look up events in your Sailfish calendar, including synced accounts.")
                checked: isOn(assistantCalendarConfig.value)
                onClicked: assistantCalendarConfig.value = checked
            }

            TextSwitch {
                text: qsTr("Allow creating events")
                description: qsTr("Off by default. When on, the assistant may add new events to your default calendar.")
                enabled: assistantCalendarSwitch.checked
                checked: isOn(assistantCalendarWriteConfig.value)
                onClicked: assistantCalendarWriteConfig.value = checked
            }

            TextSwitch {
                text: qsTr("Mail access")
                description: qsTr("All accounts in the Sailfish mail app. Read only.")
                checked: isOn(assistantMailConfig.value)
                onClicked: assistantMailConfig.value = checked
            }

            TextSwitch {
                text: qsTr("Chat history access")
                description: qsTr("Earlier chats in this app (assistant days and normal chats, not task runs). Read only.")
                checked: isOn(assistantChatsConfig.value)
                onClicked: assistantChatsConfig.value = checked
            }

            // Claude Generated
            TextSwitch {
                text: qsTr("To-do list")
                description: qsTr("The assistant can read your to-dos and add new ones. It can only suggest that something is done.")
                checked: isOn(assistantTodosConfig.value)
                onClicked: assistantTodosConfig.value = checked
            }

            BackgroundItem {
                id: foldersRow
                width: parent.width
                height: Theme.itemSizeMedium
                onClicked: pageStack.push(Qt.resolvedUrl("AssistantFoldersPage.qml"))

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: Theme.horizontalPageMargin
                    anchors.right: foldersArrow.left
                    anchors.rightMargin: Theme.paddingMedium

                    Label {
                        width: parent.width
                        truncationMode: TruncationMode.Fade
                        color: foldersRow.highlighted ? Theme.highlightColor : Theme.primaryColor
                        text: qsTr("Folders")
                    }
                    Label {
                        width: parent.width
                        truncationMode: TruncationMode.Fade
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: Theme.secondaryColor
                        text: page.usableFolders.length > 0
                              ? qsTr("%n folder(s) available", "", page.usableFolders.length)
                              : qsTr("None yet. Device or Nextcloud folders.")
                    }
                }
                Image {
                    id: foldersArrow
                    anchors.right: parent.right
                    anchors.rightMargin: Theme.horizontalPageMargin
                    anchors.verticalCenter: parent.verticalCenter
                    source: "image://theme/icon-m-right?" + (foldersRow.highlighted ? Theme.highlightColor : Theme.primaryColor)
                }
            }

            SectionHeader { text: qsTr("What it remembers") }

            BackgroundItem {
                id: notesRow
                width: parent.width
                height: Theme.itemSizeMedium
                onClicked: pageStack.push(Qt.resolvedUrl("AssistantMemoryPage.qml"))

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: Theme.horizontalPageMargin
                    anchors.right: notesArrow.left
                    anchors.rightMargin: Theme.paddingMedium

                    Label {
                        width: parent.width
                        truncationMode: TruncationMode.Fade
                        color: notesRow.highlighted ? Theme.highlightColor : Theme.primaryColor
                        text: qsTr("Notes")
                    }
                    Label {
                        width: parent.width
                        truncationMode: TruncationMode.Fade
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: Theme.secondaryColor
                        text: qsTr("%n note(s)", "", page.notes.length) + " · "
                              + qsTr("%1 of %2 characters").arg(LLMApi.memoryTotalChars(page.notes)).arg(LLMApi.MEMORY_MAX_TOTAL)
                    }
                }
                Image {
                    id: notesArrow
                    anchors.right: parent.right
                    anchors.rightMargin: Theme.horizontalPageMargin
                    anchors.verticalCenter: parent.verticalCenter
                    source: "image://theme/icon-m-right?" + (notesRow.highlighted ? Theme.highlightColor : Theme.primaryColor)
                }
            }

            TextSwitch {
                text: qsTr("Summary of the previous day")
                description: qsTr("Today's assistant chat starts with a short summary of the last earlier day, made once by the chat's model.")
                checked: isOn(assistantCarryOverConfig.value)
                onClicked: assistantCarryOverConfig.value = checked
            }

            Item { width: parent.width; height: Theme.paddingLarge }
        }

        VerticalScrollDecorator {}
    }
}
