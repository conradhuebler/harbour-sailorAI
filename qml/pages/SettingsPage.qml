// Copyright (C) 2024 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Settings page: provider management, photo/vision defaults, image and debug options.
// Restructured & translated with assistance from Claude (Claude Generated sections noted inline).

import QtQuick 2.0
import Sailfish.Silica 1.0
import Nemo.Configuration 1.0
import "../modules/Opal/DragDrop"
import "../js/LLMApi.js" as LLMApi
import "../js/DebugLogger.js" as DebugLogger

Page {
    id: settingsPage

    property string currentAliasId: ""
    property var availableAliases: []
    property var currentAlias: null

    // The provider rows render their favorites/type summary from plain JS expressions,
    // which do not re-evaluate on their own. The model picker now persists favorites
    // itself instead of handing back an accepted signal, so refresh whenever this page
    // comes back to the front - this also covers returning from Edit and Delete.
    // Claude Generated
    onStatusChanged: {
        if (status === PageStatus.Active) {
            loadAvailableAliases();
            loadCurrentAlias();
        }
    }

    // Configuration for debug level
    ConfigurationValue {
        id: debugLevelConfig
        key: "/SailorAI/debug_level"
        defaultValue: "1"
        onValueChanged: {
            DebugLogger.setDebugLevel(parseInt(value) || 1);
            DebugLogger.logInfo("SettingsPage", "Debug level changed to " + value);
        }
    }

    // Configuration for provider aliases
    ConfigurationValue {
        id: providerAliasesConfig
        key: "/SailorAI/provider_aliases"
        defaultValue: ""
    }

    ConfigurationValue {
        id: imageMaxDimensionConfig
        key: "/SailorAI/image_max_dimension"
        defaultValue: 1280
    }

    // Claude Generated: max Ollama web-tool iterations before a final answer is forced
    ConfigurationValue {
        id: maxToolIterConfig
        key: "/SailorAI/max_tool_iter"
        defaultValue: 8
    }

    // Claude Generated: instruct the model to answer in the device language
    ConfigurationValue {
        id: respondInSystemLanguageConfig
        key: "/SailorAI/respond_in_system_language"
        defaultValue: true
    }

    // Claude Generated: optionally tell the model the current date and time
    ConfigurationValue {
        id: includeDateTimeInSystemPromptConfig
        key: "/SailorAI/include_date_time_in_system_prompt"
        defaultValue: false
    }

    // Claude Generated: global web tool API keys
    ConfigurationValue {
        id: ollamaWebApiKeyConfig
        key: "/SailorAI/ollama_web_api_key"
        defaultValue: ""
    }
    ConfigurationValue {
        id: jinaApiKeyConfig
        key: "/SailorAI/jina_api_key"
        defaultValue: ""
    }
    ConfigurationValue { id: logToFileConfig; key: "/SailorAI/log_to_file"; defaultValue: false }
    ConfigurationValue { id: assistantChatsConfig; key: "/SailorAI/assistant_chats_enabled"; defaultValue: false }
    ConfigurationValue { id: assistantMailConfig; key: "/SailorAI/assistant_mail_enabled"; defaultValue: false }
    ConfigurationValue { id: assistantCalendarConfig; key: "/SailorAI/assistant_calendar_enabled"; defaultValue: false }
    ConfigurationValue { id: assistantCalendarWriteConfig; key: "/SailorAI/assistant_calendar_write"; defaultValue: false }
    // Claude Generated: compaction of long assistant conversations (0 = off) and the previous-day summary
    ConfigurationValue { id: assistantCompactTokensConfig; key: "/SailorAI/assistant_compact_tokens"; defaultValue: 16000 }
    ConfigurationValue { id: assistantCompactKeepConfig; key: "/SailorAI/assistant_compact_keep"; defaultValue: 8 }
    ConfigurationValue { id: assistantCarryOverConfig; key: "/SailorAI/assistant_carry_over"; defaultValue: true }
    // Claude Generated: ordered web-tool backend priority/fallback list as JSON, e.g.
    // [{"provider":"ollama","search":true,"fetch":true},{"provider":"jina","search":true,"fetch":true}].
    ConfigurationValue {
        id: webToolOrderConfig
        key: "/SailorAI/web_tool_order"
        defaultValue: ""
    }

    // Known web-tool backends. Extend this list when adding a new backend. Claude Generated
    property var knownWebToolBackends: ["ollama", "jina"]

    // Human-readable name for a backend id. Claude Generated
    function webToolBackendName(provider) {
        if (provider === "ollama") return qsTr("Ollama Cloud");
        if (provider === "jina") return qsTr("Jina AI");
        return provider;
    }

    // (Re)load the backend order into webToolOrderModel, ensuring every known backend
    // appears exactly once. A capability is enabled only when its flag is explicitly
    // true. Claude Generated
    function loadWebToolOrder() {
        var arr = [];
        var raw = webToolOrderConfig.value;
        if (raw && raw.length) {
            try { arr = JSON.parse(raw); } catch (e) {
                DebugLogger.logError("SettingsPage", "Invalid web_tool_order JSON: " + e);
            }
        }
        if (!Array.isArray(arr)) arr = [];
        var firstRun = !arr.length;
        // Append any known backend missing from the stored order. On first run new backends are
        // enabled (build the default chain); for an existing config they are added disabled so a
        // future backend never turns itself on silently. Claude Generated
        for (var k = 0; k < knownWebToolBackends.length; k++) {
            var present = false;
            for (var j = 0; j < arr.length; j++) {
                if (arr[j] && arr[j].provider === knownWebToolBackends[k]) { present = true; break; }
            }
            if (!present) arr.push({ provider: knownWebToolBackends[k], search: firstRun, fetch: firstRun });
        }
        webToolOrderModel.clear();
        for (var i = 0; i < arr.length; i++) {
            if (!arr[i] || knownWebToolBackends.indexOf(arr[i].provider) === -1) continue;
            webToolOrderModel.append({ provider: arr[i].provider,
                                       search: arr[i].search === true,
                                       fetch: arr[i].fetch === true });
        }
        // Materialize the first-run default immediately so the chat tool loop sees the same
        // backend list the settings UI shows (it reads only the stored config). Claude Generated
        if (firstRun) saveWebToolOrder();
    }

    // Serialize webToolOrderModel back to the config. Claude Generated
    function saveWebToolOrder() {
        var arr = [];
        for (var i = 0; i < webToolOrderModel.count; i++) {
            var e = webToolOrderModel.get(i);
            arr.push({ provider: e.provider, search: e.search, fetch: e.fetch });
        }
        webToolOrderConfig.value = JSON.stringify(arr);
        DebugLogger.logInfo("SettingsPage", "Saved web tool order: " + webToolOrderConfig.value);
    }

    // Bumped on every reorder/toggle/key change so delegate status bindings re-evaluate. Claude Generated
    property int webToolOrderRevision: 0

    // One-line status shown under each backend name in the priority list, summarizing which
    // capabilities are on and whether an API key is set. Claude Generated
    function webToolBackendStatus(provider, search, fetch) {
        webToolOrderRevision; // dependency
        var caps;
        if (search && fetch) caps = qsTr("Search + Fetch");
        else if (search) caps = qsTr("Search only");
        else if (fetch) caps = qsTr("Fetch only");
        else return qsTr("Disabled");
        var key = (provider === "ollama") ? (ollamaWebApiKeyConfig.value || "")
                                          : (jinaApiKeyConfig.value || "");
        return caps + (key.length > 0 ? " · " + qsTr("API key set") : " · " + qsTr("no API key"));
    }

    // Find an existing Ollama chat-provider alias that carries an API key, so its key can be
    // imported into the (decoupled) global Ollama web-tools key. Returns {key, name} or null.
    // Claude Generated
    function findOllamaProviderKey() {
        var ids = LLMApi.getProviderAliases();
        for (var i = 0; i < ids.length; i++) {
            var a = LLMApi.getProviderAlias(ids[i]);
            if (a && a.type === "ollama" && a.api_key && a.api_key.length > 0) {
                return { key: a.api_key, name: a.name || ids[i] };
            }
        }
        return null;
    }

    // Open the per-backend config dialog (search/fetch toggles + API key) for a list row. Claude Generated
    function openWebToolBackend(index) {
        var e = webToolOrderModel.get(index);
        var provider = e.provider;
        var isOllama = (provider === "ollama");
        var keyVal = isOllama ? (ollamaWebApiKeyConfig.value || "") : (jinaApiKeyConfig.value || "");
        // Offer to import the key from a configured Ollama chat provider (only if it differs). Claude Generated
        var imp = isOllama ? findOllamaProviderKey() : null;
        var dlg = pageStack.push(Qt.resolvedUrl("../dialogs/WebToolBackendDialog.qml"), {
            backendName: webToolBackendName(provider),
            provider: provider,
            searchEnabled: e.search === true,
            fetchEnabled: e.fetch === true,
            apiKey: keyVal,
            keyLabel: isOllama ? qsTr("Ollama web tools API key (optional)")
                               : qsTr("Jina API key (optional)"),
            keyPlaceholder: isOllama ? qsTr("Used for web_search / web_fetch via Ollama Cloud")
                                     : qsTr("Needed for Jina Search; Jina Reader works without a key"),
            keyHelp: isOllama ? qsTr("Required for web_search and web_fetch via Ollama Cloud.")
                              : qsTr("Jina Reader (web_fetch) works without a key; a key enables Jina Search."),
            importKey: (imp && imp.key !== keyVal) ? imp.key : "",
            importLabel: (imp && imp.key !== keyVal) ? qsTr("Import key from %1").arg(imp.name) : ""
        });
        dlg.accepted.connect(function() {
            webToolOrderModel.setProperty(index, "search", dlg.searchEnabled);
            webToolOrderModel.setProperty(index, "fetch", dlg.fetchEnabled);
            if (isOllama) ollamaWebApiKeyConfig.value = dlg.apiKey;
            else jinaApiKeyConfig.value = dlg.apiKey;
            saveWebToolOrder();
            webToolOrderRevision++;
        });
    }

    ListModel { id: webToolOrderModel }

    // Claude Generated: photo-action behaviour and dedicated vision model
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

    // Claude Generated: general default model for new chats (any provider)
    ConfigurationValue {
        id: defaultProviderAliasConfig
        key: "/SailorAI/default_provider_alias"
        defaultValue: ""
    }

    ConfigurationValue {
        id: defaultModelConfig
        key: "/SailorAI/default_model"
        defaultValue: ""
    }

    function loadAvailableAliases() {
        availableAliases = [];
        availableAliases = LLMApi.getProviderAliases();
        DebugLogger.logInfo("SettingsPage", "Loaded " + availableAliases.length + " provider aliases");

        if (availableAliases.length > 0) {
            if (!currentAliasId || availableAliases.indexOf(currentAliasId) === -1) {
                currentAliasId = availableAliases[0];
            }
            loadCurrentAlias();
        }
    }

    function loadCurrentAlias() {
        if (currentAliasId) {
            currentAlias = LLMApi.getProviderAlias(currentAliasId);
            if (currentAlias) {
                DebugLogger.logVerbose("SettingsPage", "Loaded alias: " + currentAliasId);
            }
        }
    }

    // Favorites are curated in the model picker's "curate" mode: the row tap toggles the
    // star instead of selecting. The picker persists each change itself, so there is no
    // accepted-handler to save here - the refresh happens in onStatusChanged when this
    // page becomes active again. Claude Generated
    function manageFavorites(aliasId) {
        var alias = LLMApi.getProviderAlias(aliasId);
        if (!alias) return;

        pageStack.push(Qt.resolvedUrl("ModelPickerPage.qml"), {
            "headerTitle": qsTr("Favorite models"),
            "headerDescription": alias.name,
            "mode": "curate",
            "aliasFilter": aliasId
        });
    }

    function createNewAlias() {
        var dialog = pageStack.push(Qt.resolvedUrl("../dialogs/AddProviderAliasDialog.qml"));
        dialog.accepted.connect(function() {
            DebugLogger.logInfo("SettingsPage", "Attempting to create alias: " + dialog.aliasId);
            if (LLMApi.addProviderAlias(dialog.aliasId, dialog.aliasName, dialog.providerType, dialog.apiUrl, dialog.apiKey, "", dialog.description, 10000, dialog.favoriteModel, false)) {
                var savedConfig = LLMApi.saveProviderAliases();
                providerAliasesConfig.value = savedConfig;
                DebugLogger.logInfo("SettingsPage", "Saved config length: " + savedConfig.length);
                loadAvailableAliases();
                currentAliasId = dialog.aliasId;
                loadCurrentAlias();
                DebugLogger.logInfo("SettingsPage", "Created new alias: " + dialog.aliasId + " with API key: " + (dialog.apiKey ? "***set***" : "empty") + " and favorite model: " + dialog.favoriteModel);
            } else {
                DebugLogger.logError("SettingsPage", "Failed to create alias: " + dialog.aliasId);
            }
        });
    }

    function editAlias(aliasId) {
        var alias = LLMApi.getProviderAlias(aliasId);
        if (!alias) return;
        var dialog = pageStack.push(Qt.resolvedUrl("../dialogs/EditProviderAliasDialog.qml"), {
            "aliasId": aliasId,
            "aliasName": alias.name,
            "providerType": alias.type,
            "apiUrl": alias.url,
            "apiKey": alias.api_key,
            "description": alias.description,
            "favoriteModel": alias.favoriteModel
        });
        dialog.accepted.connect(function() {
            if (LLMApi.updateProviderAlias(aliasId, dialog.aliasName, dialog.apiUrl, dialog.apiKey, dialog.description, 10000, dialog.favoriteModel, false)) {
                providerAliasesConfig.value = LLMApi.saveProviderAliases();
                loadAvailableAliases();
                DebugLogger.logInfo("SettingsPage", "Updated alias: " + aliasId);
            }
        });
    }

    function deleteAlias(aliasId) {
        if (LLMApi.removeProviderAlias(aliasId)) {
            providerAliasesConfig.value = LLMApi.saveProviderAliases();
            loadAvailableAliases();
            DebugLogger.logInfo("SettingsPage", "Deleted alias: " + aliasId);
        }
    }

    function testAliasConnection(aliasId) {
        var alias = LLMApi.getProviderAlias(aliasId);
        LLMApi.checkAliasAvailability(aliasId, function(available, status) {
            var resultMessage = qsTr("Provider: %1").arg(alias ? alias.name : aliasId) + "\n";
            resultMessage += qsTr("Status: %1").arg(available ? qsTr("✓ Available") : "✗ " + status) + "\n";
            resultMessage += qsTr("URL: %1").arg(alias ? alias.url : qsTr("Unknown"));

            pageStack.push(Qt.resolvedUrl("../dialogs/InfoDialog.qml"), {
                "title": qsTr("Connection Test"),
                "message": resultMessage
            });
        });
    }

    Component.onCompleted: {
        DebugLogger.setDebugLevel(parseInt(debugLevelConfig.value) || 1);
        DebugLogger.logNormal("SettingsPage", "Settings page loaded");
        loadAvailableAliases();
        loadWebToolOrder();
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height

        PullDownMenu {
            MenuItem {
                text: qsTr("Add provider")
                onClicked: createNewAlias()
            }
        }

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingSmall

            PageHeader {
                title: qsTr("Settings")
            }

            // --- Providers (most important, on top) ---
            SectionHeader {
                text: qsTr("Providers")
            }

            Label {
                visible: availableAliases.length === 0
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WordWrap
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryColor
                text: qsTr("No providers yet. Pull down to add one and choose its type.")
            }

            Repeater {
                model: availableAliases

                delegate: ListItem {
                    id: providerItem
                    width: parent.width
                    contentHeight: Theme.itemSizeMedium

                    // The row shows plumbing (type, API key, availability), so it opens
                    // plumbing. Favorites moved to the model picker. Claude Generated
                    onClicked: {
                        currentAliasId = modelData;
                        loadCurrentAlias();
                        editAlias(modelData);
                    }

                    Row {
                        anchors.left: parent.left
                        anchors.leftMargin: Theme.horizontalPageMargin
                        anchors.right: parent.right
                        anchors.rightMargin: Theme.horizontalPageMargin
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Theme.paddingMedium

                        Label {
                            id: statusIcon
                            anchors.verticalCenter: parent.verticalCenter
                            width: Theme.iconSizeSmall
                            horizontalAlignment: Text.AlignHCenter
                            font.pixelSize: Theme.fontSizeMedium
                            text: {
                                var status = LLMApi.getAliasAvailability(modelData);
                                switch (status) {
                                    case "available": return "✓";
                                    case "checking": return "⚠";
                                    case "no_key": return "⚷";
                                    case "error":
                                    case "timeout": return "✗";
                                    default: return "○";
                                }
                            }
                            color: {
                                var status = LLMApi.getAliasAvailability(modelData);
                                switch (status) {
                                    case "available": return Theme.primaryColor;
                                    case "checking": return Theme.highlightColor;
                                    case "error":
                                    case "timeout": return Theme.errorColor;
                                    default: return Theme.secondaryColor;
                                }
                            }
                        }

                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - Theme.iconSizeSmall - Theme.paddingMedium

                            Label {
                                text: {
                                    var alias = LLMApi.getProviderAlias(modelData);
                                    return alias ? alias.name : modelData;
                                }
                                color: providerItem.highlighted ? Theme.highlightColor : Theme.primaryColor
                                font.pixelSize: Theme.fontSizeMedium
                                width: parent.width
                                truncationMode: TruncationMode.Fade
                            }

                            Label {
                                text: {
                                    var alias = LLMApi.getProviderAlias(modelData);
                                    if (!alias) return "";
                                    var parts = [];
                                    parts.push(qsTr("Type: %1").arg(alias.type));
                                    var favorites = LLMApi.getAliasFavoriteModels(modelData);
                                    if (favorites && favorites.length > 0) {
                                        if (favorites.length === 1) {
                                            parts.push(qsTr("Favorite: ★ %1").arg(favorites[0]));
                                        } else {
                                            parts.push(qsTr("Favorites: ★ %1").arg(favorites.length));
                                        }
                                    }
                                    if (alias.api_key) {
                                        parts.push(qsTr("API key set"));
                                    }
                                    return parts.join("  ·  ");
                                }
                                color: Theme.secondaryColor
                                font.pixelSize: Theme.fontSizeExtraSmall
                                width: parent.width
                                truncationMode: TruncationMode.Fade
                            }
                        }
                    }

                    menu: ContextMenu {
                        MenuItem {
                            text: qsTr("Manage favorites")
                            onClicked: manageFavorites(modelData)
                        }
                        MenuItem {
                            text: qsTr("Edit")
                            onClicked: editAlias(modelData)
                        }
                        MenuItem {
                            text: qsTr("Test connection")
                            onClicked: testAliasConnection(modelData)
                        }
                        MenuItem {
                            text: qsTr("Delete")
                            onClicked: {
                                var alias = LLMApi.getProviderAlias(modelData);
                                var nm = alias ? alias.name : modelData;
                                providerItem.remorseAction(qsTr("Deleting %1").arg(nm), function() {
                                    deleteAlias(modelData);
                                }, 5000);
                            }
                        }
                    }
                }
            }

            // --- Default model (general, any provider) ---
            SectionHeader {
                text: qsTr("Default model")
            }

            ValueButton {
                id: defaultModelButton
                width: parent.width
                label: qsTr("Model for new chats")
                value: {
                    var a = defaultProviderAliasConfig.value;
                    var m = defaultModelConfig.value;
                    if (a && m) {
                        var alias = LLMApi.getProviderAlias(a);
                        return (alias ? alias.name : a) + " · " + m;
                    }
                    return qsTr("Not set");
                }
                onClicked: {
                    var picker = pageStack.push(Qt.resolvedUrl("ModelPickerPage.qml"), {
                        "headerTitle": qsTr("Model for new chats"),
                        "selectedAliasId": defaultProviderAliasConfig.value,
                        "selectedModel": defaultModelConfig.value
                    });
                    picker.modelSelected.connect(function(aliasId, model) {
                        defaultProviderAliasConfig.value = aliasId;
                        defaultModelConfig.value = model;
                        DebugLogger.logInfo("SettingsPage", "Default model set: " + aliasId + " / " + model);
                    });
                }
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WordWrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: qsTr("New chats start with this model, regardless of provider.")
            }

            // --- Photo & Vision ---
            SectionHeader {
                text: qsTr("Photo & Vision")
            }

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
                        DebugLogger.logInfo("SettingsPage", "Vision default set: " + aliasId + " / " + model);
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

            // --- Images ---
            SectionHeader {
                text: qsTr("Images")
            }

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

            // --- Advanced ---
            SectionHeader {
                text: qsTr("Advanced")
            }

            ComboBox {
                id: debugLevelComboBox
                label: qsTr("Debug level")
                width: parent.width
                currentIndex: parseInt(debugLevelConfig.value) || 1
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

            // Claude Generated: diagnostic log readable from outside (see LogFile.qml)
            TextSwitch {
                text: qsTr("Write log file")
                description: qsTr("For troubleshooting: keeps the latest log lines (tool calls, errors) in a file in the app's data folder. Off by default; it may contain search terms and folder names.")
                checked: logToFileConfig.value === true || logToFileConfig.value === "true"
                onClicked: logToFileConfig.value = checked
            }

            // --- Web tools ---
            SectionHeader {
                text: qsTr("Web tools")
            }

            // Claude Generated: drag-and-drop priority/fallback list of web-tool backends
            // (Opal.DragDrop). The first enabled backend is tried first; if a call fails, the
            // next enabled backend is used as a fallback.
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WordWrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: qsTr("Drag to set priority. The topmost enabled backend is used first; if it fails, the next enabled one is tried.")
            }

            SilicaListView {
                id: webToolOrderView
                width: parent.width
                height: contentHeight
                interactive: false
                model: webToolOrderModel

                ViewDragHandler {
                    id: webToolDragHandler
                    listView: webToolOrderView
                    onItemDropped: {
                        saveWebToolOrder();
                        webToolOrderRevision++;
                    }
                }

                delegate: ListItem {
                    id: webToolDelegate
                    contentHeight: Theme.itemSizeMedium
                    width: webToolOrderView.width
                    // Tap the row to configure this backend (search/fetch toggles + API key).
                    onClicked: openWebToolBackend(index)

                    Column {
                        anchors {
                            verticalCenter: parent.verticalCenter
                            left: parent.left
                            leftMargin: Theme.horizontalPageMargin
                            right: dragHandle.left
                            rightMargin: Theme.paddingMedium
                        }

                        Label {
                            width: parent.width
                            text: webToolBackendName(model.provider)
                            color: webToolDelegate.highlighted ? Theme.highlightColor
                                   : ((model.search || model.fetch) ? Theme.primaryColor : Theme.secondaryColor)
                            truncationMode: TruncationMode.Fade
                        }
                        Label {
                            width: parent.width
                            text: webToolBackendStatus(model.provider, model.search, model.fetch)
                            color: Theme.secondaryColor
                            font.pixelSize: Theme.fontSizeExtraSmall
                            truncationMode: TruncationMode.Fade
                        }
                    }

                    DragHandle {
                        id: dragHandle
                        anchors {
                            verticalCenter: parent.verticalCenter
                            right: parent.right
                            rightMargin: Theme.horizontalPageMargin
                        }
                        moveHandler: DelegateDragHandler {
                            viewHandler: webToolDragHandler
                            handledItem: webToolDelegate
                            modelIndex: index
                        }
                    }
                }
            }

            // Claude Generated: cap for the web_search / web_fetch agent loop
            ComboBox {
                id: maxToolIterComboBox
                label: qsTr("Max web tool iterations")
                description: qsTr("How many web_search / web_fetch rounds a model may run before a final answer is forced.")
                width: parent.width
                currentIndex: {
                    var v = parseInt(maxToolIterConfig.value) || 8;
                    if (v <= 3) return 0;
                    if (v <= 5) return 1;
                    if (v <= 8) return 2;
                    if (v <= 10) return 3;
                    return 4;
                }
                menu: ContextMenu {
                    MenuItem {
                        text: qsTr("3 — minimal")
                        onClicked: maxToolIterConfig.value = 3;
                    }
                    MenuItem {
                        text: qsTr("5 — low")
                        onClicked: maxToolIterConfig.value = 5;
                    }
                    MenuItem {
                        text: qsTr("8 — default")
                        onClicked: maxToolIterConfig.value = 8;
                    }
                    MenuItem {
                        text: qsTr("10 — high")
                        onClicked: maxToolIterConfig.value = 10;
                    }
                    MenuItem {
                        text: qsTr("15 — maximum")
                        onClicked: maxToolIterConfig.value = 15;
                    }
                }
            }

            // Claude Generated: answer in the device language regardless of question language
            TextSwitch {
                id: respondInSystemLanguageSwitch
                text: qsTr("Answer in system language")
                description: qsTr("Tell the model to always reply in the device language (%1).").arg(Qt.locale().nativeLanguageName)
                checked: respondInSystemLanguageConfig.value === true || respondInSystemLanguageConfig.value === "true"
                onClicked: respondInSystemLanguageConfig.value = checked
            }

            // Claude Generated: optionally include current date and time in the system prompt
            TextSwitch {
                id: includeDateTimeInSystemPromptSwitch
                text: qsTr("Include current date and time")
                description: qsTr("Tell the model the current date and time for each request.")
                checked: includeDateTimeInSystemPromptConfig.value === true || includeDateTimeInSystemPromptConfig.value === "true"
                onClicked: includeDateTimeInSystemPromptConfig.value = checked
            }

            // Claude Generated: folders (device / Nextcloud) the assistant may read
            SectionHeader {
                text: qsTr("Assistant")
            }

            BackgroundItem {
                width: parent.width
                onClicked: pageStack.push(Qt.resolvedUrl("AssistantFoldersPage.qml"))

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    truncationMode: TruncationMode.Fade
                    text: qsTr("Assistant folders")
                }
            }

            BackgroundItem {
                width: parent.width
                onClicked: pageStack.push(Qt.resolvedUrl("AssistantMemoryPage.qml"))

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    truncationMode: TruncationMode.Fade
                    text: qsTr("Assistant memory")
                }
            }

            TextSwitch {
                id: assistantCalendarSwitch
                text: qsTr("Calendar access")
                description: qsTr("The assistant may look up events in your Sailfish calendar, including synced accounts.")
                checked: assistantCalendarConfig.value === true || assistantCalendarConfig.value === "true"
                onClicked: assistantCalendarConfig.value = checked
            }

            TextSwitch {
                text: qsTr("Allow creating events")
                description: qsTr("Off by default. When on, the assistant may add new events to your default calendar.")
                enabled: assistantCalendarSwitch.checked
                checked: assistantCalendarWriteConfig.value === true || assistantCalendarWriteConfig.value === "true"
                onClicked: assistantCalendarWriteConfig.value = checked
            }

            TextSwitch {
                text: qsTr("Chat history access")
                description: qsTr("The assistant may read your earlier conversations (assistant days and normal chats, not task runs). Read only. What it reads is sent to the AI provider.")
                checked: assistantChatsConfig.value === true || assistantChatsConfig.value === "true"
                onClicked: assistantChatsConfig.value = checked
            }

            TextSwitch {
                text: qsTr("Mail access")
                description: qsTr("The assistant may read your mails (all accounts in the Sailfish mail app). Read only. What it reads is sent to the AI provider of the chat.")
                checked: assistantMailConfig.value === true || assistantMailConfig.value === "true"
                onClicked: assistantMailConfig.value = checked
            }

            // Claude Generated: compaction of long assistant conversations (see docs/ASSISTANT.md)
            ComboBox {
                id: compactTokensComboBox
                width: parent.width
                label: qsTr("Compact long conversations at")
                description: qsTr("When the text sent to the model would be longer (estimated), older messages are summarised for the model. The chat keeps showing all messages.")
                property var values: [0, 8000, 16000, 32000, 64000]
                currentIndex: {
                    var v = parseInt(assistantCompactTokensConfig.value, 10)
                    if (isNaN(v)) v = 16000
                    var i = values.indexOf(v)
                    return i >= 0 ? i : 2
                }
                menu: ContextMenu {
                    MenuItem { text: qsTr("Off"); onClicked: assistantCompactTokensConfig.value = 0 }
                    MenuItem { text: qsTr("%1k tokens").arg(8); onClicked: assistantCompactTokensConfig.value = 8000 }
                    MenuItem { text: qsTr("%1k tokens").arg(16); onClicked: assistantCompactTokensConfig.value = 16000 }
                    MenuItem { text: qsTr("%1k tokens").arg(32); onClicked: assistantCompactTokensConfig.value = 32000 }
                    MenuItem { text: qsTr("%1k tokens").arg(64); onClicked: assistantCompactTokensConfig.value = 64000 }
                }
            }

            ComboBox {
                width: parent.width
                enabled: compactTokensComboBox.currentIndex > 0
                label: qsTr("Keep recent messages verbatim")
                property var values: [4, 8, 12, 16]
                currentIndex: {
                    var v = parseInt(assistantCompactKeepConfig.value, 10)
                    var i = values.indexOf(isNaN(v) ? 8 : v)
                    return i >= 0 ? i : 1
                }
                menu: ContextMenu {
                    MenuItem { text: "4"; onClicked: assistantCompactKeepConfig.value = 4 }
                    MenuItem { text: "8"; onClicked: assistantCompactKeepConfig.value = 8 }
                    MenuItem { text: "12"; onClicked: assistantCompactKeepConfig.value = 12 }
                    MenuItem { text: "16"; onClicked: assistantCompactKeepConfig.value = 16 }
                }
            }

            TextSwitch {
                text: qsTr("Summary of the previous day")
                description: qsTr("Today's assistant conversation starts with a short summary of the last earlier day, made once by the chat's model.")
                checked: assistantCarryOverConfig.value === true || assistantCarryOverConfig.value === "true"
                onClicked: assistantCarryOverConfig.value = checked
            }

            Item {
                width: parent.width
                height: Theme.paddingLarge
            }
        }
    }
}
