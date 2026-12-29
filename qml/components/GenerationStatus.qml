// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// The status line of a running answer in the chat: what happens, for how long, and how fast. It
// sits in the input column above the text field, so it covers neither the messages nor the input
// row. Rules and numbers: js/GenerationStatus.js. It ticks once a second, only while it is seen; the
// time is computed from the clock, so it is right again when the page comes back. Claude Generated

import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/GenerationStatus.js" as Status

Column {
    id: root

    property bool active: false        // an answer is running
    property bool preparing: false     // earlier messages are being summarised before the request
    property bool localServer: false   // the on-device server answers: show the "slow model" line

    property int thinkingBudget: 0     // tokens the model may think (on-device server, "Limited"), 0 = not shown

    property var _state: Status.create(Date.now())
    property var _view: Status.view(_state, Date.now(), false)

    // A new answer (the time counts from here). Claude Generated
    function start() {
        _state = Status.create(Date.now())
        refresh()
    }

    // See Status.apply. The line is redrawn at once only when the phase changes, not per token.
    // Claude Generated
    function event(kind, data) {
        if (Status.apply(_state, kind, Date.now(), data)) refresh()
    }

    function refresh() {
        _view = Status.view(_state, Date.now(), localServer)
    }

    function _text(v) {
        if (preparing) return qsTr("Summarising earlier messages… %1").arg(v.elapsed)
        if (v.phase === "text") {
            var words = qsTr("%n word(s)", "", v.words)
            //: %1 = "57 words", %2 = tokens per second (estimated), %3 = time since the question
            return v.rate > 0 ? qsTr("Answering… %1 · ~%2 tokens/s · %3").arg(words).arg(Number(v.rate).toLocaleString(Qt.locale(), "f", 1)).arg(v.elapsed)
                              : qsTr("Answering… %1 · %2").arg(words).arg(v.elapsed)
        }
        if (v.phase === "reading" && v.percent >= 0) return qsTr("The model reads the request: %1 % · %2").arg(v.percent).arg(v.elapsed)
        //: Status line while the model thinks: %1 = "57 words", %2 = the most tokens it may think, %3 = time since the question
        if (v.phase === "thinking" && v.words > 0 && thinkingBudget > 0) return qsTr("Thinking… %1 (budget %2 tokens) · %3").arg(qsTr("%n word(s)", "", v.words)).arg(thinkingBudget).arg(v.elapsed)
        //: Status line while the model thinks: %1 = "57 words", %2 = time since the question
        if (v.phase === "thinking" && v.words > 0) return qsTr("Thinking… %1 · %2").arg(qsTr("%n word(s)", "", v.words)).arg(v.elapsed)
        if (v.phase === "thinking") return qsTr("The model is thinking… %1").arg(v.elapsed)
        if (v.phase === "toolcall") return qsTr("The model prepares a tool call… %1").arg(v.elapsed)
        if (v.phase === "tool") return qsTr("Using a tool… %1").arg(v.elapsed)
        return qsTr("Waiting for the model… %1").arg(v.elapsed)
    }

    visible: active

    Timer {
        interval: 1000
        repeat: true
        triggeredOnStart: true
        running: root.active && root.visible && Qt.application.active
        onTriggered: root.refresh()
    }

    Label {
        width: parent.width - 2 * Theme.horizontalPageMargin
        x: Theme.horizontalPageMargin
        text: root._text(root._view)
        font.pixelSize: Theme.fontSizeExtraSmall
        color: Theme.highlightColor
        horizontalAlignment: Text.AlignHCenter
        truncationMode: TruncationMode.Fade
    }

    Label {
        visible: root._view.slow && !root.preparing
        width: parent.width - 2 * Theme.horizontalPageMargin
        x: Theme.horizontalPageMargin
        text: qsTr("Slow model: reading the request can take minutes")
        font.pixelSize: Theme.fontSizeExtraSmall
        color: Theme.secondaryColor
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
    }
}
