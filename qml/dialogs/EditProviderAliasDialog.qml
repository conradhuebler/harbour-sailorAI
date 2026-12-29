// Copyright (C) 2024 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Edit an existing provider alias. Translated & flow relaxed with assistance from Claude.
// Context-window setting (compaction of long chats, docs/ASSISTANT.md) added by Claude.

import QtQuick 2.0
import Sailfish.Silica 1.0
import Nemo.Configuration 1.0
import "../js/DebugLogger.js" as DebugLogger
import "../js/LLMApi.js" as LLMApi
import "../components"

Dialog {
    id: dialog

    // Claude Generated: every page follows the device orientation (CLAUDE.md "Orientation")
    allowedOrientations: Orientation.All

    property string aliasId: ""
    property string aliasName: ""
    property string providerType: "openai"
    property string apiUrl: ""
    property string apiKey: ""
    property string description: ""
    property string favoriteModel: ""
    // Claude Generated: the provider's default context window in tokens, 0 = Automatic
    // (alias.contextWindow); a model's own value (model picker) takes precedence.
    property int contextWindow: 0
    // Claude Generated: options of the on-device server (type "local"), see LocalServerSettings
    readonly property bool isLocal: providerType === "local"
    property bool economyMode: true
    property string economyTools: "compact"
    property string serverUnit: "bmoe-server.service"
    property string thinkingMode: "limited"
    property int thinkingBudget: 512
    property int maxAnswerTokens: 4096
    property var availableModels: []
    property bool fetchingModels: false
    property bool checkingOllamaAccount: false
    property string serverPreset: ""
    // Claude Generated: provider metadata for signup/API-key link
    property var providerTypes: LLMApi.getProviderTypes()
    property string providerSignupUrl: providerTypes[providerType] ? (providerTypes[providerType].signupUrl || "") : ""

    // Claude Generated: favorite model optional — can be (re)selected later.
    canAccept: aliasName.trim() !== "" && apiUrl.trim() !== "" && !fetchingModels

    // Claude Generated: the model whose reported window is shown: the last used model when it
    // belongs to this provider, else the favorite model. Only the cache is read (no request).
    ConfigurationValue { id: lastAliasConfig; key: "/SailorAI/last_selected_alias"; defaultValue: "" }
    ConfigurationValue { id: lastModelConfig; key: "/SailorAI/last_selected_model"; defaultValue: "" }
    property string windowModel: (lastAliasConfig.value === aliasId && lastModelConfig.value) ? lastModelConfig.value : favoriteModel
    property int detectedWindow: {
        if (!aliasId || !windowModel) return 0
        var c = LLMApi.cachedContextWindow(aliasId, windowModel)
        return c && c.known && c.tokens > 0 ? c.tokens : 0
    }
    // Claude Generated: the shown model's own window (model picker override; 0 = none)
    property int windowModelOverride: (aliasId && windowModel) ? LLMApi.getModelContextWindowOverride(aliasId, windowModel) : 0

    function formatTokens(n) {
        return Number(n).toLocaleString(Qt.locale(), "f", 0)
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingLarge * 1.5

            DialogHeader {
                title: qsTr("Edit provider")
                acceptText: qsTr("Save")
                cancelText: qsTr("Cancel")
            }

            // Claude Generated: landscape: the form keeps a readable width, centred; the header
            // stays full width (CLAUDE.md "Orientation")
            Column {
                width: Math.min(parent.width, app.contentMaxWidth)
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Theme.paddingLarge * 1.5

                // Section 1: Basic Information
                SectionHeader {
                    text: qsTr("Basic information")
                }

                TextField {
                    id: aliasNameField
                    label: qsTr("Provider name")
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    x: Theme.horizontalPageMargin
                    placeholderText: qsTr("My Gemini account")
                    text: aliasName
                    onTextChanged: aliasName = text
                }

                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    text: qsTr("Display name. Generated ID: %1").arg(aliasId || "provider_name")
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    wrapMode: Text.WordWrap
                }

                Item { height: Theme.paddingMedium }

                ComboBox {
                    id: providerTypeComboBox
                    label: qsTr("Provider type")
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    x: Theme.horizontalPageMargin
                    currentIndex: {
                        var types = ["openai", "anthropic", "gemini", "ollama", "local"];
                        return types.indexOf(providerType);
                    }
                    menu: ContextMenu {
                        MenuItem {
                            text: qsTr("OpenAI Compatible")
                            onClicked: {
                                providerType = "openai";
                                apiUrl = "https://api.openai.com/v1";
                                serverPreset = "";
                                loadModelsForType("openai");
                            }
                        }
                        MenuItem {
                            text: qsTr("Anthropic Claude")
                            onClicked: {
                                providerType = "anthropic";
                                apiUrl = "https://api.anthropic.com/v1";
                                serverPreset = "";
                                loadModelsForType("anthropic");
                            }
                        }
                        MenuItem {
                            text: qsTr("Google Gemini")
                            onClicked: {
                                providerType = "gemini";
                                apiUrl = "https://generativelanguage.googleapis.com/v1beta/models";
                                serverPreset = "";
                                loadModelsForType("gemini");
                            }
                        }
                        MenuItem {
                            text: qsTr("Ollama Local")
                            onClicked: {
                                providerType = "ollama";
                                apiUrl = "https://ollama.com";
                                serverPreset = "";
                                loadModelsForType("ollama");
                            }
                        }
                        // Claude Generated: bmoe-server on the phone (docs/LOCAL_MODEL.md)
                        MenuItem {
                            text: qsTr("On this device")
                            onClicked: {
                                providerType = "local";
                                apiUrl = providerTypes["local"].base_url;
                                serverPreset = "";
                                if (contextWindow === 0) contextWindowField.text = "16384";
                                loadModelsForType("local");
                            }
                        }
                    }
                }

                // Claude Generated: state, start/stop and economy mode of the on-device server
                Loader {
                    id: localLoader
                    width: parent.width
                    active: isLocal
                    visible: isLocal
                    sourceComponent: Component {
                        LocalServerSettings {
                            width: localLoader.width
                            aliasId: dialog.aliasId
                            url: dialog.apiUrl
                            active: dialog.status === PageStatus.Active
                            // Start values; the first change made here replaces the binding
                            economyMode: dialog.economyMode
                            economyTools: dialog.economyTools
                            serverUnit: dialog.serverUnit
                            thinkingMode: dialog.thinkingMode
                            thinkingBudget: dialog.thinkingBudget
                            maxAnswerTokens: dialog.maxAnswerTokens
                            onEconomyModeChanged: dialog.economyMode = economyMode
                            onEconomyToolsChanged: dialog.economyTools = economyTools
                            onServerUnitChanged: dialog.serverUnit = serverUnit
                            onThinkingModeChanged: dialog.thinkingMode = thinkingMode
                            onThinkingBudgetChanged: dialog.thinkingBudget = thinkingBudget
                            onMaxAnswerTokensChanged: dialog.maxAnswerTokens = maxAnswerTokens
                        }
                    }
                }

                Item { height: Theme.paddingMedium }

                ComboBox {
                    id: serverPresetComboBox
                    label: qsTr("Server / endpoint")
                    visible: providerType === "openai" || providerType === "anthropic"
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    x: Theme.horizontalPageMargin
                    currentIndex: {
                        if (serverPreset === "official") return 0;
                        if (serverPreset === "ollama") return 1;
                        if (serverPreset === "custom") return 2;
                        return -1;
                    }
                    menu: ContextMenu {
                        MenuItem {
                            text: qsTr("Official API")
                            onClicked: {
                                serverPreset = "official";
                                if (providerType === "openai") apiUrl = "https://api.openai.com/v1";
                                else if (providerType === "anthropic") apiUrl = "https://api.anthropic.com/v1";
                            }
                        }
                        MenuItem {
                            text: qsTr("Ollama compatible")
                            onClicked: {
                                serverPreset = "ollama";
                                if (providerType === "openai") apiUrl = "https://ollama.com/v1";
                                else if (providerType === "anthropic") apiUrl = "https://ollama.com/v1";
                            }
                        }
                        MenuItem {
                            text: qsTr("Custom")
                            onClicked: {
                                serverPreset = "custom";
                                apiUrl = "";
                            }
                        }
                    }
                }

                Label {
                    visible: serverPresetComboBox.visible
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    text: qsTr("Select the API server to use")
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    wrapMode: Text.WordWrap
                }

                Item { height: Theme.paddingLarge }

                // Section 2: API Configuration
                SectionHeader {
                    text: qsTr("API configuration")
                }

                TextField {
                    id: apiUrlField
                    label: qsTr("API URL")
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    x: Theme.horizontalPageMargin
                    text: apiUrl
                    onTextChanged: apiUrl = text
                    placeholderText: qsTr("https://api.example.com/v1")
                }

                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    text: isLocal ? qsTr("Address of the server on this device. Change it only if the server uses another port.")
                                  : qsTr("Base URL for the API endpoint (automatically set based on provider type)")
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    wrapMode: Text.WordWrap
                }

                Item { height: Theme.paddingMedium }

                TextField {
                    id: apiKeyField
                    visible: !isLocal
                    label: qsTr("API key")
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    x: Theme.horizontalPageMargin
                    text: apiKey
                    onTextChanged: apiKey = text
                    echoMode: TextInput.Password
                    placeholderText: apiUrl.indexOf("localhost:11434") !== -1 ? qsTr("API key (optional for local Ollama)") : qsTr("Enter your API key…")
                }

                Label {
                    visible: !isLocal
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    text: apiUrl.indexOf("localhost:11434") !== -1 ? qsTr("Ollama doesn't require an API key for local use") : qsTr("Your API key for authentication (required for most providers)")
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    wrapMode: Text.WordWrap
                }

                // Claude Generated: link to provider signup / API key page
                BackgroundItem {
                    visible: providerSignupUrl !== ""
                    width: parent.width
                    height: Theme.itemSizeMedium
                    onClicked: Qt.openUrlExternally(providerSignupUrl)

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        x: Theme.horizontalPageMargin
                        width: parent.width - 2 * Theme.horizontalPageMargin
                        text: qsTr("Sign up or get API key")
                        color: Theme.highlightColor
                        font.pixelSize: Theme.fontSizeSmall
                    }
                }

                Label {
                    visible: providerSignupUrl !== ""
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    text: providerSignupUrl
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    wrapMode: Text.WordWrap
                }

                // Claude Generated: verify Ollama.com account (remote endpoints only)
                Button {
                    id: verifyAccountButton
                    visible: providerType === "ollama" && apiUrl.indexOf("localhost") === -1 && apiUrl.indexOf("127.0.0.1") === -1
                    text: checkingOllamaAccount ? qsTr("Checking account…") : qsTr("Verify account")
                    enabled: !checkingOllamaAccount && apiUrl.trim() !== "" && apiKey.trim() !== ""
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    anchors.horizontalCenter: parent.horizontalCenter
                    onClicked: verifyOllamaAccount()
                }

                Item { height: Theme.paddingSmall }

                Button {
                    id: fetchModelsButton
                    text: fetchingModels ? qsTr("Fetching models…") : qsTr("Fetch available models")
                    enabled: !fetchingModels && apiUrl.trim() !== ""
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    anchors.horizontalCenter: parent.horizontalCenter
                    onClicked: fetchModelsFromProvider()
                }

                Label {
                    visible: fetchingModels
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    text: qsTr("Fetching models from provider, please wait…")
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.highlightColor
                    wrapMode: Text.WordWrap
                    horizontalAlignment: Text.AlignHCenter
                }

                Item { height: Theme.paddingLarge }

                // Section 3: Model Selection
                SectionHeader {
                    text: qsTr("Model selection")
                }

                ComboBox {
                    id: favoriteModelComboBox
                    label: qsTr("Favorite model")
                    description: availableModels.length > 0 ?
                        qsTr("Select from %1 available models").arg(availableModels.length) :
                        qsTr("Optional — fetch models to choose, or set it later")
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    x: Theme.horizontalPageMargin
                    currentIndex: availableModels.indexOf(favoriteModel)
                    enabled: availableModels.length > 0 && !fetchingModels
                    menu: ContextMenu {
                        Repeater {
                            model: availableModels
                            MenuItem {
                                text: modelData
                                onClicked: {
                                    favoriteModel = modelData;
                                }
                            }
                        }
                    }
                }

                Item { height: Theme.paddingLarge }

                // Claude Generated: context window of this provider (compaction of long chats)
                SectionHeader {
                    text: qsTr("Context window")
                }

                ContextSizeCombo {
                    width: parent.width
                    label: qsTr("Common sizes")
                    zeroLabel: qsTr("Automatic")
                    tokens: contextWindow
                    onPresetChosen: contextWindowField.text = tokens > 0 ? String(tokens) : ""
                }

                TextField {
                    id: contextWindowField
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    x: Theme.horizontalPageMargin
                    // Set once: a binding would fight the typing (onTextChanged writes contextWindow)
                    Component.onCompleted: text = contextWindow > 0 ? String(contextWindow) : ""
                    placeholderText: qsTr("Automatic")
                    label: contextWindow > 0
                           ? qsTr("Default context window: %1 tokens").arg(formatTokens(contextWindow))
                           : qsTr("Default context window (for models without their own)")
                    inputMethodHints: Qt.ImhDigitsOnly
                    validator: RegExpValidator { regExp: /^[0-9]{0,9}$/ }
                    onTextChanged: {
                        var n = parseInt(text, 10)
                        contextWindow = isNaN(n) || n < 0 ? 0 : n
                    }
                    EnterKey.iconSource: "image://theme/icon-m-enter-close"
                    EnterKey.onClicked: focus = false
                }

                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    text: detectedWindow > 0
                          ? qsTr("Detected for %1: %2").arg(windowModel).arg(formatTokens(detectedWindow))
                          : qsTr("Not detected yet for this provider's model.")
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.highlightColor
                    wrapMode: Text.WordWrap
                }

                Label {
                    visible: windowModelOverride > 0
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    text: qsTr("%1 has its own value: %2 (this default does not apply to it).").arg(windowModel).arg(formatTokens(windowModelOverride))
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.highlightColor
                    wrapMode: Text.WordWrap
                }

                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    text: qsTr("Used to summarise long chats before they get too long. Applies to every model of this provider without its own value; set a model's own value by long-pressing it in the model picker. Leave on Automatic if the provider reports the window; a smaller number makes chats get summarised earlier.")
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    wrapMode: Text.WordWrap
                }

                Item { height: Theme.paddingLarge }

                // Section 4: Additional Settings
                SectionHeader {
                    text: qsTr("Additional settings")
                }

                TextField {
                    id: descriptionField
                    label: qsTr("Description (optional)")
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    x: Theme.horizontalPageMargin
                    text: description
                    onTextChanged: description = text
                    placeholderText: qsTr("Personal account, company proxy, etc.")
                }

                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    text: qsTr("Optional description to help identify this provider configuration")
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    wrapMode: Text.WordWrap
                }

                Item { height: Theme.paddingLarge }
            }
        }
    }

    function loadModelsForType(type) {
        // Nothing fetched yet for this type: surface the alias favorites so they stay
        // selectable until a real model list is fetched. Claude Generated
        availableModels = LLMApi.sortModelsByFavorites([], aliasId);
        if (availableModels.length > 0) {
            favoriteModel = availableModels[0];
        }
        DebugLogger.logVerbose("EditProviderAliasDialog", "Seeded " + availableModels.length + " favorite models for type: " + type);
    }

    function fetchModelsFromProvider() {
        if (!apiUrl.trim()) {
            DebugLogger.logError("EditProviderAliasDialog", "No API URL provided for model fetching");
            return;
        }

        fetchingModels = true;
        DebugLogger.logInfo("EditProviderAliasDialog", "Fetching models for type: " + providerType + " from: " + apiUrl);

        LLMApi.fetchModelsForType(providerType, apiUrl, apiKey.trim(), function(models) {
            fetchingModels = false;
            if (models.length > 0) {
                availableModels = LLMApi.sortModelsByFavorites(models, aliasId);
                if (favoriteModel === "" && availableModels.length > 0) {
                    favoriteModel = availableModels[0];
                }
                DebugLogger.logInfo("EditProviderAliasDialog", "Fetched " + models.length + " models successfully");
            } else {
                DebugLogger.logInfo("EditProviderAliasDialog", "No models returned for " + providerType);
            }
        }, function(error) {
            fetchingModels = false;
            DebugLogger.logError("EditProviderAliasDialog", "Model fetch failed: " + error);
        });
    }

    // Claude Generated: check the Ollama account tied to the current URL and API key.
    function verifyOllamaAccount() {
        if (!apiUrl.trim() || !apiKey.trim()) return;
        checkingOllamaAccount = true;
        LLMApi.checkOllamaAccount(apiUrl, apiKey.trim(), function(success, account, error) {
            checkingOllamaAccount = false;
            var title = success ? qsTr("Account verified") : qsTr("Account verification failed");
            var message = "";
            if (success && account) {
                message = qsTr("Name: %1").arg(account.name || "-") + "\n" +
                          qsTr("E-Mail: %1").arg(account.email || "-") + "\n" +
                          qsTr("Plan: %1").arg(account.plan || "-") + "\n" +
                          (account.subscriptionEnd
                              ? qsTr("Subscription until: %1").arg(Qt.formatDateTime(new Date(account.subscriptionEnd), "yyyy-MM-dd"))
                              : "");
            } else {
                message = error || qsTr("Could not verify account");
            }
            pageStack.push(Qt.resolvedUrl("InfoDialog.qml"), { "title": title, "message": message });
        });
    }

    Component.onCompleted: {
        DebugLogger.logVerbose("EditProviderAliasDialog", "Dialog opened for alias: " + aliasId);

        // First try to get real models from LLMApi
        var realModels = LLMApi.getAliasModels(aliasId);
        if (realModels && realModels.length > 0) {
            // Sort models with favorites first
            availableModels = LLMApi.sortModelsByFavorites(realModels, aliasId);
            DebugLogger.logInfo("EditProviderAliasDialog", "Loaded " + realModels.length + " real models from LLMApi");
        } else {
            // Fallback to default models
            loadModelsForType(providerType);
            DebugLogger.logInfo("EditProviderAliasDialog", "Using default models, will try to fetch real ones");

            // Try to fetch real models in background if API key is available
            var alias = LLMApi.getProviderAlias(aliasId);
            if (LLMApi.aliasCanListModels(alias)) {
                LLMApi.fetchModelsForAlias(aliasId);
            }
        }
    }

    onAccepted: {
        DebugLogger.logInfo("EditProviderAliasDialog", "Updating alias: " + aliasId + " (" + aliasName + ") with favorite model: " + favoriteModel
                            + ", context window: " + (contextWindow > 0 ? contextWindow : "automatic"));
    }
}
