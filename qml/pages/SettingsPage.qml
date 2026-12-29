// Copyright (C) 2024 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Settings page: providers and the model for new chats; everything else on sub-pages
// (Chat, Web tools, Assistant, Notifications, Diagnostics, About), each row with one line of state.
// Restructured & translated with assistance from Claude (Claude Generated sections noted inline).

import QtQuick 2.0
import Sailfish.Silica 1.0
import Nemo.Configuration 1.0
import "../components"
import "../js/LLMApi.js" as LLMApi
import "../js/DebugLogger.js" as DebugLogger

Page {
    id: settingsPage

    // Claude Generated: every page follows the device orientation (CLAUDE.md "Orientation")
    allowedOrientations: Orientation.All

    // Lets GettingStartedPage return to this page instead of stacking a second one. Claude Generated
    readonly property bool isSettingsPage: true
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
            DebugLogger.setDebugLevel(DebugLogger.parseDebugLevel(value));   // 0 stays 0 (Claude Generated)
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

    // Read here only for the one-line states of the sub-page rows (UX_REVIEW F8); the
    // settings themselves live in ChatSettingsPage, WebToolsSettingsPage,
    // AssistantSettingsPage and DiagnosticsSettingsPage with the same keys and defaults.
    // Claude Generated
    ConfigurationValue { id: logToFileConfig; key: "/SailorAI/log_to_file"; defaultValue: false }
    ConfigurationValue { id: respondInSystemLanguageConfig; key: "/SailorAI/respond_in_system_language"; defaultValue: true }
    ConfigurationValue { id: includeDateTimeInSystemPromptConfig; key: "/SailorAI/include_date_time_in_system_prompt"; defaultValue: false }
    ConfigurationValue { id: assistantChatsConfig; key: "/SailorAI/assistant_chats_enabled"; defaultValue: false }
    ConfigurationValue { id: assistantMailConfig; key: "/SailorAI/assistant_mail_enabled"; defaultValue: false }
    ConfigurationValue { id: assistantCalendarConfig; key: "/SailorAI/assistant_calendar_enabled"; defaultValue: false }
    ConfigurationValue { id: assistantCalendarWriteConfig; key: "/SailorAI/assistant_calendar_write"; defaultValue: false }
    ConfigurationValue { id: assistantCalendarNotebookConfig; key: "/SailorAI/assistant_calendar_write_notebook"; defaultValue: "" }
    ConfigurationValue { id: assistantCalendarNotebookNameConfig; key: "/SailorAI/assistant_calendar_write_notebook_name"; defaultValue: "" }
    // Notifications (NotificationSettingsPage, MailWatchPage), all off by default. Claude Generated
    ConfigurationValue { id: notifyDueConfig; key: "/SailorAI/notify_due_enabled"; defaultValue: false }
    ConfigurationValue { id: notifyRunConfig; key: "/SailorAI/notify_run_enabled"; defaultValue: false }
    ConfigurationValue { id: notifyTodoConfig; key: "/SailorAI/notify_todo_enabled"; defaultValue: false }
    ConfigurationValue { id: notifyAnswerConfig; key: "/SailorAI/notify_answer_enabled"; defaultValue: false }
    ConfigurationValue { id: mailWatchConfig; key: "/SailorAI/mailwatch_enabled"; defaultValue: false }
    ConfigurationValue { id: mailRateConfig; key: "/SailorAI/mailwatch_rate_enabled"; defaultValue: false }
    ConfigurationValue { id: mailRateModelConfig; key: "/SailorAI/mailwatch_rate_model"; defaultValue: "" }
    // Ordered web-tool backend priority/fallback list as JSON (see WebToolsSettingsPage)
    ConfigurationValue {
        id: webToolOrderConfig
        key: "/SailorAI/web_tool_order"
        defaultValue: ""
    }

    // Known web-tool backends; keep in step with WebToolsSettingsPage.knownWebToolBackends.
    // Claude Generated
    property var knownWebToolBackends: ["ollama", "jina"]

    // Opening Settings has always materialized the first-run default backend order (all
    // known backends with search and fetch on), so the chat tool loop finds backends without
    // the user visiting the web-tools list. The list moved to WebToolsSettingsPage; this keeps
    // that behaviour: it writes the same default only when the stored order is unset,
    // invalid or empty, i.e. exactly the "firstRun" case of
    // WebToolsSettingsPage.loadWebToolOrder(). Claude Generated
    function ensureWebToolOrder() {
        var arr = [];
        var raw = webToolOrderConfig.value;
        if (raw && raw.length) {
            try { arr = JSON.parse(raw); } catch (e) {
                DebugLogger.logError("SettingsPage", "Invalid web_tool_order JSON: " + e);
            }
        }
        if (Array.isArray(arr) && arr.length) return;
        var def = [];
        for (var k = 0; k < knownWebToolBackends.length; k++)
            def.push({ provider: knownWebToolBackends[k], search: true, fetch: true });
        webToolOrderConfig.value = JSON.stringify(def);
        DebugLogger.logInfo("SettingsPage", "Saved web tool order: " + webToolOrderConfig.value);
    }

    function isOn(v) { return v === true || v === "true" }

    // Claude Generated: folders (device and Nextcloud) are used by the assistant and, per chat, by normal
    // chats, so they are set up here and not under Assistant. Same keys as AssistantFoldersPage.
    ConfigurationValue { id: foldersConfig; key: "/SailorAI/assistant_folders"; defaultValue: "" }
    ConfigurationValue { id: legacyEnabled; key: "/SailorAI/nextcloud_enabled"; defaultValue: false }
    ConfigurationValue { id: legacyServer; key: "/SailorAI/nextcloud_server"; defaultValue: "" }
    ConfigurationValue { id: legacyUser; key: "/SailorAI/nextcloud_user"; defaultValue: "" }
    ConfigurationValue { id: legacyPassword; key: "/SailorAI/nextcloud_app_password"; defaultValue: "" }
    ConfigurationValue { id: legacyRoot; key: "/SailorAI/nextcloud_root"; defaultValue: "" }
    ConfigurationValue { id: legacyWrite; key: "/SailorAI/nextcloud_write_allowed"; defaultValue: false }
    readonly property var usableFolders: LLMApi.usableFolders(LLMApi.parseAssistantFolders(foldersConfig.value, {
        enabled: isOn(legacyEnabled.value), server: legacyServer.value, user: legacyUser.value,
        password: legacyPassword.value, root: legacyRoot.value, writeAllowed: isOn(legacyWrite.value)
    }))

    // One line of state under each sub-page row (UX_REVIEW F8). It reads config values, so
    // the bindings that call it update when a sub-page changes a setting. Claude Generated
    function subPageState(key) {
        if (key === "chat") {
            var parts = [];
            if (isOn(respondInSystemLanguageConfig.value))
                parts.push(qsTr("Answers in %1").arg(Qt.locale().nativeLanguageName));
            if (isOn(includeDateTimeInSystemPromptConfig.value))
                parts.push(qsTr("with date and time"));
            var dim = parseInt(imageMaxDimensionConfig.value, 10);
            parts.push(dim >= 99999 ? qsTr("images unchanged") : qsTr("images up to %1 px").arg(dim));
            return parts.join(" · ");
        }
        if (key === "folders") {
            return usableFolders.length > 0 ? qsTr("%n folder(s) available", "", usableFolders.length)
                                            : qsTr("None yet. Device or Nextcloud folders.");
        }
        if (key === "web") {
            var arr = [];
            try { arr = JSON.parse(webToolOrderConfig.value || "[]"); } catch (e) { arr = []; }
            if (!Array.isArray(arr)) arr = [];
            var names = [];
            for (var i = 0; i < arr.length; i++) {
                if (!arr[i] || !(arr[i].search === true || arr[i].fetch === true)) continue;
                if (arr[i].provider === "ollama") names.push(qsTr("Ollama Cloud"));
                else if (arr[i].provider === "jina") names.push(qsTr("Jina AI"));
            }
            return names.length ? names.join(" → ") : qsTr("No backend switched on");
        }
        if (key === "assistant") {
            var on = [];
            if (isOn(assistantCalendarConfig.value)) {
                on.push(qsTr("Calendar"));
                // Claude Generated: whether and where the assistant may add events
                if (isOn(assistantCalendarWriteConfig.value))
                    on.push(String(assistantCalendarNotebookConfig.value || "")
                            ? qsTr("new events into “%1”").arg(String(assistantCalendarNotebookNameConfig.value || "") || qsTr("(unnamed calendar)"))
                            : qsTr("new events: no calendar chosen"));
            }
            if (isOn(assistantMailConfig.value)) on.push(qsTr("Mail"));
            if (isOn(assistantChatsConfig.value)) on.push(qsTr("Chat history"));
            return on.length ? on.join(" · ") + " · " + qsTr("notes")
                             : qsTr("Notes, calendar, mail, chat history");
        }
        if (key === "notifications") {
            var kinds = 0;
            if (isOn(notifyDueConfig.value)) kinds++;
            if (isOn(notifyRunConfig.value)) kinds++;
            if (isOn(notifyTodoConfig.value)) kinds++;
            if (isOn(notifyAnswerConfig.value)) kinds++;
            if (isOn(mailWatchConfig.value)) kinds++;
            if (isOn(mailWatchConfig.value) && isOn(mailRateConfig.value) && String(mailRateModelConfig.value || "") !== "") kinds++;
            return kinds === 0 ? qsTr("Off") : qsTr("%n kind(s) on", "", kinds);
        }
        if (key === "diagnostics") {
            var level = parseInt(debugLevelConfig.value, 10);
            return qsTr("Debug level %1").arg(isNaN(level) ? 1 : level)
                   + (isOn(logToFileConfig.value) ? " · " + qsTr("log file on") : "");
        }
        if (key === "about") return qsTr("Supported providers, contact, acknowledgements");
        return "";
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
            if (LLMApi.addProviderAlias(dialog.aliasId, dialog.aliasName, dialog.providerType, dialog.apiUrl, dialog.apiKey, "", dialog.description,
                                        LLMApi.defaultTimeoutForType(dialog.providerType), dialog.favoriteModel, false)) {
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
        var local = LLMApi.getLocalOptions(aliasId);   // Claude Generated
        var dialog = pageStack.push(Qt.resolvedUrl("../dialogs/EditProviderAliasDialog.qml"), {
            "aliasId": aliasId,
            "aliasName": alias.name,
            "providerType": alias.type,
            "apiUrl": alias.url,
            "apiKey": alias.api_key,
            "description": alias.description,
            "favoriteModel": alias.favoriteModel,
            "contextWindow": LLMApi.getAliasContextWindow(aliasId),  // Claude Generated: 0 = Automatic
            // Claude Generated: options of the on-device server, defaults for other types
            "economyMode": alias.economyMode !== false,
            "economyTools": alias.economyTools === "none" ? "none" : "compact",
            "serverUnit": LLMApi.normalizeUnitName(alias.serverUnit),
            "thinkingMode": local.thinking,
            "thinkingBudget": local.thinkingBudget,
            "maxAnswerTokens": local.maxTokens
        });
        dialog.accepted.connect(function() {
            // A type chosen in the dialog was never stored before (only its URL). The time limit is
            // left as it is (undefined): it was reset to 10000 ms here on every edit. Claude Generated
            LLMApi.setAliasType(aliasId, dialog.providerType);
            LLMApi.setLocalOptions(aliasId, { economyMode: dialog.economyMode, economyTools: dialog.economyTools, serverUnit: dialog.serverUnit,
                                             thinkingMode: dialog.thinkingMode, thinkingBudget: dialog.thinkingBudget, maxAnswerTokens: dialog.maxAnswerTokens });
            if (LLMApi.updateProviderAlias(aliasId, dialog.aliasName, dialog.apiUrl, dialog.apiKey, dialog.description, undefined, dialog.favoriteModel,
                                           alias.enableThinking === true, dialog.contextWindow)) {   // keep the provider's thinking setting (was always false). Claude Generated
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
            if (status === "off") status = qsTr("Server is off");
            else if (status === "loading") status = qsTr("Server is loading the model…");
            resultMessage += qsTr("Status: %1").arg(available ? qsTr("✓ Available") : "✗ " + status) + "\n";
            resultMessage += qsTr("URL: %1").arg(alias ? alias.url : qsTr("Unknown"));

            pageStack.push(Qt.resolvedUrl("../dialogs/InfoDialog.qml"), {
                "title": qsTr("Connection Test"),
                "message": resultMessage
            });
        });
    }

    Component.onCompleted: {
        DebugLogger.setDebugLevel(DebugLogger.parseDebugLevel(debugLevelConfig.value));   // 0 stays 0 (Claude Generated)
        DebugLogger.logNormal("SettingsPage", "Settings page loaded");
        loadAvailableAliases();
        ensureWebToolOrder();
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

            // Claude Generated: landscape: the form keeps a readable width, centred; the header
            // stays full width (CLAUDE.md "Orientation")
            Column {
                id: formColumn
                width: Math.min(parent.width, app.contentMaxWidth)
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Theme.paddingSmall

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
                    text: qsTr("No providers yet. Add one and choose its type.")
                }

                Repeater {
                    model: availableAliases

                    delegate: ListItem {
                        id: providerItem
                        width: parent.width
                        contentHeight: Math.max(Theme.itemSizeMedium, rowTexts.height + 2 * Theme.paddingSmall)

                        // Claude Generated: the on-device server's state, polled while this page is in front
                        readonly property var server: serverLoader.item
                        Loader {
                            id: serverLoader
                            active: LLMApi.isLocalAlias(modelData)
                            sourceComponent: Component {
                                LocalServerStatus {
                                    aliasId: modelData
                                    url: LLMApi.getProviderAlias(modelData).url
                                    polling: settingsPage.status === PageStatus.Active && Qt.application.active
                                }
                            }
                        }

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
                                    if (providerItem.server) providerItem.server.state_;   // re-evaluate on a new state
                                    var status = LLMApi.getAliasAvailability(modelData);
                                    switch (status) {
                                        case "available": return "✓";
                                        case "loading":
                                        case "checking": return "⚠";
                                        case "no_key": return "⚷";
                                        case "error":
                                        case "timeout": return "✗";
                                        default: return "○";
                                    }
                                }
                                color: {
                                    if (providerItem.server) providerItem.server.state_;   // re-evaluate on a new state
                                    var status = LLMApi.getAliasAvailability(modelData);
                                    switch (status) {
                                        case "available": return Theme.primaryColor;
                                        case "loading":
                                        case "checking": return Theme.highlightColor;
                                        case "error":
                                        case "timeout": return Theme.errorColor;
                                        default: return Theme.secondaryColor;
                                    }
                                }
                            }

                            Column {
                                id: rowTexts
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

                                LocalServerLabel {
                                    visible: providerItem.server !== null
                                    width: parent.width
                                    server: providerItem.server
                                }

                                Label {
                                    text: {
                                        var alias = LLMApi.getProviderAlias(modelData);
                                        if (!alias) return "";
                                        var parts = [];
                                        parts.push(qsTr("Type: %1").arg(alias.type === "local" ? qsTr("On this device") : alias.type));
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

                // "Add provider" also as a button, not only in the pulley (UX_REVIEW F8). Claude Generated
                Button {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: qsTr("Add provider")
                    onClicked: createNewAlias()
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

                // --- Everything else on its own page, one line of state each (UX_REVIEW F8) ---
                // Claude Generated
                SectionHeader {
                    text: qsTr("More settings")
                }

                Repeater {
                    model: [
                        { key: "chat", title: qsTr("Chat"), page: "ChatSettingsPage.qml" },
                        { key: "folders", title: qsTr("Folders"), page: "AssistantFoldersPage.qml" },
                        { key: "web", title: qsTr("Web tools"), page: "WebToolsSettingsPage.qml" },
                        { key: "assistant", title: qsTr("Assistant"), page: "AssistantSettingsPage.qml" },
                        { key: "notifications", title: qsTr("Notifications"), page: "NotificationSettingsPage.qml" },
                        { key: "diagnostics", title: qsTr("Diagnostics"), page: "DiagnosticsSettingsPage.qml" },
                        { key: "about", title: qsTr("About SailorAI"), page: "AboutPage.qml" }
                    ]

                    delegate: BackgroundItem {
                        id: subPageRow
                        width: formColumn.width
                        height: Theme.itemSizeMedium
                        onClicked: pageStack.push(Qt.resolvedUrl(modelData.page))

                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.leftMargin: Theme.horizontalPageMargin
                            anchors.right: subPageArrow.left
                            anchors.rightMargin: Theme.paddingMedium

                            Label {
                                width: parent.width
                                truncationMode: TruncationMode.Fade
                                color: subPageRow.highlighted ? Theme.highlightColor : Theme.primaryColor
                                text: modelData.title
                            }
                            Label {
                                width: parent.width
                                truncationMode: TruncationMode.Fade
                                font.pixelSize: Theme.fontSizeExtraSmall
                                color: Theme.secondaryColor
                                text: settingsPage.subPageState(modelData.key)
                            }
                        }
                        Image {
                            id: subPageArrow
                            anchors.right: parent.right
                            anchors.rightMargin: Theme.horizontalPageMargin
                            anchors.verticalCenter: parent.verticalCenter
                            source: "image://theme/icon-m-right?" + (subPageRow.highlighted ? Theme.highlightColor : Theme.primaryColor)
                        }
                    }
                }

                Item {
                    width: parent.width
                    height: Theme.paddingLarge
                }
            }
        }

        VerticalScrollDecorator {}
    }
}
