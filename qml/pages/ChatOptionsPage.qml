// Copyright (C) 2024 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Chat options (docs/UX_REVIEW.md F3): the toggles that used to be unlabeled icons in the
// chat's input row, as labelled switches. Each description says what the switch changes: this
// chat (or this task run) only, or all chats. The state lives in ChatPage (chatPage), which also
// applies the change, so the existing rules stay in one place (run-local web overrides in a task
// run, Markdown as a per-session override, date/time and web toggles as app-wide settings).
// "Folder access" (normal chats only, per chat, default off; docs/ASSISTANT.md "Folders in normal
// chats") lets the model use the folder tools on all or some of the assistant folders.
// Claude Generated.

import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"
import "../js/DebugLogger.js" as DebugLogger
import "../js/LLMApi.js" as LLMApi

Page {
    id: optionsPage

    allowedOrientations: Orientation.All

    // The ChatPage these options belong to (set by the push)
    property var chatPage: null

    // Usable assistant folders (Settings → Assistant → Folders); refreshed when the page comes
    // back to the front (e.g. after setting folders up). Claude Generated
    property var folders: []
    readonly property bool folderAccessOn: !!chatPage && chatPage.folderAccessOn
    readonly property bool folderSelectionMode: folderAccessOn && chatPage.chatFolderAccess.all !== true

    function reloadFolders() {
        folders = chatPage ? chatPage.usableAssistantFolders(false) : []
    }

    // Claude Generated: one folder ticked or unticked in "Selected folders"
    function setFolderChosen(key, on) {
        var ids = (chatPage.chatFolderAccess && chatPage.chatFolderAccess.ids) ? chatPage.chatFolderAccess.ids.slice() : []
        var at = ids.indexOf(key)
        if (on && at < 0) ids.push(key)
        if (!on && at >= 0) ids.splice(at, 1)
        chatPage.setFolderAccess({ all: false, ids: ids })
    }

    // Claude Generated: "All folders" / "Selected folders"; the selection starts with every
    // folder ticked, so switching changes nothing until a folder is unticked
    function setFolderMode(all) {
        if (all) chatPage.setFolderAccess({ all: true, ids: [] })
        else chatPage.setFolderAccess({ all: false, ids: folders.map(function(f) { return LLMApi.chatFolderKey(f) }) })
    }

    onStatusChanged: if (status === PageStatus.Active) reloadFolders()

    Component.onCompleted: {
        if (!chatPage) DebugLogger.logError("ChatOptionsPage", "Opened without a chat page")
        else DebugLogger.logInfo("ChatOptionsPage", "Opened: webSearch=" + chatPage.webSearchEnabled + " (local=" + chatPage.webSearchIsLocal
                                 + "), autoFetch=" + chatPage.autoWebFetch + ", markdown=" + chatPage.markdownRenderingEnabled
                                 + ", dateTime=" + chatPage.includeDateTimeInSystemPrompt
                                 + ", folderAccess=" + chatPage.folderAccessOn)
        reloadFolders()
    }

    // Counter and timing of the hint under "Folder access" (CLAUDE.md "Hints"); the text is a
    // Label in the form below. Stays while the page is in front. Claude Generated
    AppHint {
        id: folderAccessHint
        hintName: "chat_folder_access"
        overlay: false
        duration: 0
        when: optionsPage.status === PageStatus.Active && !!optionsPage.chatPage && !optionsPage.chatPage.assistantMode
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

            // Claude Generated: landscape: the form keeps a readable width, centred; the header
            // stays full width (CLAUDE.md "Orientation")
            Column {
                width: Math.min(parent.width, app.contentMaxWidth)
                anchors.horizontalCenter: parent.horizontalCenter

                // Economy mode of the on-device server (docs/LOCAL_MODEL.md). Claude Generated
                Label {
                    visible: !!chatPage && chatPage.localOptions.economy
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    wrapMode: Text.WordWrap
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.highlightColor
                    text: chatPage && chatPage.noTools
                          ? qsTr("Economy mode of this provider: no tools are sent (no web, no folders). Change it in the provider's settings.")
                          : qsTr("Economy mode of this provider: each tool that is switched on makes the first answer slower.")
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

                // Folder access (normal chats; the assistant has its own sources). Claude Generated
                SectionHeader {
                    visible: !!chatPage && !chatPage.assistantMode
                    text: qsTr("Files")
                }

                TextSwitch {
                    id: folderAccessSwitch
                    visible: !!chatPage && !chatPage.assistantMode
                    automaticCheck: false
                    enabled: !!chatPage && !chatPage.noTools && (optionsPage.folders.length > 0 || optionsPage.folderAccessOn)
                    checked: optionsPage.folderAccessOn
                    text: qsTr("Folder access")
                    description: optionsPage.folders.length > 0
                                 ? qsTr("The model may list, read and search the chosen folders, and create files in Nextcloud folders that allow writing, when you ask for it. Each access is shown in the chat. Applies to this chat only; new chats start without it.")
                                 : qsTr("No folders are set up yet. Add device or Nextcloud folders in Settings → Assistant → Folders.")
                    onClicked: chatPage.setFolderAccess(checked ? null : { all: true, ids: [] })
                }

                // Hint "chat_folder_access": one line under the switch, the first two times this
                // page opens in a normal chat; part of the form, so it covers nothing. Claude Generated
                Label {
                    visible: folderAccessHint.showing && folderAccessSwitch.visible
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    height: visible ? implicitHeight + Theme.paddingMedium : 0
                    wrapMode: Text.WordWrap
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.highlightColor
                    text: qsTr("This chat can read your folders. It stays off until you switch it on here.")
                }

                Button {
                    visible: !!chatPage && !chatPage.assistantMode && optionsPage.folders.length === 0
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: qsTr("Set up folders")
                    onClicked: pageStack.push(Qt.resolvedUrl("AssistantFoldersPage.qml"))
                }

                ComboBox {
                    id: folderModeBox
                    visible: optionsPage.folderAccessOn && optionsPage.folders.length > 0
                    label: qsTr("Folders")
                    currentIndex: optionsPage.folderSelectionMode ? 1 : 0
                    menu: ContextMenu {
                        MenuItem {
                            text: qsTr("All folders")
                            onClicked: optionsPage.setFolderMode(true)
                        }
                        MenuItem {
                            text: qsTr("Selected folders")
                            onClicked: optionsPage.setFolderMode(false)
                        }
                    }
                }

                Repeater {
                    model: optionsPage.folderSelectionMode ? optionsPage.folders : []
                    delegate: TextSwitch {
                        readonly property string folderKey: LLMApi.chatFolderKey(modelData)
                        automaticCheck: false
                        checked: !!chatPage && !!chatPage.chatFolderAccess && !!chatPage.chatFolderAccess.ids
                                 && chatPage.chatFolderAccess.ids.indexOf(folderKey) >= 0
                        text: modelData.name
                        description: modelData.type === "nextcloud"
                                     ? (modelData.writeAllowed === true ? qsTr("Nextcloud, may create files") : qsTr("Nextcloud, read only"))
                                     : qsTr("Device, read only")
                        onClicked: optionsPage.setFolderChosen(folderKey, !checked)
                    }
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
}
