// Copyright (C) 2024 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Settings → Web tools: priority/fallback list of the web-tool backends (Opal.DragDrop),
// their search/fetch flags and API keys, and the iteration cap of the tool loop. Moved out
// of SettingsPage.qml (UX_REVIEW F8); keys, defaults and the JSON format are unchanged.
// Claude Generated.

import QtQuick 2.0
import Sailfish.Silica 1.0
import Nemo.Configuration 1.0
import "../modules/Opal/DragDrop"
import "../js/LLMApi.js" as LLMApi
import "../js/DebugLogger.js" as DebugLogger

Page {
    id: page

    // Claude Generated: every page follows the device orientation (CLAUDE.md "Orientation")
    allowedOrientations: Orientation.All

    // Max web-tool iterations before a final answer is forced
    ConfigurationValue {
        id: maxToolIterConfig
        key: "/SailorAI/max_tool_iter"
        defaultValue: 8
    }
    // Global web tool API keys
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
    // Ordered web-tool backend priority/fallback list as JSON, e.g.
    // [{"provider":"ollama","search":true,"fetch":true},{"provider":"jina","search":true,"fetch":true}].
    ConfigurationValue {
        id: webToolOrderConfig
        key: "/SailorAI/web_tool_order"
        defaultValue: ""
    }

    // Known web-tool backends. Extend this list (and SettingsPage.knownWebToolBackends)
    // when adding a new backend. Claude Generated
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
                DebugLogger.logError("WebToolsSettingsPage", "Invalid web_tool_order JSON: " + e);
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
        DebugLogger.logInfo("WebToolsSettingsPage", "Saved web tool order: " + webToolOrderConfig.value);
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

    Component.onCompleted: loadWebToolOrder()

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingSmall

            PageHeader { title: qsTr("Web tools") }

            // Claude Generated: landscape: the form keeps a readable width, centred; the header
            // stays full width (CLAUDE.md "Orientation")
            Column {
                width: Math.min(parent.width, app.contentMaxWidth)
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Theme.paddingSmall

                // Drag-and-drop priority/fallback list of web-tool backends (Opal.DragDrop). The
                // first enabled backend is tried first; if a call fails, the next enabled backend
                // is used as a fallback.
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

                // Cap for the web_search / web_fetch agent loop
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

                Item { width: parent.width; height: Theme.paddingLarge }
            }
        }

        VerticalScrollDecorator {}
    }
}
