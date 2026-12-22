// Copyright (C) 2025 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Assistant settings: what the assistant may read (calendar, mail, chat history, to-dos; folders are in Settings -> Folders),
// and what it remembers (notes, previous-day summary). Compaction moved to Settings -> Chat.
// Moved out of SettingsPage.qml (UX_REVIEW F6, F8, section 4); every ConfigurationValue key
// and default is unchanged. Reached from Settings, the Assistant tab's Sources row and its
// pulley. Claude Generated.

import QtQuick 2.0
import Sailfish.Silica 1.0
import Nemo.Configuration 1.0
import "../js/LLMApi.js" as LLMApi
import "../components"

Page {
    id: page

    // Claude Generated: every page follows the device orientation (CLAUDE.md "Orientation")
    allowedOrientations: Orientation.All

    ConfigurationValue { id: assistantChatsConfig; key: "/SailorAI/assistant_chats_enabled"; defaultValue: false }
    ConfigurationValue { id: assistantMailConfig; key: "/SailorAI/assistant_mail_enabled"; defaultValue: false }
    ConfigurationValue { id: assistantCalendarConfig; key: "/SailorAI/assistant_calendar_enabled"; defaultValue: false }
    ConfigurationValue { id: assistantCalendarWriteConfig; key: "/SailorAI/assistant_calendar_write"; defaultValue: false }
    // The one calendar new events go into (uid, "" = none) and its name as a display cache. Claude Generated
    ConfigurationValue { id: calendarNotebookConfig; key: "/SailorAI/assistant_calendar_write_notebook"; defaultValue: "" }
    ConfigurationValue { id: calendarNotebookNameConfig; key: "/SailorAI/assistant_calendar_write_notebook_name"; defaultValue: "" }
    // "Ask before adding events" (docs/ASSISTANT.md "Action levels and proposal cards"), default off. Claude Generated
    ConfigurationValue { id: calendarAskConfig; key: "/SailorAI/assistant_calendar_ask"; defaultValue: false }
    // Claude Generated: calendar_update / calendar_delete (docs/ASSISTANT.md "Changing and deleting events")
    ConfigurationValue { id: calendarModifyConfig; key: "/SailorAI/assistant_calendar_modify"; defaultValue: false }
    // To-do list (docs/ASSISTANT.md "To-dos"), on by default. Claude Generated
    ConfigurationValue { id: assistantTodosConfig; key: "/SailorAI/assistant_todos_enabled"; defaultValue: true }
    // The previous-day summary. Compaction of long conversations is no longer an assistant
    // setting: it applies to every chat (switch in Settings -> Chat, window per provider;
    // docs/ASSISTANT.md "Compaction"). Claude Generated
    ConfigurationValue { id: assistantCarryOverConfig; key: "/SailorAI/assistant_carry_over"; defaultValue: true }
    // Read only here, for the state line of the Notes row (same key as AssistantMemoryPage)
    ConfigurationValue { id: memoryConfig; key: "/SailorAI/assistant_memory"; defaultValue: "" }
    // Notes per request and the opt-in model pick (js/MemorySelect.js, docs/ASSISTANT.md "Memory"). Claude Generated
    ConfigurationValue { id: memoryBudgetConfig; key: "/SailorAI/assistant_memory_budget"; defaultValue: 2000 }
    ConfigurationValue { id: memoryModelSelectConfig; key: "/SailorAI/assistant_memory_model_select"; defaultValue: false }
    readonly property var budgetChoices: [500, 1000, 2000, 4000, 8000]

    function isOn(v) { return v === true || v === "true" }

    readonly property var notes: LLMApi.parseMemory(memoryConfig.value)

    // The calendar list, only while calendar access is on. Claude Generated
    Loader {
        id: notebooksLoader
        active: isOn(assistantCalendarConfig.value)
        sourceComponent: Component { CalendarNotebooks {} }
    }

    // Value of the "Calendar for new events" row: the live name, else the cached name with the
    // reason it cannot be used. Claude Generated
    function writeCalendarText() {
        var uid = String(calendarNotebookConfig.value || "")
        if (!uid) return qsTr("None chosen")
        var cached = String(calendarNotebookNameConfig.value || "") || qsTr("(unnamed calendar)")
        var nbs = notebooksLoader.item
        if (!nbs || !nbs.available) return cached
        var rev = nbs.revision // dependency
        if (nbs.notebooks().length === 0) return cached
        var nb = nbs.find(uid)
        if (!nb) return qsTr("%1 (not found)").arg(cached)
        if (nb.readOnly) return qsTr("%1 (read only)").arg(nb.name)
        return nb.name
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingSmall

            PageHeader { title: qsTr("Assistant") }

            // Claude Generated: landscape: the form keeps a readable width, centred; the header
            // stays full width (CLAUDE.md "Orientation")
            Column {
                width: Math.min(parent.width, app.contentMaxWidth)
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Theme.paddingSmall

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
                    id: calendarWriteSwitch
                    text: qsTr("Allow creating events")
                    description: qsTr("Off by default. When on, the assistant may add new events, only to the calendar chosen below.")
                    enabled: assistantCalendarSwitch.checked
                    checked: isOn(assistantCalendarWriteConfig.value)
                    onClicked: assistantCalendarWriteConfig.value = checked
                }

                // Claude Generated
                TextSwitch {
                    id: calendarModifySwitch
                    text: qsTr("Allow changing and deleting events")
                    description: qsTr("Off by default. When on, the assistant may move, change or delete single events, only in the calendar chosen below and only when you ask for it. Recurring events are never changed. Deleting cannot be undone.")
                    enabled: assistantCalendarSwitch.checked
                    checked: isOn(calendarModifyConfig.value)
                    onClicked: calendarModifyConfig.value = checked
                }

                // Claude Generated
                TextSwitch {
                    text: qsTr("Ask before changing the calendar")
                    description: qsTr("When on, the assistant only proposes adding, moving or deleting an event: it appears as a card in the chat and you decide. Scheduled runs always only propose.")
                    enabled: assistantCalendarSwitch.checked && (calendarWriteSwitch.checked || calendarModifySwitch.checked)
                    checked: isOn(calendarAskConfig.value)
                    onClicked: calendarAskConfig.value = checked
                }

                // Claude Generated
                ValueButton {
                    label: qsTr("Calendar for new events")
                    value: page.writeCalendarText()
                    description: qsTr("The assistant never writes to any other calendar, and changes or deletes events only in this one.")
                    enabled: assistantCalendarSwitch.checked
                    onClicked: pageStack.push(Qt.resolvedUrl("CalendarPickerPage.qml"))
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
                            // Claude Generated (Dec 22, 2026): count and pinned instead of a character cap
                            text: qsTr("%n note(s)", "", page.notes.length) + " · "
                                  + qsTr("%1 pinned").arg(LLMApi.memoryPinnedCount(page.notes))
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

                // Claude Generated (Dec 22, 2026)
                ComboBox {
                    id: memoryBudgetBox
                    width: parent.width
                    label: qsTr("Notes per request")
                    description: qsTr("How many characters of notes go into each assistant request: pinned notes first, then those that fit the message. More costs more tokens on every request. The assistant can search the others.")
                    currentIndex: {
                        var v = LLMApi.memoryBudgetValue(memoryBudgetConfig.value)
                        var best = 0
                        for (var i = 0; i < page.budgetChoices.length; i++) {
                            if (Math.abs(page.budgetChoices[i] - v) < Math.abs(page.budgetChoices[best] - v)) best = i
                        }
                        return best
                    }
                    menu: ContextMenu {
                        MenuItem {
                            text: qsTr("up to %1 characters").arg(500)
                            onClicked: memoryBudgetConfig.value = 500
                        }
                        MenuItem {
                            text: qsTr("up to %1 characters").arg(1000)
                            onClicked: memoryBudgetConfig.value = 1000
                        }
                        MenuItem {
                            text: qsTr("up to %1 characters").arg(2000)
                            onClicked: memoryBudgetConfig.value = 2000
                        }
                        MenuItem {
                            text: qsTr("up to %1 characters").arg(4000)
                            onClicked: memoryBudgetConfig.value = 4000
                        }
                        MenuItem {
                            text: qsTr("up to %1 characters").arg(8000)
                            onClicked: memoryBudgetConfig.value = 8000
                        }
                    }
                }

                // Claude Generated (Dec 22, 2026): option C, opt-in
                TextSwitch {
                    text: qsTr("Let the model choose the notes")
                    description: qsTr("Off by default. When the notes do not all fit, the chat's model is first asked which ones help with your message: one extra short request per message (costs tokens, up to 15 seconds longer). If it fails, the app chooses by matching words as usual.")
                    checked: isOn(memoryModelSelectConfig.value)
                    onClicked: memoryModelSelectConfig.value = checked
                }

                TextSwitch {
                    text: qsTr("Summary of the previous day")
                    description: qsTr("Today's assistant chat starts with a short summary of the last earlier day, made once by the chat's model.")
                    checked: isOn(assistantCarryOverConfig.value)
                    onClicked: assistantCarryOverConfig.value = checked
                }

                Item { width: parent.width; height: Theme.paddingLarge }
            }
        }

        VerticalScrollDecorator {}
    }
}
