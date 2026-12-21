import QtQuick 2.0
import Sailfish.Silica 1.0
import Nemo.DBus 2.0
import Sailfish.Share 1.0
import "pages"
import "cover"
import "components"
import Nemo.Configuration 1.0
import "js/DebugLogger.js" as DebugLogger
import "js/LLMApi.js" as LLMApi
import "js/TaskRunner.js" as TaskRunner

ApplicationWindow
{
    id: app

    // Claude Generated: optional diagnostic log (Settings → Write log file). While on, the debug
    // level is at least "Informative" and every line is also stored by LogFile.
    LogFile { id: logFile }
    ConfigurationValue {
        id: logToFileConfig
        key: "/SailorAI/log_to_file"
        defaultValue: false
        onValueChanged: app.applyLogSettings()
    }
    function applyLogSettings() {
        var on = logToFileConfig.value === true || logToFileConfig.value === "true"
        DebugLogger.setSink(on ? logFile.write : null)
        LLMApi.setSink(on ? logFile.write : null)   // the copy of DebugLogger.js inside LLMApi.js
        if (on) {
            DebugLogger.setDebugLevel(Math.max(2, DebugLogger.getDebugLevel()))
            LLMApi.setDebugLevel(2)
        }
    }
    Component.onCompleted: applyLogSettings()

    // Claude Generated: scheduler for assistant tasks with a daily time. Works only while the app
    // process runs (a closed app cannot be woken). A task that was due while the app was closed runs
    // shortly after start (catch-up). Decision Q4 (docs/UX_REVIEW.md): a due task opens a chat by
    // itself only while the Assistant tab or today's assistant chat is in front. Otherwise it stays
    // due (not marked as run): a notice says so once per task and day, the task row in the Assistant
    // tab shows "due" (dueTaskIds), and a later tick or the play button runs it.
    // Unattended runs get read tools only (see ChatPage.unattended / nextRequestUnattended).
    property var dueTaskIds: []
    property var _dueNoticeShown: ({})   // "<day>|<task id>" -> true

    // What is in front: "tab" (Assistant tab of the tab host), "chat" (today's assistant chat) or ""
    function _assistantFront() {
        var top = pageStack.currentPage
        if (!top) return ""
        if (pageStack.depth === 1 && top.assistantTab && top.currentTab === top.assistantTab) return "tab"
        if (top.isTodayAssistantChat && top.isTodayAssistantChat()) return "chat"
        return ""
    }

    function _dueNoticeOnce(day, task, text) {
        var key = day + "|" + task.id
        if (_dueNoticeShown[key]) return
        _dueNoticeShown[key] = true
        Notices.show(text)
        DebugLogger.logNormal("Scheduler", "Notice shown for task '" + task.name + "'")
    }

    function runDueAssistantTasks() {
        var now = new Date()
        var day = Qt.formatDate(now, "yyyy-MM-dd")
        var due = simpleDb.dueAssistantTasks(day, Qt.formatTime(now, "hh:mm"))
        dueTaskIds = due.map(function(t) { return t.id })
        if (due.length === 0) return
        var task = due[0]
        var front = _assistantFront()
        if (front === "") {
            DebugLogger.logInfo("Scheduler", "Task '" + task.name + "' is due; waiting until the Assistant tab or today's assistant chat is in front ("
                                + due.length + " due)")
            _dueNoticeOnce(day, task, qsTr("Task “%1” is due. Open the Assistant tab to run it.").arg(task.name))
            return
        }
        if (front === "chat" && task.dest !== "own") {
            // Today's chat is open: run the task right there, with the chat's model and read tools only
            var chat = pageStack.currentPage
            if (chat.isGenerating || chat.textInputBusy()) {
                DebugLogger.logInfo("Scheduler", "Task '" + task.name + "' is due; today's chat is busy, trying again at the next tick")
                _dueNoticeOnce(day, task, qsTr("Task “%1” is due. It starts when this chat is free.").arg(task.name))
                return
            }
            simpleDb.markTaskAutoRun(task.id, day)
            dueTaskIds = dueTaskIds.filter(function(id) { return id !== task.id })
            DebugLogger.logNormal("Scheduler", "Starting assistant task '" + task.name + "' in the open chat (due " + task.schedule + ")")
            chat.runTaskInChat(task, task.prompt, false, true)
            return
        }
        simpleDb.markTaskAutoRun(task.id, day)
        dueTaskIds = dueTaskIds.filter(function(id) { return id !== task.id })
        if (LLMApi.getProviderAliases().indexOf(task.provider_alias) === -1) {
            DebugLogger.logNormal("Scheduler", "Task '" + task.name + "' skipped: its provider is no longer configured")
            Notices.show(qsTr("Task “%1” was skipped: its model is no longer configured.").arg(task.name))
            return
        }
        DebugLogger.logNormal("Scheduler", "Starting assistant task '" + task.name + "' (due " + task.schedule + ", front " + front + ")")
        TaskRunner.runTask(pageStack, simpleDb, task, true)
    }

    Timer {
        interval: 60000
        repeat: true
        running: true
        onTriggered: app.runDueAssistantTasks()
    }

    Timer {
        interval: 6000   // catch-up after start, once the providers are loaded
        running: true
        onTriggered: app.runDueAssistantTasks()
    }

    // Global simple database instance
    property alias database: simpleDb
    SimpleDatabase {
        id: simpleDb
    }

    // Cover statistics
    property int activeProviderCount: 0
    property int conversationCount: 0
    property bool hasActiveProviders: false

    // Claude Generated: Single pending photo action, consumed exactly once by ConversationListPage.
    // Shape: { mode: "camera" | "share", prompt: string, imagePath: string }
    property var pendingPhotoAction: null

    // Claude Generated: D-Bus adaptor — handles homescreen launch and "Open with"
    // (X-Maemo-* MIME open). Service name must stay harbour.harbour-sailorAI
    // (Sailjail only allows owning OrganizationName.ApplicationName); path and
    // iface use underscores because D-Bus forbids hyphens there.
    DBusAdaptor {
        service: "harbour.harbour-sailorAI"
        path: "/harbour/harbour_sailorAI"
        iface: "harbour.harbour_sailorAI"

        function openUrl(url) {
            // Called without arguments on a plain launcher tap; with a URL
            // (string or list) when opening a file. Always raise the window.
            app.activate()
            if (url === undefined || url === null) return
            var path = Array.isArray(url) ? (url.length > 0 ? url[0].toString() : "") : url.toString()
            if (path.indexOf("file://") === 0) path = path.substring(7)
            if (path !== "") dispatchPhotoAction({ "mode": "share", "imagePath": path, "prompt": "" })
        }
    }

    // Claude Generated: Share target. The Sailfish share framework calls the convention service
    // <OrganizationName>.<ApplicationName> = harbour.harbour-sailorAI on org.sailfishos.share
    // (the custom Service= in the desktop [X-Share Method] is ignored), so we register a
    // ShareProvider here. Autostart is provided by dbus/harbour.harbour-sailorAI.service.
    // 'method' must match the X-Share-Methods name in the .desktop file.
    ShareProvider {
        method: "sailorAI_share"
        registerName: true
        capabilities: ["image/jpeg", "image/png", "image/gif", "image/webp", "image/bmp"]

        onTriggered: {
            if (!resources || resources.length === 0) return
            var r = resources[0]
            var path = ""
            if (typeof r === "string") {
                path = r
            } else if (r) {
                path = (r.filePath || r.url || r.path || r.data || "").toString()
            }
            DebugLogger.logVerbose("ShareProvider", "raw resource: " + JSON.stringify(r) + " resolved path: " + path)
            if (path.indexOf("file://") === 0) path = path.substring(7)
            if (path !== "") dispatchPhotoAction({ "mode": "share", "imagePath": path, "prompt": "" })
        }
    }

    // Claude Generated: Activate the app, return to the conversation list (root), and queue the
    // photo action. ConversationListPage consumes it (deferred) via onStatusChanged(Active) /
    // onPendingPhotoActionChanged. Idempotent: the consumer clears it before dispatching.
    function dispatchPhotoAction(action) {
        app.activate()
        app.pendingPhotoAction = action
        if (pageStack.depth > 1) {
            pageStack.pop(null, PageStackAction.Immediate)
        }
    }

    initialPage: Component { ConversationListPage { } }

    allowedOrientations: defaultAllowedOrientations

    // Qt.callLater is not available in Qt 5.6 (Sailfish) — use zero-interval Timers instead

    Timer {
        id: newChatTimer
        interval: 50
        repeat: false
        onTriggered: {
            if (pageStack.currentPage && pageStack.currentPage.newConversation) {
                pageStack.currentPage.newConversation()
            }
        }
    }

    cover: Component {
        CoverPage {
            id: coverPage
            activeProviderCount: app.activeProviderCount
            conversationCount: app.conversationCount
            hasActiveProviders: app.hasActiveProviders

            onNewChatRequested: {
                app.activate()
                if (pageStack.currentPage && pageStack.currentPage.newConversation) {
                    pageStack.currentPage.newConversation()
                } else {
                    pageStack.pop(null, PageStackAction.Immediate)
                    newChatTimer.restart()
                }
            }

            onDescribePhotoRequested: {
                dispatchPhotoAction({ "mode": "camera", "imagePath": "",
                    "prompt": qsTr("Please describe this photo in %1.").arg(Qt.locale().nativeLanguageName),
                    "name": qsTr("Describe photo") })
            }

            onTranslateTextRequested: {
                dispatchPhotoAction({ "mode": "camera", "imagePath": "",
                    "prompt": qsTr("Please translate all text visible in this photo to %1.").arg(Qt.locale().nativeLanguageName),
                    "name": qsTr("Translate photo") })
            }
        }
    }

}
