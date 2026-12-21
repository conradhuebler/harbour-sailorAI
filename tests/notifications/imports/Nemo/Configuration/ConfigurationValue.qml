// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Claude Generated
// Stub of Nemo.Configuration ConfigurationValue backed by the in-memory Store singleton.
import QtQuick
QtObject {
    property string key
    property var defaultValue
    property var value: Store.has(key) ? Store.get(key) : defaultValue
    onValueChanged: Store.set(key, value)
}
