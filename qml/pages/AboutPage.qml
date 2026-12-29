import QtQuick 2.0
import Sailfish.Silica 1.0
import Nemo.Configuration 1.0
import "../js/Hints.js" as Hints
import "../js/DebugLogger.js" as DebugLogger

// Copyright (C) 2024 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Claude Generated. About page with app status, credits and contact links.

Page {
    id: page

    // Claude Generated: every page follows the device orientation (CLAUDE.md "Orientation")
    allowedOrientations: Orientation.All

    // "Show hints again" (CLAUDE.md "Hints"): one ConfigurationValue per hint counter, built from
    // the list in js/Hints.js; the reset writes the start value into each. Open pages follow the
    // change (AppHint listens to its counter). Claude Generated
    property bool hintsReset: false
    Repeater {
        id: hintCounters
        model: Hints.keys()
        delegate: Item {
            visible: false
            property alias counter: counterValue
            ConfigurationValue {
                id: counterValue
                key: modelData
                defaultValue: Hints.START
            }
        }
    }

    // Claude Generated
    function resetHints() {
        var written = Hints.resetAll(function(key, value) {
            for (var i = 0; i < hintCounters.count; i++) {
                var item = hintCounters.itemAt(i)
                if (item && item.counter.key === key) {
                    item.counter.value = value
                    return true
                }
            }
            return false
        })
        DebugLogger.logNormal("AboutPage", "Show hints again: " + written + " of " + Hints.NAMES.length + " counters reset")
        hintsReset = written === Hints.NAMES.length
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: contentColumn.height

        VerticalScrollDecorator {}

        Column {
            id: contentColumn
            width: parent.width
            spacing: Theme.paddingMedium

            PageHeader {
                title: qsTr("About SailorAI")
            }

            // Claude Generated: landscape: the form keeps a readable width, centred; the header
            // stays full width (CLAUDE.md "Orientation")
            Column {
                width: Math.min(parent.width, app.contentMaxWidth)
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Theme.paddingMedium

                SectionHeader {
                    text: qsTr("Application")
                }

                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    text: qsTr("SailorAI is an AI chat interface for Sailfish OS supporting multiple LLM providers with real-time streaming.")
                    wrapMode: Text.WordWrap
                    color: Theme.primaryColor
                    font.pixelSize: Theme.fontSizeSmall
                }

                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    text: qsTr("Version %1").arg("0.3.0")
                    color: Theme.secondaryColor
                    font.pixelSize: Theme.fontSizeExtraSmall
                }

                // Claude Generated: help (CLAUDE.md "Hints")
                SectionHeader {
                    text: qsTr("Help")
                }

                BackgroundItem {
                    width: parent.width
                    height: Theme.itemSizeMedium
                    onClicked: pageStack.push(Qt.resolvedUrl("GettingStartedPage.qml"))

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        x: Theme.horizontalPageMargin
                        width: parent.width - 2 * Theme.horizontalPageMargin
                        text: qsTr("Getting started")
                        color: Theme.highlightColor
                        font.pixelSize: Theme.fontSizeSmall
                    }
                }

                BackgroundItem {
                    id: showHintsRow
                    width: parent.width
                    height: Math.max(Theme.itemSizeMedium, showHintsColumn.height + 2 * Theme.paddingSmall)
                    onClicked: page.resetHints()

                    Column {
                        id: showHintsColumn
                        anchors.verticalCenter: parent.verticalCenter
                        x: Theme.horizontalPageMargin
                        width: parent.width - 2 * Theme.horizontalPageMargin

                        Label {
                            width: parent.width
                            text: qsTr("Show hints again")
                            color: Theme.highlightColor
                            font.pixelSize: Theme.fontSizeSmall
                        }
                        Label {
                            width: parent.width
                            wrapMode: Text.WordWrap
                            font.pixelSize: Theme.fontSizeExtraSmall
                            color: Theme.secondaryColor
                            text: page.hintsReset
                                  ? qsTr("Done. Each hint shows two more times.")
                                  : qsTr("The short tips on the pages show two times and then stay away.")
                        }
                    }
                }

                SectionHeader {
                    text: qsTr("Status")
                }

                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    text: qsTr("Actively developed with agentic coding (Claude Code). Core chat, multi-provider support, streaming, image/document upload, Markdown rendering, web tools and conversation history are implemented. Some features are still evolving.")
                    wrapMode: Text.WordWrap
                    color: Theme.primaryColor
                    font.pixelSize: Theme.fontSizeSmall
                }

                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    text: qsTr("Best tested with remote ollama.com endpoints; other providers are supported but less regularly exercised.")
                    wrapMode: Text.WordWrap
                    color: Theme.primaryColor
                    font.pixelSize: Theme.fontSizeSmall
                }

                SectionHeader {
                    text: qsTr("Supported providers")
                }

                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    text: qsTr("• OpenAI-compatible APIs") + "\n" +
                          qsTr("• Anthropic Claude") + "\n" +
                          qsTr("• Google Gemini") + "\n" +
                          qsTr("• Ollama (local or remote)") + "\n" +
                          qsTr("• On this device (bmoe-server)")
                    wrapMode: Text.WordWrap
                    color: Theme.primaryColor
                    font.pixelSize: Theme.fontSizeSmall
                }

                SectionHeader {
                    text: qsTr("Contact")
                }

                BackgroundItem {
                    width: parent.width
                    height: Theme.itemSizeMedium
                    onClicked: Qt.openUrlExternally("mailto:Conrad.Huebler@gmx.net")

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        x: Theme.horizontalPageMargin
                        width: parent.width - 2 * Theme.horizontalPageMargin
                        text: qsTr("Email") + ": Conrad.Huebler@gmx.net"
                        color: Theme.highlightColor
                        font.pixelSize: Theme.fontSizeSmall
                    }
                }

                BackgroundItem {
                    width: parent.width
                    height: Theme.itemSizeMedium
                    onClicked: Qt.openUrlExternally("https://github.com/conradhuebler/harbour-sailorAI")

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        x: Theme.horizontalPageMargin
                        width: parent.width - 2 * Theme.horizontalPageMargin
                        text: qsTr("Source code on GitHub")
                        color: Theme.highlightColor
                        font.pixelSize: Theme.fontSizeSmall
                    }
                }

                BackgroundItem {
                    width: parent.width
                    height: Theme.itemSizeMedium
                    onClicked: Qt.openUrlExternally("https://github.com/conradhuebler/harbour-sailorAI/issues")

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        x: Theme.horizontalPageMargin
                        width: parent.width - 2 * Theme.horizontalPageMargin
                        text: qsTr("Report an issue")
                        color: Theme.highlightColor
                        font.pixelSize: Theme.fontSizeSmall
                    }
                }

                // Claude Generated: attribution for bundled third-party Opal modules (GPL-3.0)
                SectionHeader {
                    text: qsTr("Acknowledgements")
                }

                BackgroundItem {
                    width: parent.width
                    height: Theme.itemSizeMedium
                    onClicked: Qt.openUrlExternally("https://github.com/Pretty-SFOS/opal-dragdrop")

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        x: Theme.horizontalPageMargin
                        width: parent.width - 2 * Theme.horizontalPageMargin
                        text: qsTr("Opal.DragDrop by Mirian Margiani (GPL-3.0)")
                        color: Theme.highlightColor
                        font.pixelSize: Theme.fontSizeSmall
                        wrapMode: Text.WordWrap
                    }
                }

                // Claude Generated: attribution for the vendored tab header (GPL-3.0)
                BackgroundItem {
                    width: parent.width
                    height: Theme.itemSizeMedium
                    onClicked: Qt.openUrlExternally("https://github.com/nierro92/harbour-tidalplayer")

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        x: Theme.horizontalPageMargin
                        width: parent.width - 2 * Theme.horizontalPageMargin
                        text: qsTr("Tab header by Michał Szczepaniak, from Musikilo (GPL-3.0)")
                        color: Theme.highlightColor
                        font.pixelSize: Theme.fontSizeSmall
                        wrapMode: Text.WordWrap
                    }
                }
            }
        }
    }
}
