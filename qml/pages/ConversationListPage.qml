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

    objectName: "conversationListPage"

    // Tab content Items, wired up by the SlideshowView Loaders' onLoaded. The list itself
    // lives in ChatsTab now; this page is the host that keeps all the shared plumbing
    // (cover stats, photo actions, timers) and stays the identity that cover actions and
    // ChatPage's loadConversations() call reach. Claude Generated
    // Three tabs since the Tasks tab became a page of its own (TasksPage.qml, openTasks()).
    property Item chatsTab: null
    property Item assistantTab: null
    // Third tab: the to-do list (TodoTab.qml). Claude Generated
    property Item todoTab: null

    // Debug level configuration
    ConfigurationValue {
        id: debugLevelConfig
        key: "/SailorAI/debug_level"
        defaultValue: "1"
        onValueChanged: {
            DebugLogger.setDebugLevel(DebugLogger.parseDebugLevel(value));   // 0 stays 0 (Claude Generated)
        }
    }

    // Provider aliases configuration
    ConfigurationValue {
        id: providerAliasesConfig
        key: "/SailorAI/provider_aliases"
        defaultValue: ""
    }

    ConfigurationValue {
        id: lastSelectedAlias
        key: "/SailorAI/last_selected_alias"
        defaultValue: ""
    }

    ConfigurationValue {
        id: lastSelectedModel
        key: "/SailorAI/last_selected_model"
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

    // Date formatting helper function
    function formatDate(timestamp) {
        if (!timestamp) return "";
        
        var date = new Date(timestamp);
        var now = new Date();
        var today = new Date(now.getFullYear(), now.getMonth(), now.getDate());
        var messageDate = new Date(date.getFullYear(), date.getMonth(), date.getDate());
        
        if (messageDate.getTime() === today.getTime()) {
            // Today: show time only
            return Qt.formatDateTime(date, "hh:mm");
        } else if (messageDate.getTime() === today.getTime() - 86400000) {
            // Yesterday
            return "Yesterday";
        } else if (now.getTime() - date.getTime() < 7 * 86400000) {
            // This week: show day name
            return Qt.formatDateTime(date, "ddd");
        } else {
            // Older: show date
            return Qt.formatDateTime(date, "dd.MM.yy");
        }
    }

    // Format conversation timespan (start - end)
    function formatConversationTimespan(firstActivity, lastActivity) {
        if (!firstActivity || !lastActivity) return "";
        
        var first = new Date(firstActivity);
        var last = new Date(lastActivity);
        var now = new Date();
        
        // If same day, show date + time range
        if (first.toDateString() === last.toDateString()) {
            var dayLabel = formatDate(lastActivity);
            if (first.getTime() === last.getTime()) {
                // Single message
                return dayLabel;
            } else {
                // Time range on same day
                return dayLabel + " (" + Qt.formatDateTime(first, "hh:mm") + "-" + Qt.formatDateTime(last, "hh:mm") + ")";
            }
        } else {
            // Different days: show start date - end date
            var firstStr = Qt.formatDateTime(first, "dd.MM");
            var lastStr = formatDate(lastActivity);
            return firstStr + " - " + lastStr;
        }
    }

    function updateCoverStatistics() {
        // Update app-wide statistics for cover. The count is every row of the Chats list
        // (normal chats and task runs), also while its "only task runs" filter is on.
        // Claude Generated
        app.activeProviderCount = getActiveProviderCount();
        app.conversationCount = chatsTab ? chatsTab.totalCount : 0;
        app.hasActiveProviders = hasActiveProviders();
        
        DebugLogger.logVerbose("ConversationListPage", "Updated cover stats: " + 
            app.activeProviderCount + " providers, " + 
            app.conversationCount + " conversations, " +
            "active: " + app.hasActiveProviders);
    }
    
    function getActiveProviderCount() {
        var aliases = LLMApi.getProviderAliases();
        var count = 0;
        for (var i = 0; i < aliases.length; i++) {
            var alias = LLMApi.getProviderAlias(aliases[i]);
            var isLocalhostOllama = alias.url && alias.url.indexOf("localhost:11434") !== -1;
            if (alias && (alias.api_key || isLocalhostOllama)) {
                count++;
            }
        }
        return count;
    }

    function hasActiveProviders() {
        var aliases = LLMApi.getProviderAliases();
        DebugLogger.logInfo("ConversationListPage", "=== CHECKING ACTIVE PROVIDERS ===");
        DebugLogger.logInfo("ConversationListPage", "Found " + aliases.length + " total aliases");
        
        for (var i = 0; i < aliases.length; i++) {
            var aliasId = aliases[i];
            var alias = LLMApi.getProviderAlias(aliasId);
            DebugLogger.logInfo("ConversationListPage", "Alias " + aliasId + ": type=" + (alias ? alias.type : "null") + ", api_key=" + (alias && alias.api_key ? "***SET***" : "empty"));
            
            var isLocalhostOllama = alias.url && alias.url.indexOf("localhost:11434") !== -1;
            if (alias && (alias.api_key || isLocalhostOllama)) {
                DebugLogger.logInfo("ConversationListPage", "✓ Active provider found: " + aliasId + " (" + alias.type + ")");
                return true;
            }
        }
        DebugLogger.logInfo("ConversationListPage", "✗ No active providers found");
        return false;
    }

    function autoFetchModelsForAllProviders() {
        var aliases = LLMApi.getProviderAliases();
        var fetchCount = 0;
        
        for (var i = 0; i < aliases.length; i++) {
            var aliasId = aliases[i];
            var alias = LLMApi.getProviderAlias(aliasId);
            
            if (alias && alias.api_key) {
                var cachedModels = LLMApi.getAliasModels(aliasId);
                if (cachedModels.length === 0) {
                    DebugLogger.logInfo("ConversationListPage", "Auto-fetching models for: " + aliasId);
                    // Persists the freshly cached model list. Favorites are never pruned:
                    // one naming a model the server dropped is hidden, not removed.
                    LLMApi.fetchModelsForAlias(aliasId, function(models) {
                        providerAliasesConfig.value = LLMApi.saveProviderAliases();
                        updateCoverStatistics();
                    });
                    fetchCount++;
                } else {
                    DebugLogger.logVerbose("ConversationListPage", "Models already cached for: " + aliasId + " (" + cachedModels.length + " models)");
                }
            } else if (alias) {
                DebugLogger.logVerbose("ConversationListPage", "Skipping model fetch for " + aliasId + " (no API key)");
            }
        }
        
        if (fetchCount > 0) {
            DebugLogger.logInfo("ConversationListPage", "Started background model fetch for " + fetchCount + " providers");
        }
    }

    function loadAllConfigs() {
        // Initialize debug level first
        DebugLogger.setDebugLevel(DebugLogger.parseDebugLevel(debugLevelConfig.value));   // 0 stays 0 (Claude Generated)
        DebugLogger.logNormal("ConversationListPage", "Debug level set to " + DebugLogger.getDebugLevel());
        
        // Load provider aliases if configured
        if (providerAliasesConfig.value) {
            try {
                LLMApi.loadProviderAliases(providerAliasesConfig.value);
                DebugLogger.logInfo("ConversationListPage", "Loaded provider aliases from config");
                
                // Auto-fetch models for all providers with API keys
                autoFetchModelsForAllProviders();
                
                // Update cover statistics after loading providers
                updateCoverStatistics();
            } catch (e) {
                DebugLogger.logError("ConversationListPage", "Failed to load provider aliases: " + e.toString());
            }
        } else {
            // No provider aliases found - user needs to create them
            DebugLogger.logInfo("ConversationListPage", "No provider aliases found - user needs to create them manually");
        }
    }

    // Forwarding shim: the real list lives in ChatsTab. This keeps the duck-typed
    // pageStack.previousPage.loadConversations() call in ChatPage working after the
    // restructure - the host Page is still what previousPage resolves to. Claude Generated
    function loadConversations() {
        if (chatsTab) chatsTab.loadConversations();
    }

    // Map DateUtils section key -> localized header text.
    // Kept in QML so qsTr() can pick the strings up at extraction time.
    function sectionLabel(key) {
        if (!key) return ""
        if (key === "today")      return qsTr("Today")
        if (key === "yesterday")  return qsTr("Yesterday")
        if (key === "this_week")  return qsTr("This week")
        if (key === "last_week")  return qsTr("Last week")
        if (key === "older")      return qsTr("Older")
        if (key.indexOf("month:") === 0) {
            var parts = key.substring(6).split("-")
            var monthNames = [
                qsTr("January"), qsTr("February"), qsTr("March"), qsTr("April"),
                qsTr("May"), qsTr("June"), qsTr("July"), qsTr("August"),
                qsTr("September"), qsTr("October"), qsTr("November"), qsTr("December")
            ]
            var idx = parseInt(parts[1]) - 1
            if (idx < 0 || idx > 11) return key
            return monthNames[idx] + " " + parts[0]
        }
        return key
    }

    // Claude Generated: translate canonical fallback conversation names for display.
    function displayConversationName(name) {
        if (!name) return qsTr("New Conversation")
        if (name === "New Conversation") return qsTr("New Conversation")
        if (name === "Chat") return qsTr("Chat")
        var m = name.match(/^Conversation (\d+)$/)
        if (m) return qsTr("Conversation %1").arg(parseInt(m[1], 10))
        if (name === "Describe photo") return qsTr("Describe photo")
        if (name === "Translate photo") return qsTr("Translate photo")
        return name
    }

    function newConversation() {
        // Conversation is created lazily in ChatPage.saveMessage() on first send
        app.openChat({
            "conversationId": 0,
            "conversationName": "New Conversation"
        });
    }

    // Claude Generated: cover actions (harbour-sailorAI.qml, runCoverAction). Index = position
    // in swipeView.tabPages. The tab is switched first, so Back from the opened page lands on it.
    // Accepts an index or a name ("chats" | "assistant" | "todos"; names are used by a
    // notification tap, harbour-sailorAI.qml openPage). One function for both callers: two
    // functions with this name make the whole page fail to load. Tasks are no tab any more:
    // see openTasks().
    function showTab(tab) {
        var index = (typeof tab === "number") ? tab : ["chats", "assistant", "todos"].indexOf(tab)
        if (index >= 0) swipeView.currentIndex = index
    }

    // The Tasks page (templates, runs, history), from the pulleys of the Chats and Assistant
    // tabs, the Assistant tab's "Tasks" row and a notification naming "tasks". Claude Generated
    function openTasks() {
        pageStack.push(Qt.resolvedUrl("TasksPage.qml"), { "labelHost": page })
    }

    function openTodayAssistant() {
        showTab(1)
        if (assistantTab) assistantTab.openDay(assistantTab.isoDay(new Date()), assistantTab.dayTitle(new Date()))
    }

    function startNewTodo() {
        showTab(2)
        if (todoTab) todoTab.createTodo()
    }

    // The "To review" page (cover action Review, row in the Assistant tab). Shown over the
    // Assistant tab, so Back lands there. Claude Generated
    function openReview() {
        showTab(1)
        pageStack.push(Qt.resolvedUrl("ReviewPage.qml"))
    }

    function newConversationWithProvider(aliasId, model) {
        // Conversation is created lazily in ChatPage.saveMessage() on first send
        // The picked model goes in with the creation properties (app.openChat), so loadAliases()
        // keeps it instead of choosing the default first. Claude Generated
        var props = {
            "conversationId": 0,
            "conversationName": "New Conversation"
        };
        if (aliasId) props.selectedAliasId = aliasId;
        if (model) props.selectedModel = model;
        var chatPage = app.openChat(props);
        if (chatPage) {
            if (aliasId && model) {
                chatPage.saveCurrentSelection();
                DebugLogger.logInfo("ConversationListPage", "Pre-selected provider: " + aliasId + " with model: " + model);
            }
        }
    }

    // Claude Generated: pending chat-open after capture / share-action.
    property string _photoChatPath: ""
    property string _photoChatPrompt: ""
    property string _photoChatName: ""

    // Deferred so the navigation runs OUTSIDE the camera/share-action signal handler
    // (replacing a page from within its own signal callback is unreliable on Silica).
    Timer {
        id: openChatTimer
        interval: 1
        repeat: false
        onTriggered: {
            app.openChat({
                "conversationId": 0,
                "conversationName": _photoChatName || "New Conversation",
                "initialImages": [_photoChatPath],
                "initialPrompt": _photoChatPrompt
            }, { "replaceAbove": page })
        }
    }

    function _openChatWithPhoto(imagePath, prompt, name) {
        _photoChatPath = imagePath
        _photoChatPrompt = prompt
        _photoChatName = name || "New Conversation"
        openChatTimer.restart()
    }

    // --- New chat with an explicitly picked model ------------------------------
    property string _pendingAliasId: ""
    property string _pendingModel: ""

    // Same reason as openChatTimer above: modelSelected is emitted synchronously, so a
    // handler that pushed ChatPage straight away would run before the picker pops itself
    // and would push underneath the page being removed. Claude Generated
    Timer {
        id: newChatWithModelTimer
        interval: 1
        repeat: false
        onTriggered: newConversationWithProvider(_pendingAliasId, _pendingModel)
    }

    function openModelPickerForNewChat() {
        var picker = pageStack.push(Qt.resolvedUrl("ModelPickerPage.qml"), {
            "headerTitle": qsTr("Model for this chat"),
            "selectedAliasId": defaultProviderAliasConfig.value || lastSelectedAlias.value,
            "selectedModel": defaultModelConfig.value || lastSelectedModel.value
        })
        picker.modelSelected.connect(function(aliasId, model) {
            _pendingAliasId = aliasId
            _pendingModel = model
            newChatWithModelTimer.restart()
        })
    }

    // Claude Generated: Open camera, then on capture swap to a fresh chat.
    function openPhotoAction(prompt, name) {
        var camPage = pageStack.push(Qt.resolvedUrl("CameraCapturePage.qml"))
        if (!camPage) return
        var capturedPrompt = prompt
        var capturedName = name || "New Conversation"
        camPage.photoCaptured.connect(function(path) {
            _openChatWithPhoto(path, capturedPrompt, capturedName)
        })
    }

    // Claude Generated: Handle image shared/opened from another app (Gallery, Files, etc.).
    // Ask describe/translate, then swap to a fresh chat.
    function handleSharedImage(imagePath) {
        var actionPage = pageStack.push(Qt.resolvedUrl("../dialogs/ShareActionPage.qml"), {
            "imagePath": imagePath
        })
        if (!actionPage) return
        actionPage.actionSelected.connect(function(prompt, name) {
            _openChatWithPhoto(imagePath, prompt, name)
        })
    }

    // Claude Generated: Consume the queued photo action exactly once. Deferred via timer so it runs
    // after the app is foregrounded and the page stack has settled (cover/D-Bus activation can fire
    // this while the app is still transitioning). Cleared before dispatch so overlapping triggers
    // (status change + property change) can't double-handle it.
    Timer {
        id: consumeTimer
        interval: 50
        repeat: false
        onTriggered: {
            var action = app.pendingPhotoAction
            if (!action) return
            app.pendingPhotoAction = null
            if (action.mode === "camera") {
                openPhotoAction(action.prompt, action.name || "New Conversation")
            } else if (action.mode === "share") {
                handleSharedImage(action.imagePath)
            }
        }
    }

    function consumePendingPhotoAction() {
        if (app.pendingPhotoAction) consumeTimer.restart()
    }

    // Pick up an action queued while this page was not yet active (cover action, D-Bus start, etc.)
    Connections {
        target: app
        onPendingPhotoActionChanged: {
            if (status === PageStatus.Active) consumePendingPhotoAction()
        }
    }

    // Refresh conversations when page becomes active
    onStatusChanged: {
        if (status === PageStatus.Activating) {
            DebugLogger.logInfo("ConversationListPage", "Page activating - refreshing conversations");
            loadConversations();
            updateCoverStatistics();
        }
        if (status === PageStatus.Active) {
            consumePendingPhotoAction()
            refreshReviewCount()
        }
    }

    Component.onCompleted: {
        DebugLogger.logNormal("ConversationListPage", "Loading conversations");

        // Database initialization handled by DatabaseManager singleton
        // Load provider configs from Settings
        loadAllConfigs();

        // Load conversations (DatabaseManager will queue if not initialized yet)
        loadConversations();
    }

    // Tab host (UX_REVIEW F1, sketch B): the SlideshowView fills the whole page and every tab's
    // list covers the page too, also under the strip, so each tab's own PullDownMenu comes
    // from the top edge of the screen. The list starts with a spacer as high as the strip
    // (tabBarHeight); the strip follows the current list's scroll offset: down with a pulled
    // pulley, up and away when the list is scrolled (the mechanism of Silica's private
    // TabItem/TabView, rebuilt with public API only). No PageHeader in the tabs: the strip is
    // the header. Claude Generated
    readonly property Item currentTab: swipeView.currentIndex === 0 ? chatsTab
                                     : swipeView.currentIndex === 1 ? assistantTab : todoTab
    // < 0 while a pulley is pulled, > 0 when the list is scrolled down. Claude Generated
    readonly property real tabYOffset: currentTab && currentTab.flickable
                                       ? currentTab.flickable.contentY - currentTab.flickable.originY : 0
    // Claude Generated: a highlighted line under the strip while something waits for the user's
    // decision (the dashboard "To review"); it belongs to the strip, so the lists' spacers grow
    // with it. The count is app.pendingActions().length, as everywhere else.
    property int reviewCount: 0
    function refreshReviewCount() { reviewCount = app.pendingActions().length }
    readonly property real tabBarHeight: tabHeader.height + reviewBanner.height
    Connections {
        target: app
        onDueTaskIdsChanged: page.refreshReviewCount()
    }
    Connections {
        target: app.database
        onProposalDataChanged: page.refreshReviewCount()
        onTodoDataChanged: page.refreshReviewCount()
    }

    // Refresh the Assistant and To-dos tabs when the user switches tab, so a change made in
    // one place (e.g. a to-do added by the assistant) shows up. Claude Generated
    Connections {
        target: swipeView
        onCurrentIndexChanged: {
            if (page.assistantTab && page.assistantTab.reload) { page.assistantTab.reload(); page.assistantTab.checkBriefing() }
            if (page.todoTab && page.todoTab.reload) page.todoTab.reload()
        }
    }

    SlideshowView {
        id: swipeView
        anchors.fill: parent
        itemWidth: width
        itemHeight: height
        orientation: Qt.Horizontal
        model: 3

        property var tabPages: ["ChatsTab.qml", "AssistantTab.qml", "TodoTab.qml"]

        delegate: Loader {
            width: swipeView.itemWidth
            height: swipeView.height
            // Synchronous, so chatsTab is guaranteed set before the host's
            // Component.onCompleted runs its loadConversations() shim. Claude Generated
            asynchronous: false
            active: true
            source: Qt.resolvedUrl(swipeView.tabPages[index])
            onLoaded: {
                item.hostPage = page
                if (index === 0) page.chatsTab = item
                else if (index === 1) page.assistantTab = item
                else page.todoTab = item
            }
        }
    }

    // Declared after swipeView, so it is drawn above the lists. Not anchored to the top: its
    // y follows the current list (see tabYOffset). A drag that starts on the strip does not
    // open a pulley, because the strip's buttons take the press. Claude Generated
    TabHeader {
        id: tabHeader
        width: parent.width
        y: -page.tabYOffset
        compact: page.isLandscape
        visible: y > -height
        listView: swipeView
        iconArray: ["image://theme/icon-m-chat", "image://theme/icon-m-person", "image://theme/icon-m-acknowledge"]
        textArray: [qsTr("Chats"), qsTr("Assistant"), qsTr("To-dos")]
    }

    // The banner under the strip: shown on every tab while the count is above 0, scrolls away with
    // the strip (same y rule). Tap = the dashboard. Claude Generated
    Rectangle {
        id: reviewBanner
        width: parent.width
        height: page.reviewCount > 0 ? Theme.itemSizeExtraSmall : 0
        y: tabHeader.y + tabHeader.height
        visible: page.reviewCount > 0 && y > -height
        color: Theme.rgba(Theme.highlightBackgroundColor, 0.35)

        Label {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.leftMargin: Theme.horizontalPageMargin
            anchors.right: bannerArrow.left
            anchors.rightMargin: Theme.paddingMedium
            truncationMode: TruncationMode.Fade
            color: Theme.highlightColor
            font.pixelSize: Theme.fontSizeSmall
            text: qsTr("%n to review", "", page.reviewCount)
        }
        Image {
            id: bannerArrow
            anchors.right: parent.right
            anchors.rightMargin: Theme.horizontalPageMargin
            anchors.verticalCenter: parent.verticalCenter
            width: Theme.iconSizeSmall
            height: width
            fillMode: Image.PreserveAspectFit
            source: "image://theme/icon-m-right?" + Theme.highlightColor
        }
        MouseArea {
            anchors.fill: parent
            onClicked: page.openReview()
        }
    }

    // Hint "tab_swipe" (CLAUDE.md "Hints"): the three tabs are reached by a sideways swipe.
    // Declared last, so it is drawn above the lists and the strip; it takes no input. The Chats
    // tab's pulley hint waits for this one (tabSwipeHintBusy). Claude Generated
    readonly property bool tabSwipeHintBusy: tabSwipeHint.waiting || tabSwipeHint.showing
    AppHint {
        id: tabSwipeHint
        anchors.fill: parent
        hintName: "tab_swipe"
        when: page.status === PageStatus.Active
        text: qsTr("Swipe sideways to switch between Chats, Assistant and To-dos")
        gesture: Component {
            Item {
                TouchInteractionHint {
                    direction: TouchInteraction.Left
                    loops: 2
                    Component.onCompleted: start()
                }
            }
        }
    }
}
