// Copyright (C) 2025 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Diagnostic log kept in a small SQLite database of the app's own data folder
// (QML/OfflineStorage/Databases, table log), so it can be read from outside:
//   python3 -c "import sqlite3,glob; ..."  (see CLAUDE.md "Diagnostic log").
// QML cannot write plain files, a database is the writable place the sandbox allows.
// Only the newest `keep` lines are retained. Claude Generated.

import QtQuick 2.0
import QtQuick.LocalStorage 2.0

QtObject {
    id: root

    property int keep: 4000
    property int _writes: 0
    property var _db: null

    function _open() {
        if (_db) return _db
        _db = LocalStorage.openDatabaseSync("SailorAILog", "1.0", "SailorAI diagnostic log", 1000000)
        _db.transaction(function(tx) {
            tx.executeSql("CREATE TABLE IF NOT EXISTS log (id INTEGER PRIMARY KEY AUTOINCREMENT, ts TEXT, level TEXT, tag TEXT, msg TEXT)")
        })
        return _db
    }

    function write(level, tag, message) {
        try {
            var text = String(message)
            if (text.length > 1500) text = text.substring(0, 1500) + " …[" + text.length + " chars]"
            _open().transaction(function(tx) {
                tx.executeSql("INSERT INTO log (ts, level, tag, msg) VALUES (?,?,?,?)",
                              [new Date().toISOString(), level, tag, text])
                if (++root._writes % 200 === 0) {
                    tx.executeSql("DELETE FROM log WHERE id <= (SELECT MAX(id) FROM log) - ?", [root.keep])
                }
            })
        } catch (e) { /* never let logging break the app */ }
    }

    function clear() {
        _open().transaction(function(tx) { tx.executeSql("DELETE FROM log") })
    }
}
