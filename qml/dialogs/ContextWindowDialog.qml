// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Claude Generated: the context window of one model (per-model override of the provider
// default), opened from the model picker's long-press menu. The dialog only edits `tokens`;
// the caller stores it (LLMApi.setModelContextWindow + providerAliasesConfig save) on accept.
// Empty field = no own value: the provider default applies (docs/ASSISTANT.md "Compaction").

import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/DebugLogger.js" as DebugLogger
import "../js/LLMApi.js" as LLMApi
import "../components"

Dialog {
    id: dialog

    // Claude Generated: every page follows the device orientation (CLAUDE.md "Orientation")
    allowedOrientations: Orientation.All

    // --- Inputs ---
    property string aliasId: ""
    property string model: ""
    // --- Output: the model's own window, 0 = none (provider default applies) ---
    property int tokens: 0

    property int providerDefault: LLMApi.getAliasContextWindow(aliasId)
    property int detectedWindow: 0
    property bool detecting: false
    property bool _alive: true

    // What the compaction would use with the value in the field (same rule as ChatPage)
    property int manualWindow: tokens > 0 ? tokens : providerDefault
    property int effectiveWindow: LLMApi.compactEffectiveWindow(detectedWindow, manualWindow)

    function formatTokens(n) {
        return Number(n).toLocaleString(Qt.locale(), "f", 0)
    }

    Component.onCompleted: {
        tokens = LLMApi.getModelContextWindowOverride(aliasId, model)
        tokenField.text = tokens > 0 ? String(tokens) : ""
        var c = LLMApi.cachedContextWindow(aliasId, model)
        if (c && c.known) {
            detectedWindow = c.tokens > 0 ? c.tokens : 0
        } else if (aliasId && model) {
            // Not asked yet: ask in the background (cached in ApiAbstraction)
            detecting = true
            LLMApi.fetchContextWindow(aliasId, model, function(t, source) {
                if (!dialog._alive) return
                detecting = false
                detectedWindow = t > 0 ? t : 0
            })
        }
    }
    Component.onDestruction: _alive = false

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingLarge

            DialogHeader {
                title: qsTr("Context window")
                acceptText: qsTr("Save")
                cancelText: qsTr("Cancel")
            }

            // Claude Generated: landscape: the form keeps a readable width, centred; the header
            // stays full width (CLAUDE.md "Orientation")
            Column {
                width: Math.min(parent.width, app.contentMaxWidth)
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Theme.paddingLarge

                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    text: dialog.model
                    color: Theme.highlightColor
                    font.pixelSize: Theme.fontSizeMedium
                    wrapMode: Text.WrapAnywhere
                }

                ContextSizeCombo {
                    width: parent.width
                    label: qsTr("Common sizes")
                    zeroLabel: qsTr("Provider default")
                    tokens: dialog.tokens
                    onPresetChosen: tokenField.text = tokens > 0 ? String(tokens) : ""
                }

                TextField {
                    id: tokenField
                    width: parent.width
                    label: qsTr("Or enter the context window of this model in tokens")
                    placeholderText: qsTr("Default")
                    inputMethodHints: Qt.ImhDigitsOnly
                    validator: RegExpValidator { regExp: /^[0-9]{0,9}$/ }
                    onTextChanged: {
                        var n = parseInt(text, 10)
                        dialog.tokens = isNaN(n) || n < 0 ? 0 : n
                    }
                    EnterKey.iconSource: "image://theme/icon-m-enter-accept"
                    EnterKey.onClicked: dialog.accept()
                }

                Button {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: tokenField.text !== ""
                    text: qsTr("Use the default")
                    onClicked: tokenField.text = ""
                }

                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    text: detecting
                          ? qsTr("Detected: asking the provider…")
                          : (detectedWindow > 0
                             ? qsTr("Detected: %1").arg(formatTokens(detectedWindow))
                             : qsTr("Detected: unknown"))
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.highlightColor
                    wrapMode: Text.WordWrap
                }

                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    text: providerDefault > 0
                          ? qsTr("Provider default: %1").arg(formatTokens(providerDefault))
                          : qsTr("Provider default: Automatic")
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.highlightColor
                    wrapMode: Text.WordWrap
                }

                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    text: effectiveWindow > 0
                          ? qsTr("Used: %1 tokens; long chats are summarised from %2 tokens.")
                            .arg(formatTokens(effectiveWindow))
                            .arg(formatTokens(LLMApi.compactThresholdForWindow(effectiveWindow)))
                          : qsTr("Used: unknown; long chats are only summarised when the provider rejects a request as too long.")
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    wrapMode: Text.WordWrap
                }

                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    text: qsTr("Leave empty to use the provider default. If both this value and the detected one are known, the smaller one is used.")
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    wrapMode: Text.WordWrap
                }

                Item { width: 1; height: Theme.paddingLarge }
            }
        }
    }

    onAccepted: {
        DebugLogger.logInfo("ContextWindowDialog", "Context window of " + aliasId + " / " + model + ": "
                            + (tokens > 0 ? tokens + " tokens" : "provider default"))
    }
}
