// Copyright (C) 2024 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Settings → Chat: how the model answers (language, date and time), long conversations,
// photo actions and image size. Moved out of SettingsPage.qml (UX_REVIEW F8); keys and
// defaults are unchanged.
// Claude Generated.

import QtQuick 2.0
import Sailfish.Silica 1.0
import Nemo.Configuration 1.0
import "../js/LLMApi.js" as LLMApi
import "../js/DebugLogger.js" as DebugLogger

Page {
    id: page

    // Claude Generated: every page follows the device orientation (CLAUDE.md "Orientation")
    allowedOrientations: Orientation.All

    ConfigurationValue {
        id: imageMaxDimensionConfig
        key: "/SailorAI/image_max_dimension"
        defaultValue: 1280
    }
    // Instruct the model to answer in the device language
    ConfigurationValue {
        id: respondInSystemLanguageConfig
        key: "/SailorAI/respond_in_system_language"
        defaultValue: true
    }
    // Optionally tell the model the current date and time
    ConfigurationValue {
        id: includeDateTimeInSystemPromptConfig
        key: "/SailorAI/include_date_time_in_system_prompt"
        defaultValue: false
    }
    // Compaction of long conversations in every chat (decision of Dec 21, 2026; docs/ASSISTANT.md
    // "Compaction"). "" = never written: then the old assistant key decides (a stored 0 = "Off"
    // keeps it off, LLMApi.compactEnabledSetting). Claude Generated
    ConfigurationValue {
        id: compactEnabledConfig
        key: "/SailorAI/compact_enabled"
        defaultValue: ""
    }
    ConfigurationValue {
        id: legacyCompactTokensConfig
        key: "/SailorAI/assistant_compact_tokens"
        defaultValue: ""
    }
    // Photo-action behaviour and dedicated vision model
    ConfigurationValue {
        id: photoActionAutoSendConfig
        key: "/SailorAI/photo_action_auto_send"
        defaultValue: true
    }
    ConfigurationValue {
        id: visionProviderAliasConfig
        key: "/SailorAI/vision_provider_alias"
        defaultValue: ""
    }
    ConfigurationValue {
        id: visionModelConfig
        key: "/SailorAI/vision_model"
        defaultValue: ""
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingSmall

            PageHeader { title: qsTr("Chat") }

            // Claude Generated: landscape: the form keeps a readable width, centred; the header
            // stays full width (CLAUDE.md "Orientation")
            Column {
                width: Math.min(parent.width, app.contentMaxWidth)
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Theme.paddingSmall

                SectionHeader { text: qsTr("Answers") }

                TextSwitch {
                    id: respondInSystemLanguageSwitch
                    text: qsTr("Answer in system language")
                    description: qsTr("Tell the model to always reply in the device language (%1).").arg(Qt.locale().nativeLanguageName)
                    checked: respondInSystemLanguageConfig.value === true || respondInSystemLanguageConfig.value === "true"
                    onClicked: respondInSystemLanguageConfig.value = checked
                }

                TextSwitch {
                    id: includeDateTimeInSystemPromptSwitch
                    text: qsTr("Include current date and time")
                    description: qsTr("Tell the model the current date and time for each request.")
                    checked: includeDateTimeInSystemPromptConfig.value === true || includeDateTimeInSystemPromptConfig.value === "true"
                    onClicked: includeDateTimeInSystemPromptConfig.value = checked
                }

                // Claude Generated: one switch; the window itself is a provider setting
                TextSwitch {
                    id: compactSwitch
                    text: qsTr("Summarise long conversations automatically")
                    description: qsTr("Before a chat gets too long for the model, older messages are summarised for it; the chat still shows every message. The context window is set per provider.")
                    automaticCheck: false
                    checked: LLMApi.compactEnabledSetting(compactEnabledConfig.value, legacyCompactTokensConfig.value)
                    onClicked: {
                        compactEnabledConfig.value = !checked
                        DebugLogger.logInfo("ChatSettingsPage", "Compaction of long conversations: " + (!checked ? "on" : "off"))
                    }
                }

                SectionHeader { text: qsTr("Photo & Vision") }

                TextSwitch {
                    id: autoSendSwitch
                    width: parent.width
                    text: qsTr("Send photo actions immediately")
                    description: qsTr("When off, the chat opens with the photo and prompt ready for you to send.")
                    automaticCheck: false
                    checked: photoActionAutoSendConfig.value === true || photoActionAutoSendConfig.value === "true"
                    onClicked: photoActionAutoSendConfig.value = !checked
                }

                ValueButton {
                    id: visionModelButton
                    width: parent.width
                    label: qsTr("Default model for photo actions")
                    value: {
                        var a = visionProviderAliasConfig.value;
                        var m = visionModelConfig.value;
                        if (a && m) {
                            var alias = LLMApi.getProviderAlias(a);
                            return (alias ? alias.name : a) + " · " + m;
                        }
                        return qsTr("Not set");
                    }
                    onClicked: {
                        var picker = pageStack.push(Qt.resolvedUrl("ModelPickerPage.qml"), {
                            "headerTitle": qsTr("Model for photo actions"),
                            "headerDescription": qsTr("Ollama models may need the vision tag — long-press a model."),
                            "selectedAliasId": visionProviderAliasConfig.value,
                            "selectedModel": visionModelConfig.value
                        });
                        picker.modelSelected.connect(function(aliasId, model) {
                            visionProviderAliasConfig.value = aliasId;
                            visionModelConfig.value = model;
                            DebugLogger.logInfo("ChatSettingsPage", "Vision default set: " + aliasId + " / " + model);
                        });
                    }
                }

                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    wrapMode: Text.WordWrap
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    text: (visionProviderAliasConfig.value && visionModelConfig.value)
                        ? qsTr("Used for cover, share and photo actions. Pick a vision-capable model.")
                        : qsTr("Not set — photo actions use the last chat model. Pick a vision-capable model.")
                }

                SectionHeader { text: qsTr("Images") }

                ComboBox {
                    id: imageMaxDimensionComboBox
                    label: qsTr("Max image size")
                    width: parent.width
                    currentIndex: {
                        var v = imageMaxDimensionConfig.value;
                        if (v <= 512) return 0;
                        if (v <= 768) return 1;
                        if (v <= 1024) return 2;
                        if (v <= 1280) return 3;
                        if (v <= 1920) return 4;
                        return 5;
                    }
                    menu: ContextMenu {
                        MenuItem {
                            text: qsTr("512 px — compact")
                            onClicked: imageMaxDimensionConfig.value = 512;
                        }
                        MenuItem {
                            text: qsTr("768 px — medium")
                            onClicked: imageMaxDimensionConfig.value = 768;
                        }
                        MenuItem {
                            text: qsTr("1024 px — good quality")
                            onClicked: imageMaxDimensionConfig.value = 1024;
                        }
                        MenuItem {
                            text: qsTr("1280 px — default")
                            onClicked: imageMaxDimensionConfig.value = 1280;
                        }
                        MenuItem {
                            text: qsTr("1920 px — high quality")
                            onClicked: imageMaxDimensionConfig.value = 1920;
                        }
                        MenuItem {
                            text: qsTr("Original — no resize")
                            onClicked: imageMaxDimensionConfig.value = 99999;
                        }
                    }
                }

                Item { width: parent.width; height: Theme.paddingLarge }
            }
        }

        VerticalScrollDecorator {}
    }
}
