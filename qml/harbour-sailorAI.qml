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
    // shortly after start (catch-up). It starts only when no other page is open, so it never
    // interrupts a chat the user is in; the finished run stays on top for the next look.
    // Unattended runs get read tools only (see ChatPage.unattended).
    function runDueAssistantTasks() {
        if (pageStack.depth !== 1) return
        var now = new Date()
        var day = Qt.formatDate(now, "yyyy-MM-dd")
        var due = simpleDb.dueAssistantTasks(day, Qt.formatTime(now, "hh:mm"))
        if (due.length === 0) return
        var task = due[0]
        simpleDb.markTaskAutoRun(task.id, day)
        if (LLMApi.getProviderAliases().indexOf(task.provider_alias) === -1) {
            DebugLogger.logNormal("Scheduler", "Task '" + task.name + "' skipped: its provider is no longer configured")
            return
        }
        DebugLogger.logNormal("Scheduler", "Starting assistant task '" + task.name + "' (due " + task.schedule + ")")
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
