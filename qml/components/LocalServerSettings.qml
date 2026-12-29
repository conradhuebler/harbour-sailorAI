// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// The part of the provider dialog that only the on-device server has (docs/LOCAL_MODEL.md): state,
// start/stop, the unit name, thinking, answer length and economy mode. The dialog reads the properties when it is accepted.
// Claude Generated

import QtQuick 2.0
import Sailfish.Silica 1.0

Column {
    id: root

    property string aliasId: ""
    property string url: ""
    property bool active: false          // the dialog is in front: poll the state
    property bool economyMode: true
    property string economyTools: "compact"
    property string serverUnit: "bmoe-server.service"
    property string thinkingMode: "limited"   // "off" | "limited" | "free"
    property int thinkingBudget: 512
    property int maxAnswerTokens: 4096

    property string _expect: ""          // "running" | "off": what a tapped button should lead to
    property string _message: ""
    readonly property bool _off: status.state_ === "off"

    spacing: Theme.paddingMedium

    function _formatTokens(n) {
        return Number(n).toLocaleString(Qt.locale(), "f", 0)
    }

    function _request(start) {
        _message = ""
        _expect = start ? "running" : "off"
        expectTimer.interval = start ? 180000 : 20000
        expectTimer.restart()
        var cb = function(error) {
            if (error === "") { status.check(); return }
            expectTimer.stop()
            _expect = ""
            if (error === "no-unit")
                _message = qsTr("The service %1 does not exist on this device. Create it first with scripts/install-bmoe-unit.sh.").arg(serverUnit)
            else if (error === "denied")
                _message = qsTr("The app may not control services. Close the app completely and open it again after an update; it needs the permission “User services”.")
            else
                _message = qsTr("The service could not be controlled. Details are in the log (Settings → Diagnostics).")
        }
        if (start) unitControl.start(serverUnit, cb)
        else unitControl.stop(serverUnit, cb)
    }

    LocalServerStatus {
        id: status
        aliasId: root.aliasId
        url: root.url
        polling: root.active && Qt.application.active
        fast: root._expect !== ""
        onChecked: {
            if (state !== root._expect) return
            expectTimer.stop()
            root._expect = ""
        }
    }

    SystemdUserUnit { id: unitControl }

    Timer {
        id: expectTimer
        onTriggered: {
            root._message = root._expect === "running"
                    ? qsTr("The server did not start in time. Look into ~/saillm/server.log on the device.")
                    : qsTr("The server is still running. It was probably started by hand, not as a service.")
            root._expect = ""
        }
    }

    SectionHeader { text: qsTr("Server on this device") }

    LocalServerLabel {
        x: Theme.horizontalPageMargin
        width: parent.width - 2 * Theme.horizontalPageMargin
        font.pixelSize: Theme.fontSizeSmall
        server: status
    }

    Row {
        id: buttonRow
        x: Theme.horizontalPageMargin
        width: parent.width - 2 * Theme.horizontalPageMargin
        spacing: Theme.paddingMedium
        Button {
            width: (buttonRow.width - buttonRow.spacing) / 2
            text: root._expect === "running" ? qsTr("Starting…") : qsTr("Start server")
            enabled: root._off && root._expect === ""
            onClicked: root._request(true)
        }
        Button {
            width: (buttonRow.width - buttonRow.spacing) / 2
            text: root._expect === "off" ? qsTr("Stopping…") : qsTr("Stop server")
            // also while it is loading, or while a start is awaited
            enabled: !root._off && status.state_ !== "unknown" && root._expect !== "off"
            onClicked: root._request(false)
        }
    }

    Label {
        visible: text !== ""
        x: Theme.horizontalPageMargin
        width: parent.width - 2 * Theme.horizontalPageMargin
        wrapMode: Text.WordWrap
        font.pixelSize: Theme.fontSizeExtraSmall
        color: Theme.errorColor
        text: root._message
    }

    Label {
        x: Theme.horizontalPageMargin
        width: parent.width - 2 * Theme.horizontalPageMargin
        wrapMode: Text.WordWrap
        font.pixelSize: Theme.fontSizeExtraSmall
        color: Theme.secondaryColor
        text: qsTr("The model takes several gigabytes of memory while the server runs. The system may close other apps. Stop the server when you do not need it.")
    }

    TextField {
        width: parent.width
        label: qsTr("Service name (systemd user unit)")
        placeholderText: "bmoe-server.service"
        inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
        Component.onCompleted: text = root.serverUnit
        onTextChanged: root.serverUnit = text
        EnterKey.iconSource: "image://theme/icon-m-enter-close"
        EnterKey.onClicked: focus = false
    }

    SectionHeader { text: qsTr("Thinking and answer length") }

    ComboBox {
        width: parent.width
        //: Option of the on-device server: may the model think before it answers
        label: qsTr("Thinking")
        currentIndex: root.thinkingMode === "off" ? 0 : (root.thinkingMode === "free" ? 2 : 1)
        menu: ContextMenu {
            MenuItem {
                //: Thinking: off
                text: qsTr("Off")
                onClicked: root.thinkingMode = "off"
            }
            MenuItem {
                //: Thinking: limited to a number of tokens
                text: qsTr("Limited")
                onClicked: root.thinkingMode = "limited"
            }
            MenuItem {
                //: Thinking: without a limit of its own
                text: qsTr("Free")
                onClicked: root.thinkingMode = "free"
            }
        }
        description: root.thinkingMode === "off"
                     ? qsTr("The model answers at once, sometimes less carefully.")
                     : (root.thinkingMode === "free"
                        ? qsTr("The server decides. A model that thinks for long can use up the whole answer length.")
                        : qsTr("Thinking makes answers slower: at 3 tokens/s 512 tokens of thinking take almost 3 minutes."))
    }

    // A stored value that is none of the presets is shown as it is (as "Context window")
    ComboBox {
        visible: root.thinkingMode === "limited"
        width: parent.width
        label: qsTr("Thinking budget (tokens)")
        currentIndex: [256, 512, 1024, 2048].indexOf(root.thinkingBudget)
        value: root._formatTokens(root.thinkingBudget)
        menu: ContextMenu {
            Repeater {
                model: [256, 512, 1024, 2048]
                MenuItem {
                    text: root._formatTokens(modelData)
                    onClicked: root.thinkingBudget = modelData
                }
            }
        }
        description: root.thinkingBudget >= root.maxAnswerTokens
                     ? qsTr("Not smaller than the answer length: the model may have no room left for an answer.") : ""
    }

    ComboBox {
        width: parent.width
        label: qsTr("Maximum answer length (tokens)")
        currentIndex: [1024, 2048, 4096, 8192].indexOf(root.maxAnswerTokens)
        value: root._formatTokens(root.maxAnswerTokens)
        menu: ContextMenu {
            Repeater {
                model: [1024, 2048, 4096, 8192]
                MenuItem {
                    text: root._formatTokens(modelData)
                    onClicked: root.maxAnswerTokens = modelData
                }
            }
        }
        description: qsTr("Thinking counts too. The answer ends earlier when the context window is full.")
    }

    SectionHeader { text: qsTr("Economy mode") }

    TextSwitch {
        automaticCheck: false
        checked: root.economyMode
        text: qsTr("Economy mode")
        description: qsTr("Sends short instructions, short tool descriptions and only pinned notes, and leaves out the summary of the previous day. A model on the phone reads only a few words per second.")
        onClicked: root.economyMode = !root.economyMode
    }

    ComboBox {
        visible: root.economyMode
        width: parent.width
        label: qsTr("Tools in economy mode")
        currentIndex: root.economyTools === "none" ? 1 : 0
        menu: ContextMenu {
            MenuItem {
                text: qsTr("As in Settings (compact)")
                onClicked: root.economyTools = "compact"
            }
            MenuItem {
                text: qsTr("None")
                onClicked: root.economyTools = "none"
            }
        }
        description: root.economyTools === "none"
                     ? qsTr("The model gets no tools: no mail, calendar, to-dos, folders or web.")
                     : qsTr("The assistant gets the sources switched on in Settings → Assistant.")
    }
}
