// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// One line with the state of the on-device model server (LocalServerStatus): a dot and a text,
// with the model name while it runs. Used by Settings, the provider dialog and the model picker.
// Claude Generated

import QtQuick 2.0
import Sailfish.Silica 1.0

Label {
    property var server: null   // a LocalServerStatus
    readonly property string serverState: server ? server.state_ : "unknown"

    text: {
        if (serverState === "running")
            return "● " + (server.modelName ? qsTr("Server running: %1").arg(server.modelName) : qsTr("Server running"))
        if (serverState === "loading") return "◐ " + qsTr("Server is loading the model…")
        if (serverState === "off") return "○ " + qsTr("Server is off")
        return "○ " + qsTr("Checking the server…")
    }
    color: serverState === "running" ? Theme.highlightColor : Theme.secondaryColor
    font.pixelSize: Theme.fontSizeExtraSmall
    truncationMode: TruncationMode.Fade
}
