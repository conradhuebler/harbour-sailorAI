// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Starts and stops a systemd user unit over the session bus (org.freedesktop.systemd1.Manager
// StartUnit / StopUnit). In the sandbox this needs the Sailjail permission AppLaunch
// (docs/SFOS_SANDBOX_NOTES.md). The D-Bus object is made with Qt.createQmlObject on first use, so a
// missing module only makes start/stop fail. The call from inside the sandbox has not been tried
// on a device. Claude Generated

import QtQuick 2.0
import "../js/LLMApi.js" as LLMApi
import "../js/DebugLogger.js" as DebugLogger

Item {
    id: root

    property var _manager: null

    // cb(error): "" = systemd accepted the job (the server may still be loading its model),
    // else "no-unit" | "denied" | "error"
    function start(unit, cb) { _call("StartUnit", unit, cb) }
    function stop(unit, cb) { _call("StopUnit", unit, cb) }

    function _call(method, unit, cb) {
        var name = LLMApi.normalizeUnitName(unit)
        var fail = function(error, message) {
            var kind = LLMApi.localUnitError(error, message)
            DebugLogger.logError("SystemdUserUnit", method + " " + name + " failed (" + kind + "): " + error + " " + (message || ""))
            cb(kind)
        }
        try {
            if (!_manager) {
                _manager = Qt.createQmlObject('import Nemo.DBus 2.0; DBusInterface { bus: DBus.SessionBus; '
                    + 'service: "org.freedesktop.systemd1"; path: "/org/freedesktop/systemd1"; '
                    + 'iface: "org.freedesktop.systemd1.Manager" }', root, "SystemdUserUnit")
            }
            DebugLogger.logInfo("SystemdUserUnit", method + " " + name)
            _manager.call(method, [name, "replace"], function() {
                DebugLogger.logInfo("SystemdUserUnit", method + " " + name + " accepted")
                cb("")
            }, fail)
        } catch (e) {
            fail(String(e), "")
        }
    }
}
