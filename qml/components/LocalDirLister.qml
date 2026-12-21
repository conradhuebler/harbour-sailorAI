// Copyright (C) 2025 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Lists directories of the device for the assistant's folder tools. QML has no directory API
// outside of models, so this wraps one FolderListModel and answers one request at a time.
// Usage: lister.list("/home/defaultuser/Documents", function(entries, error) { ... })
// with entries = [{ name, isFolder, size }]. Claude Generated.

import QtQuick 2.0
import Qt.labs.folderlistmodel 2.1
import "../js/DebugLogger.js" as DebugLogger

Item {
    id: root

    property var _queue: []
    property var _current: null
    property bool _busy: false

    function list(absPath, callback) {
        DebugLogger.logInfo("LocalDirLister", "list " + absPath)
        _queue.push({ path: absPath, callback: callback })
        _next()
    }

    function _urlFor(path) {
        return "file://" + encodeURI(path)
    }

    function _next() {
        if (_busy || _queue.length === 0) return
        _busy = true
        _current = _queue.shift()
        var target = _urlFor(_current.path)
        if (model.folder.toString() === target) {
            collectTimer.interval = 60 // same folder as last time: rows are already there
        } else {
            collectTimer.interval = 350 // this Qt's FolderListModel has no status: give it time to read
            model.folder = target
        }
        collectTimer.restart()
    }

    function _finish(entries, error) {
        collectTimer.stop()
        var request = _current
        _current = null
        _busy = false
        DebugLogger.logInfo("LocalDirLister", "answered with " + entries.length + " entries")
        if (request) request.callback(entries, error)
        _next()
    }

    FolderListModel {
        id: model
        showDirs: true
        showFiles: true
        showDotAndDotDot: false
        showHidden: false
        sortField: FolderListModel.Name
    }

    // The model has no "ready" signal here, so the rows are collected after a short delay
    Timer {
        id: collectTimer
        interval: 60
        onTriggered: {
            if (!root._busy) return
            var entries = []
            for (var i = 0; i < model.count; i++) {
                entries.push({
                    name: model.get(i, "fileName"),
                    isFolder: model.get(i, "fileIsDir") === true,
                    size: model.get(i, "fileIsDir") === true ? -1 : model.get(i, "fileSize")
                })
            }
            root._finish(entries, null)
        }
    }
}
