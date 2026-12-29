// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// State of the on-device model server of one alias (provider type "local", docs/LOCAL_MODEL.md):
// GET /health, and GET /v1/models once it runs. Polls only while `polling` is true (the page that
// shows it is in front): every 3 s while the server is loading or a start/stop is awaited, else every
// 10 s. check(cb) asks once. The rule is AliasManager.js classifyLocalHealth. Claude Generated

import QtQuick 2.0
import "../js/LLMApi.js" as LLMApi

Item {
    id: root

    property string aliasId: ""      // "" for a provider that is not saved yet
    property string url: ""          // base URL (…/v1)
    property bool polling: false
    property bool fast: false        // a start or stop was requested: look every 3 s

    property string state_: "unknown"   // "unknown" | "running" | "loading" | "off"
    property string modelName: ""       // the model the server reports while it runs
    property int answerTimeoutMs: 4000
    property bool noAnswer: false       // "loading" only because the server did not answer in time

    // Every answered check, also without a change of state
    signal checked(string state)

    property var _xhr: null
    property var _waiting: []

    // cb(state): "running" | "loading" | "off". Callers during a running check share its answer.
    function check(cb) {
        if (cb) _waiting.push(cb)
        if (_xhr) return
        var xhr = new XMLHttpRequest()
        _xhr = xhr
        answerTimer.restart()
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE || root._xhr !== xhr) return
            root.noAnswer = false
            root._finish(LLMApi.classifyLocalHealth(xhr.status, xhr.responseText))
        }
        try {
            xhr.open("GET", LLMApi.localServerRoot(url) + "/health", true)
            xhr.send()
        } catch (e) {
            _finish("off")
        }
    }

    function _finish(s) {
        answerTimer.stop()
        _xhr = null
        if (s !== "running") modelName = ""
        else if (modelName === "") _askModel()
        if (aliasId) LLMApi.setLocalServerState(aliasId, s)   // first: bindings on state_ read it
        state_ = s
        var list = _waiting
        _waiting = []
        for (var i = 0; i < list.length; i++) list[i](s)
        checked(s)
    }

    function _askModel() {
        var xhr = new XMLHttpRequest()
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE || xhr.status !== 200 || root.state_ !== "running") return
            try {
                var data = JSON.parse(xhr.responseText).data
                if (data && data.length > 0) root.modelName = String(data[0].id || "")
            } catch (e) { /* no name shown */ }
        }
        xhr.open("GET", LLMApi.normalizeLocalUrl(url) + "/models", true)
        xhr.send()
    }

    // Another address (also while it is typed): forget the old answer, ask shortly after
    onUrlChanged: {
        _xhr = null
        answerTimer.stop()
        modelName = ""
        state_ = "unknown"
        if (polling || _waiting.length > 0) urlTimer.restart()
    }
    onPollingChanged: if (polling) check()

    // QML's XMLHttpRequest does not honour xhr.timeout everywhere. A server that accepts the
    // connection but does not answer is there and not ready: "loading".
    Timer {
        id: answerTimer
        interval: root.answerTimeoutMs
        onTriggered: {
            var xhr = root._xhr
            root._xhr = null
            root.noAnswer = true
            root._finish("loading")
            if (xhr) xhr.abort()
        }
    }

    Timer {
        id: urlTimer
        interval: 500
        onTriggered: root.check()
    }

    Timer {
        interval: root.fast || root.state_ === "loading" ? 3000 : 10000
        repeat: true
        running: root.polling
        onTriggered: root.check()
    }
}
