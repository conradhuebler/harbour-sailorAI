// Copyright (C) 2024 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// The single model/provider selector for the whole app. Model-first: the favorites of
// every provider sit flat at the top, so the common case needs no navigation at all.
// Providers below are collapsible sections holding their full model list, loaded lazily
// on expand. Tap a row to pick (emits modelSelected, then pops); tap the star to
// (un)favorite in place. Callers set headerTitle so the user can tell which setting
// they are editing. Long-press a row for the per-model context window (and the Ollama
// vision tag). Claude Generated.

import QtQuick 2.0
import Sailfish.Silica 1.0
import Nemo.Configuration 1.0
import "../components"
import "../js/LLMApi.js" as LLMApi
import "../js/DebugLogger.js" as DebugLogger

Page {
    id: page

    // Claude Generated: every page follows the device orientation (CLAUDE.md "Orientation")
    allowedOrientations: Orientation.All

    objectName: "modelPickerPage"

    // --- Inputs (set by the caller) ---
    // Named headerTitle/headerDescription to avoid reading as PageHeader's own properties.
    property string headerTitle: qsTr("Select model")
    property string headerDescription: ""
    property string selectedAliasId: ""
    property string selectedModel: ""
    // "pick": row tap selects and pops. "curate": row tap toggles the favorite, the page
    // stays open, and the whole model list of aliasFilter is shown flat (no sections).
    property string mode: "pick"
    property string aliasFilter: ""

    // --- Output ---
    signal modelSelected(string aliasId, string model)

    property bool _isCurate: mode === "curate"

    // Raw field text vs. the debounced value the list is actually built from. Rebuilding on
    // every keystroke churns the delegates for no benefit. Claude Generated
    property string searchQuery: ""
    property string activeQuery: ""
    readonly property bool searching: activeQuery.trim() !== ""

    // Bumped on every favorite/vision/context-window change. Section rows depend on it to re-evaluate
    // their star and badge, since plain function calls are not reactive. Claude Generated
    property int dataRevision: 0

    property var aliasIds: []

    ConfigurationValue {
        id: providerAliasesConfig
        key: "/SailorAI/provider_aliases"
        defaultValue: ""
    }

    Timer {
        id: searchDebounce
        interval: 250
        repeat: false
        onTriggered: {
            activeQuery = searchQuery
            rebuildFlat()
        }
    }

    // --- Async model fetching -------------------------------------------------
    property int _pendingFetches: 0
    property var _fetching: ({})

    function refreshAlias(aliasId, force) {
        if (_fetching[aliasId]) return;
        var alias = LLMApi.getProviderAlias(aliasId);
        if (!LLMApi.aliasCanListModels(alias)) return;
        if (!force && LLMApi.getAliasModels(aliasId).length > 0) return;

        _fetching[aliasId] = true;
        _pendingFetches++;
        DebugLogger.logVerbose("ModelPickerPage", "Fetching models for: " + aliasId);
        LLMApi.fetchModelsForAlias(aliasId,
            function(models) {
                DebugLogger.logInfo("ModelPickerPage", "Fetched " + models.length + " models for " + aliasId);
                _finishFetch(aliasId);
            },
            // Mandatory: AliasManager routes xhr.ontimeout ONLY here, so without an
            // error callback a dead host would leave _pendingFetches stuck. Claude Generated
            function(error) {
                DebugLogger.logError("ModelPickerPage", "Model fetch failed for " + aliasId + ": " + error);
                _finishFetch(aliasId);
            });
    }

    function _finishFetch(aliasId) {
        delete _fetching[aliasId];
        _pendingFetches--;
        rebuildFlat();
        dataRevision++;   // let any expanded section pick up its new model list
        if (_pendingFetches === 0) {
            providerAliasesConfig.value = LLMApi.saveProviderAliases();
        }
    }

    function refreshAll(force) {
        var ids = _isCurate && aliasFilter ? [aliasFilter] : LLMApi.getProviderAliases();
        for (var i = 0; i < ids.length; i++) {
            refreshAlias(ids[i], force === true);
        }
    }

    // --- Helpers --------------------------------------------------------------
    function providerNameFor(aliasId) {
        var alias = LLMApi.getProviderAlias(aliasId);
        return alias ? alias.name : aliasId;
    }

    function isOllamaAlias(aliasId) {
        var alias = LLMApi.getProviderAlias(aliasId);
        return !!alias && alias.type === "ollama";
    }

    // A badge is only meaningful for Ollama: isModelVisionCapable() returns true for
    // every cloud type, so showing it everywhere would convey nothing. Unknown stays
    // blank - absence of knowledge is not absence of capability. Claude Generated
    function hasVisionBadge(aliasId, model) {
        if (!isOllamaAlias(aliasId)) return false;
        if (LLMApi.isAliasVisionModelTagged(aliasId, model)) return true;
        return LLMApi.isModelVisionKnown(aliasId, model)
                && LLMApi.isModelVisionCapable(aliasId, model);
    }

    // Full model list of one provider, favorites first. Sections deliberately show every
    // model, not just the non-favorites: a provider whose models are all favorites would
    // otherwise expand into an empty box. Claude Generated
    function modelsForAlias(aliasId) {
        return LLMApi.sortModelsByFavorites(LLMApi.getAliasModels(aliasId) || [], aliasId);
    }

    // --- The flat block at the top -------------------------------------------
    // Holds the cross-provider favorites, or the search hits while a query is active, or
    // the single provider's full list in curate mode.
    function rebuildFlat() {
        flatModel.clear();
        var query = activeQuery.trim().toLowerCase();

        if (_isCurate && aliasFilter) {
            _appendRows(aliasFilter, modelsForAlias(aliasFilter), query);
            return;
        }

        var ids = LLMApi.getProviderAliases();
        for (var i = 0; i < ids.length; i++) {
            var aliasId = ids[i];
            var alias = LLMApi.getProviderAlias(aliasId);
            if (!alias) continue;

            var rows;
            if (query !== "") {
                // Searching spans every provider and every model, not just favorites -
                // otherwise looking up a non-favorite returns nothing. Claude Generated
                rows = modelsForAlias(aliasId);
            } else {
                var cached = LLMApi.getAliasModels(aliasId) || [];
                var favorites = LLMApi.getAliasFavoriteModels(aliasId) || [];
                // Intersect with the cached list when one exists: favorites are never
                // pruned, so they can name models the server dropped. An empty cache
                // means "not fetched yet". Claude Generated
                rows = cached.length > 0
                        ? favorites.filter(function(f) { return cached.indexOf(f) !== -1; })
                        : favorites.slice();
            }
            _appendRows(aliasId, rows, query);
        }
        DebugLogger.logVerbose("ModelPickerPage", "Flat list rebuilt: " + flatModel.count + " rows");
    }

    function _appendRows(aliasId, rows, query) {
        var alias = LLMApi.getProviderAlias(aliasId);
        if (!alias) return;
        // Match the provider name too, so typing "gemini" finds its models.
        var aliasMatches = query !== "" && alias.name.toLowerCase().indexOf(query) !== -1;

        for (var i = 0; i < rows.length; i++) {
            var m = rows[i];
            if (query !== "" && m.toLowerCase().indexOf(query) === -1 && !aliasMatches) continue;
            flatModel.append({
                "aliasId": aliasId,
                "providerName": alias.name,
                "modelName": m
            });
        }
    }

    // --- Mutations (each one persists; skipping the save is the bug this page fixes) ---
    function toggleFavorite(aliasId, modelName) {
        var favorites = (LLMApi.getAliasFavoriteModels(aliasId) || []).slice();
        var at = favorites.indexOf(modelName);
        var nowFavorite = at === -1;

        if (nowFavorite) favorites.push(modelName);
        else favorites.splice(at, 1);

        // Must go through setAliasFavoriteModels: addFavoriteModel() does not resync the
        // scalar alias.favoriteModel, which getAliasFavoriteModel() reads. Claude Generated
        LLMApi.setAliasFavoriteModels(aliasId, favorites);
        providerAliasesConfig.value = LLMApi.saveProviderAliases();

        // Only bump the revision - deliberately no rebuildFlat(). Rebuilding would drop
        // the row out from under the finger and resize the block the user is scrolled
        // past. The favorites block re-syncs on the next search or page entry.
        dataRevision++;
        DebugLogger.logInfo("ModelPickerPage", (nowFavorite ? "Favorited: " : "Unfavorited: ")
                            + aliasId + " / " + modelName);
    }

    function toggleVision(aliasId, modelName) {
        LLMApi.toggleAliasVisionModel(aliasId, modelName);
        providerAliasesConfig.value = LLMApi.saveProviderAliases();
        dataRevision++;
        DebugLogger.logInfo("ModelPickerPage", "Toggled vision tag: " + aliasId + " / " + modelName);
    }

    // The model's own context window (override of the provider default) as a short row suffix,
    // e.g. "200k" or "1M"; "" when the model has none. Claude Generated
    function contextWindowSuffix(aliasId, modelName) {
        var t = LLMApi.getModelContextWindowOverride(aliasId, modelName);
        if (t <= 0) return "";
        if (t >= 1000000) return (Math.round(t / 100000) / 10) + "M";
        if (t >= 1000) return Math.round(t / 1000) + "k";
        return String(t);
    }

    // Long-press "Context window…": edit the model's own window. Persisted at once, like the
    // vision tag; only dataRevision is bumped (no rebuild). Claude Generated
    function editContextWindow(aliasId, modelName) {
        var dialog = pageStack.push(Qt.resolvedUrl("../dialogs/ContextWindowDialog.qml"),
                                    { "aliasId": aliasId, "model": modelName });
        dialog.accepted.connect(function() {
            LLMApi.setModelContextWindow(aliasId, modelName, dialog.tokens);
            providerAliasesConfig.value = LLMApi.saveProviderAliases();
            dataRevision++;
            DebugLogger.logInfo("ModelPickerPage", "Context window of " + aliasId + " / " + modelName + ": "
                                + (dialog.tokens > 0 ? dialog.tokens : "provider default"));
        });
    }

    function activateRow(aliasId, modelName) {
        if (_isCurate) {
            toggleFavorite(aliasId, modelName);
            return;
        }
        DebugLogger.logInfo("ModelPickerPage", "Selected: " + aliasId + " / " + modelName);
        // Emit before popping so handlers run while this page is still alive.
        modelSelected(aliasId, modelName);
        pageStack.pop();
    }

    ListModel { id: flatModel }

    Component.onCompleted: {
        aliasIds = LLMApi.getProviderAliases();
        rebuildFlat();
        refreshAll(false);
    }

    SilicaFlickable {
        id: flickable
        anchors.fill: parent
        contentHeight: contentColumn.height

        PullDownMenu {
            MenuItem {
                text: qsTr("Refresh models")
                onClicked: refreshAll(true)
            }
        }

        Column {
            id: contentColumn
            width: parent.width

            PageHeader {
                title: headerTitle
                description: headerDescription
            }

            // Static child of the page - NOT part of any model-driven view. Putting it in
            // a ListView header meant every rebuild recreated it, which dropped focus and
            // closed the keyboard mid-word. Claude Generated
            SearchField {
                id: searchField
                width: parent.width
                placeholderText: qsTr("Search models")
                onTextChanged: {
                    page.searchQuery = text
                    searchDebounce.restart()
                }
            }

            SectionHeader {
                text: {
                    if (_isCurate) return qsTr("Models")
                    if (searching) return qsTr("Search results")
                    return qsTr("Favorites")
                }
                visible: flatModel.count > 0
            }

            Repeater {
                model: flatModel

                delegate: ListItem {
                    id: flatRow
                    width: contentColumn.width
                    // Taller than a section row: it carries the provider name, which in a
                    // section is already given by the section title.
                    contentHeight: _isCurate ? Theme.itemSizeSmall : Theme.itemSizeMedium

                    // Lifted off the model so the ContextMenu component - which has its
                    // own scope and cannot resolve `model` - can reach them.
                    // Claude Generated
                    property string rowAliasId: model.aliasId
                    property string rowModelName: model.modelName
                    property string rowProviderName: model.providerName

                    property bool rowIsFavorite: {
                        dataRevision   // dependency: make this re-evaluate on toggle
                        return LLMApi.isAliasFavoriteModel(rowAliasId, rowModelName)
                    }
                    property bool rowHasVision: {
                        dataRevision
                        return hasVisionBadge(rowAliasId, rowModelName)
                    }
                    property string rowWindow: {
                        dataRevision
                        return contextWindowSuffix(rowAliasId, rowModelName)
                    }
                    property bool rowIsCurrent: rowAliasId === selectedAliasId
                                                && rowModelName === selectedModel

                    onClicked: activateRow(rowAliasId, rowModelName)

                    Row {
                        id: flatBadges
                        anchors.right: flatStar.left
                        anchors.rightMargin: Theme.paddingMedium
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Theme.paddingSmall

                        Label {
                            visible: flatRow.rowWindow !== ""
                            text: flatRow.rowWindow
                            font.pixelSize: Theme.fontSizeExtraSmall
                            color: Theme.secondaryColor
                        }
                        Label {
                            visible: flatRow.rowHasVision
                            text: "👁"
                            font.pixelSize: Theme.fontSizeExtraSmall
                            color: Theme.secondaryColor
                        }
                        Label {
                            visible: flatRow.rowIsCurrent && !_isCurate
                            text: "✓"
                            font.pixelSize: Theme.fontSizeExtraSmall
                            color: Theme.highlightColor
                        }
                    }

                    Column {
                        anchors.left: parent.left
                        anchors.leftMargin: Theme.horizontalPageMargin
                        anchors.right: flatBadges.left
                        anchors.rightMargin: Theme.paddingSmall
                        anchors.verticalCenter: parent.verticalCenter

                        Label {
                            width: parent.width
                            text: flatRow.rowModelName
                            truncationMode: TruncationMode.Fade
                            font.pixelSize: Theme.fontSizeSmall
                            color: flatRow.rowIsCurrent
                                   ? Theme.highlightColor
                                   : (flatRow.highlighted ? Theme.highlightColor : Theme.primaryColor)
                        }

                        Label {
                            // The flat block mixes providers, so each row has to name its own.
                            visible: !_isCurate
                            width: parent.width
                            text: flatRow.rowProviderName
                            truncationMode: TruncationMode.Fade
                            font.pixelSize: Theme.fontSizeExtraSmall
                            color: Theme.secondaryColor
                        }
                    }

                    IconButton {
                        id: flatStar
                        anchors.right: parent.right
                        anchors.rightMargin: Theme.horizontalPageMargin
                        anchors.verticalCenter: parent.verticalCenter
                        icon.source: flatRow.rowIsFavorite
                                     ? "image://theme/icon-m-favorite-selected"
                                     : "image://theme/icon-m-favorite"
                        onClicked: toggleFavorite(flatRow.rowAliasId, flatRow.rowModelName)
                    }

                    menu: flatRowMenu

                    Component {
                        id: flatRowMenu
                        ContextMenu {
                            MenuItem {
                                text: qsTr("Context window…")
                                onClicked: editContextWindow(flatRow.rowAliasId, flatRow.rowModelName)
                            }
                            // Vision tag only for Ollama (see hasVisionBadge)
                            MenuItem {
                                visible: isOllamaAlias(flatRow.rowAliasId)
                                text: flatRow.rowHasVision
                                      ? qsTr("Unmark as vision-capable")
                                      : qsTr("Mark as vision-capable")
                                onClicked: toggleVision(flatRow.rowAliasId, flatRow.rowModelName)
                            }
                        }
                    }
                }
            }

            // --- One collapsible section per provider -----------------------------
            // Hidden while searching (results are already flat above) and in curate mode
            // (a single provider needs no accordion).
            SectionHeader {
                text: qsTr("All providers")
                visible: sectionGroup.visible
            }

            ExpandingSectionGroup {
                id: sectionGroup
                width: parent.width
                visible: !searching && !_isCurate && aliasIds.length > 0
                // currentIndex -1 keeps every section closed on entry, so the favorites
                // stay the first thing on screen.
                currentIndex: -1

                Repeater {
                    model: aliasIds

                    ExpandingSection {
                        id: section
                        property string sectionAliasId: modelData

                        title: providerNameFor(modelData)

                        // Only fetch when the user actually opens a provider - the Loader
                        // below is inactive until then, so nothing else would need it.
                        onExpandedChanged: {
                            if (expanded) refreshAlias(sectionAliasId, false)
                        }

                        content.sourceComponent: Component {
                            Column {
                                width: section.width

                                // Claude Generated: state of the on-device server, polled while its
                                // section is open; its model list is fetched when it comes up
                                Loader {
                                    id: serverLoader
                                    active: LLMApi.isLocalAlias(section.sectionAliasId)
                                    visible: active
                                    width: parent.width
                                    sourceComponent: Component {
                                        Item {
                                            height: serverLabel.height + Theme.paddingMedium
                                            LocalServerStatus {
                                                id: serverStatus
                                                aliasId: section.sectionAliasId
                                                url: LLMApi.getProviderAlias(section.sectionAliasId).url
                                                polling: section.expanded && page.status === PageStatus.Active && Qt.application.active
                                                onState_Changed: if (state_ === "running") refreshAlias(section.sectionAliasId, false)
                                            }
                                            LocalServerLabel {
                                                id: serverLabel
                                                x: Theme.horizontalPageMargin
                                                width: parent.width - 2 * Theme.horizontalPageMargin
                                                server: serverStatus
                                            }
                                        }
                                    }
                                }

                                Repeater {
                                    model: {
                                        dataRevision   // dependency: re-read after a fetch
                                        return modelsForAlias(section.sectionAliasId)
                                    }

                                    delegate: ListItem {
                                        id: sectionRow
                                        width: section.width
                                        contentHeight: Theme.itemSizeSmall

                                        // modelData is the model name; the alias comes from
                                        // the enclosing section.
                                        property string rowModel: modelData
                                        property bool rowIsFavorite: {
                                            dataRevision
                                            return LLMApi.isAliasFavoriteModel(section.sectionAliasId, modelData)
                                        }
                                        property bool rowHasVision: {
                                            dataRevision
                                            return hasVisionBadge(section.sectionAliasId, modelData)
                                        }
                                        property string rowWindow: {
                                            dataRevision
                                            return contextWindowSuffix(section.sectionAliasId, modelData)
                                        }
                                        property bool rowIsCurrent: section.sectionAliasId === selectedAliasId
                                                                    && modelData === selectedModel

                                        onClicked: activateRow(section.sectionAliasId, rowModel)

                                        Row {
                                            id: sectionBadges
                                            anchors.right: sectionStar.left
                                            anchors.rightMargin: Theme.paddingMedium
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: Theme.paddingSmall

                                            Label {
                                                visible: sectionRow.rowWindow !== ""
                                                text: sectionRow.rowWindow
                                                font.pixelSize: Theme.fontSizeExtraSmall
                                                color: Theme.secondaryColor
                                            }
                                            Label {
                                                visible: sectionRow.rowHasVision
                                                text: "👁"
                                                font.pixelSize: Theme.fontSizeExtraSmall
                                                color: Theme.secondaryColor
                                            }
                                            Label {
                                                visible: sectionRow.rowIsCurrent
                                                text: "✓"
                                                font.pixelSize: Theme.fontSizeExtraSmall
                                                color: Theme.highlightColor
                                            }
                                        }

                                        Label {
                                            anchors.left: parent.left
                                            anchors.leftMargin: Theme.horizontalPageMargin
                                            anchors.right: sectionBadges.left
                                            anchors.rightMargin: Theme.paddingSmall
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: sectionRow.rowModel
                                            truncationMode: TruncationMode.Fade
                                            font.pixelSize: Theme.fontSizeSmall
                                            color: sectionRow.rowIsCurrent
                                                   ? Theme.highlightColor
                                                   : (sectionRow.highlighted ? Theme.highlightColor : Theme.primaryColor)
                                        }

                                        IconButton {
                                            id: sectionStar
                                            anchors.right: parent.right
                                            anchors.rightMargin: Theme.horizontalPageMargin
                                            anchors.verticalCenter: parent.verticalCenter
                                            icon.source: sectionRow.rowIsFavorite
                                                         ? "image://theme/icon-m-favorite-selected"
                                                         : "image://theme/icon-m-favorite"
                                            onClicked: toggleFavorite(section.sectionAliasId, sectionRow.rowModel)
                                        }

                                        menu: sectionRowMenu

                                        Component {
                                            id: sectionRowMenu
                                            ContextMenu {
                                                MenuItem {
                                                    text: qsTr("Context window…")
                                                    onClicked: editContextWindow(section.sectionAliasId, sectionRow.rowModel)
                                                }
                                                // Vision tag only offered for Ollama:
                                                // isModelVisionCapable() is unconditionally true
                                                // for every cloud type, so a manual tag there
                                                // would be meaningless.
                                                MenuItem {
                                                    visible: isOllamaAlias(section.sectionAliasId)
                                                    text: sectionRow.rowHasVision
                                                          ? qsTr("Unmark as vision-capable")
                                                          : qsTr("Mark as vision-capable")
                                                    onClicked: toggleVision(section.sectionAliasId, sectionRow.rowModel)
                                                }
                                            }
                                        }
                                    }
                                }

                                // Empty provider: say so instead of opening into a void.
                                Label {
                                    visible: {
                                        dataRevision
                                        return modelsForAlias(section.sectionAliasId).length === 0
                                    }
                                    x: Theme.horizontalPageMargin
                                    width: parent.width - 2 * Theme.horizontalPageMargin
                                    wrapMode: Text.WordWrap
                                    font.pixelSize: Theme.fontSizeExtraSmall
                                    color: Theme.secondaryColor
                                    text: _pendingFetches > 0
                                          ? qsTr("Loading models…")
                                          : qsTr("No models. Pull down to refresh.")
                                }
                            }
                        }
                    }
                }
            }

            Item { width: 1; height: Theme.paddingLarge }
        }

        ViewPlaceholder {
            enabled: flatModel.count === 0 && !sectionGroup.visible && _pendingFetches === 0
            text: {
                if (LLMApi.getProviderAliases().length === 0) return qsTr("No providers configured")
                if (searching) return qsTr("No matching models")
                return qsTr("No models available")
            }
            hintText: {
                if (LLMApi.getProviderAliases().length === 0) return qsTr("Add a provider in the settings first.")
                if (searching) return qsTr("Try a different search term.")
                return qsTr("Pull down to refresh the model list.")
            }
        }

        VerticalScrollDecorator {}
    }

    BusyLabel {
        text: qsTr("Loading models")
        running: _pendingFetches > 0 && flatModel.count === 0
    }
}
