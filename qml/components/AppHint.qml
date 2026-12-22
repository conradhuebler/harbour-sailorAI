// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Claude Generated: one interaction hint on a real page (CLAUDE.md "Hints"). Built from the public
// Silica blocks: FirstTimeUseCounter (the "seen" counter, a dconf key) and InteractionHintLabel
// (the text over the page); a page adds a gesture (TouchInteractionHint, PulleyAnimationHint)
// through `gesture`. Sailfish.Tutorial (private module) is not used.
//
// A hint shows when its counter still allows it, `when` holds and the app is in front; after a
// short delay, for `duration` ms, once per page instance. It is counted when it shows. It never
// takes input: there is no MouseArea here, and the label is a plain Rectangle. The page anchors
// this item to the area the label may cover (never the chat's input row).
//
// Not run on a device yet (TODO.md "Hints").

import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/Hints.js" as Hints

Item {
    id: hint

    // one of Hints.NAMES; an unknown name keeps the hint off
    property string hintName
    // the page's own condition: page active, tab in front, card there, ...
    property bool when: true
    property string text
    // label at the top instead of the bottom of this item
    property bool atTop: false
    // false: no label over the page; the page shows its own text bound to `showing`
    property bool overlay: true
    // optional gesture item(s), loaded only while the hint shows; start them in Component.onCompleted
    property Component gesture: null
    property int startDelay: 600
    // ms; 0: stays until `when` ends
    property int duration: 6000

    readonly property bool showing: _showing
    // true while this hint may still come up in this page instance (to queue another hint behind it)
    readonly property bool waiting: counter.active && !_doneHere

    property bool _showing: false
    property bool _loaded: false
    property bool _doneHere: false
    readonly property bool _ready: counter.active && when && Qt.application.active && !_doneHere

    // Claude Generated
    function _start() {
        if (!_ready) return
        counter.increase()
        _doneHere = true
        _loaded = true
        _showing = true
        if (duration > 0) hideTimer.restart()
    }

    // Claude Generated
    function _hide() {
        hideTimer.stop()
        if (!_showing) return
        _showing = false
        unloadTimer.restart()
    }

    on_ReadyChanged: {
        if (_ready) startTimer.restart()
        else startTimer.stop()
    }
    // the user left the page or tab: the hint goes with it
    onWhenChanged: if (!when) _hide()
    Component.onCompleted: if (_ready) startTimer.restart()

    FirstTimeUseCounter {
        id: counter
        limit: Hints.LIMIT
        defaultValue: Hints.START
        key: Hints.key(hint.hintName)
        // Another instance counted, or "Show hints again" wrote the start value: follow it, and
        // after a reset allow the hint again on a page that is still open (the tab host)
        onValueChanged: {
            var v = parseInt(value, 10)
            if (isNaN(v) || v === count) return
            if (v < count) hint._doneHere = false
            count = v
        }
    }

    Timer { id: startTimer; interval: hint.startDelay; onTriggered: hint._start() }
    Timer { id: hideTimer; interval: Math.max(1, hint.duration); onTriggered: hint._hide() }
    // after the fade-out
    Timer { id: unloadTimer; interval: 1200; onTriggered: if (!hint._showing) hint._loaded = false }

    Loader {
        anchors.fill: parent
        active: hint._loaded && hint.gesture !== null
        sourceComponent: hint.gesture
    }

    Loader {
        anchors.fill: parent
        active: hint._loaded && hint.overlay
        sourceComponent: Item {
            // the label never leaves the area the page gave this hint
            clip: true

            InteractionHintLabel {
                // Silica's default gradient margin is width / 3, which fills a landscape screen
                readonly property int fadeMargin: Math.min(parent.width, parent.height) / 3
                text: hint.text
                invert: hint.atTop
                anchors.top: hint.atTop ? parent.top : undefined
                anchors.bottom: hint.atTop ? undefined : parent.bottom
                topMargin: hint.atTop ? Theme.paddingLarge * 2 : fadeMargin
                bottomMargin: hint.atTop ? fadeMargin : Theme.paddingLarge * 2
                opacity: hint._showing ? 1.0 : 0.0
                Behavior on opacity { FadeAnimation { duration: 800 } }
            }
        }
    }
}
