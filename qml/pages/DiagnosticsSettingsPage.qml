// Copyright (C) 2024 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Settings → Diagnostics: debug level and the diagnostic log file. Moved out of
// SettingsPage.qml (UX_REVIEW F8); keys and defaults are unchanged. Claude Generated.

import QtQuick 2.0
import Sailfish.Silica 1.0
import Nemo.Configuration 1.0
import "../js/DebugLogger.js" as DebugLogger

Page {
    id: page

    // Claude Generated: every page follows the device orientation (CLAUDE.md "Orientation")
    allowedOrientations: Orientation.All

    ConfigurationValue {
        id: debugLevelConfig
        key: "/SailorAI/debug_level"
        defaultValue: "1"
        onValueChanged: {
            DebugLogger.setDebugLevel(DebugLogger.parseDebugLevel(value));   // 0 stays 0 (Claude Generated)
            DebugLogger.logInfo("DiagnosticsSettingsPage", "Debug level changed to " + value);
        }
    }
    // Diagnostic log readable from outside (see LogFile.qml)
    ConfigurationValue { id: logToFileConfig; key: "/SailorAI/log_to_file"; defaultValue: false }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingSmall

            PageHeader { title: qsTr("Diagnostics") }

            // Claude Generated: landscape: the form keeps a readable width, centred; the header
            // stays full width (CLAUDE.md "Orientation")
            Column {
                width: Math.min(parent.width, app.contentMaxWidth)
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Theme.paddingSmall

                ComboBox {
                    id: debugLevelComboBox
                    label: qsTr("Debug level")
                    width: parent.width
                    // Level 0 is a valid choice: "|| 1" turned a stored 0 into 1. Claude Generated
                    currentIndex: {
                        var level = parseInt(debugLevelConfig.value, 10)
                        return (isNaN(level) || level < 0 || level > 3) ? 1 : level
                    }
                    menu: ContextMenu {
                        MenuItem {
                            text: qsTr("0 — None (Production)")
                            onClicked: debugLevelConfig.value = "0";
                        }
                        MenuItem {
                            text: qsTr("1 — Normal (Errors & Important)")
                            onClicked: debugLevelConfig.value = "1";
                        }
                        MenuItem {
                            text: qsTr("2 — Informative (API Calls)")
                            onClicked: debugLevelConfig.value = "2";
                        }
                        MenuItem {
                            text: qsTr("3 — Verbose (All Operations)")
                            onClicked: debugLevelConfig.value = "3";
                        }
                    }
                }

                TextSwitch {
                    text: qsTr("Write log file")
                    description: qsTr("For troubleshooting: keeps the latest log lines (tool calls, errors) in a file in the app's data folder. Off by default; it may contain search terms and folder names.")
                    checked: logToFileConfig.value === true || logToFileConfig.value === "true"
                    onClicked: logToFileConfig.value = checked
                }
            }
        }

        VerticalScrollDecorator {}
    }
}
