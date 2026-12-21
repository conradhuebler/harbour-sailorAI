pragma Singleton
// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Claude Generated
// In-memory settings store for the Nemo.Configuration stub.
import QtQuick
QtObject {
    property var data: ({})
    function has(k) { return data.hasOwnProperty(k) }
    function get(k) { return data[k] }
    function set(k, v) { data[k] = v }
}
