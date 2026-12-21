// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// A proposal card (docs/ASSISTANT.md "Action levels and proposal cards"): something the assistant
// proposes and the user decides. Generic on purpose, so later kinds (mail drafts, invitation
// replies) only fill it: a title line, detail lines, a state line and a row of buttons.
//   actions: [{ key, text }] (empty when decided); actionTriggered(key) on a tap.
// ProposalView.qml fills it for one row of the proposals table. Claude Generated.

import QtQuick 2.0
import Sailfish.Silica 1.0

Rectangle {
    id: card

    property string heading: ""        // small line above the title, e.g. "Event proposal"
    property string title: ""
    property var lines: []             // detail lines (strings)
    property string stateText: ""
    property bool stateIsError: false
    property bool stateIsDone: false   // decided: dimmed card
    property var actions: []
    property bool busy: false

    signal actionTriggered(string key)

    width: parent ? parent.width : 0
    height: cardColumn.height + 2 * Theme.paddingMedium
    radius: Theme.paddingSmall
    color: Theme.rgba(Theme.highlightBackgroundColor, stateIsDone ? 0.08 : 0.18)
    border.width: 1
    border.color: Theme.rgba(Theme.highlightColor, stateIsDone ? 0.2 : 0.5)

    Column {
        id: cardColumn
        x: Theme.paddingMedium
        y: Theme.paddingMedium
        width: parent.width - 2 * Theme.paddingMedium
        spacing: Theme.paddingSmall

        Label {
            visible: text !== ""
            width: parent.width
            truncationMode: TruncationMode.Fade
            font.pixelSize: Theme.fontSizeExtraSmall
            color: Theme.secondaryHighlightColor
            text: card.heading
        }
        Label {
            width: parent.width
            wrapMode: Text.Wrap
            color: card.stateIsDone ? Theme.secondaryColor : Theme.highlightColor
            text: card.title
        }
        Repeater {
            model: card.lines
            Label {
                width: cardColumn.width
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: modelData
            }
        }
        Label {
            visible: text !== ""
            width: parent.width
            wrapMode: Text.Wrap
            font.pixelSize: Theme.fontSizeExtraSmall
            color: card.stateIsError ? Theme.errorColor : Theme.highlightColor
            text: card.stateText
        }
        Flow {
            visible: card.actions.length > 0
            width: parent.width
            spacing: Theme.paddingSmall
            Repeater {
                model: card.actions
                Button {
                    // one row for up to three buttons (as the Accept/Dismiss row on ReviewPage)
                    width: (cardColumn.width - (Math.min(card.actions.length, 3) - 1) * Theme.paddingSmall)
                           / Math.min(card.actions.length, 3)
                    height: Theme.itemSizeExtraSmall   // compact: the card is not a dialog
                    enabled: !card.busy
                    text: modelData.text
                    onClicked: card.actionTriggered(modelData.key)
                }
            }
        }
    }
}
