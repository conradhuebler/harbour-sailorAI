// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Claude Generated: Stand-in for ChatPage in chat_registry_test.qml (the real page needs Silica).
import QtQuick 2.0
Item {
    property int conversationId: 0
    property int currentConversationId: conversationId
    property bool isGenerating: false
    property bool autoGen: false
    property string queued: ""
    property bool queuedUnattended: false
    property int stops: 0
    function stopGeneration() { if (!isGenerating) return; stops++; isGenerating = false }
    function queueIncomingPrompt(t, d, u) { queued = t; queuedUnattended = u }
    onIsGeneratingChanged: reg.pageStateChanged()
    Component.onCompleted: { if (autoGen) isGenerating = true; created++ }
    Component.onDestruction: destroyedCount++
}
