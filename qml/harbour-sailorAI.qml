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
import "js/MailWatch.js" as MailWatch
import "js/TodoReminders.js" as TodoReminders
import "js/TaskScheduling.js" as TaskScheduling
import "js/ReviewLogic.js" as ReviewLogic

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
    // shortly after start (catch-up). The rules are in js/TaskScheduling.js (decide):
    // - Assistant tab or today's assistant chat in front: decision Q4 (docs/UX_REVIEW.md), unchanged:
    //   the task runs in the open chat or opens its chat in front.
    // - Otherwise, decision "A" of Dec 22, 2026: a task with "Start in the background" on (tasks.background,
    //   NULL = on) starts unattended without touching the page stack (ChatPageRegistry background
    //   page), one at a time, not while today's assistant conversation has a live page, not after
    //   MAX_FAILURES_PER_DAY failed runs that day. Its end gives the "run" notification.
    // - With the switch off (or after the failures): the task stays due (not marked as run): a notice
    //   says so once per task and day, the task's row on the Tasks page and the Assistant tab's
    //   "Tasks" row show "due" (dueTaskIds), and a later tick or the play button runs it.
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

    // Claude Generated: system notification "task is due" while the app is in the background
    // (Settings -> Notifications). Once per task and day (persisted key), so the foreground timer
    // and the background wake never notify twice.
    function _dueNotificationOnce(task) {
        if (app.applicationActive || !notifier || !notifier.kindOn("due")) return
        if (!notifier.claimOnce("due|" + task.id)) return
        notifier.notify("due", qsTr("Task “%1” is due").arg(task.name),
                        qsTr("Open the Assistant tab to run it."),
                        { slot: "due:" + task.id, page: "assistant",
                          genericSummary: qsTr("A task is due"), genericBody: qsTr("Open the Assistant tab to run it.") })
    }

    // Claude Generated: the scheduled run that is going on: { page, task, day, background, started }
    // or null. Set for runs the scheduler starts (in front and in the background); ended by
    // notifyAnswerFinished or by scheduledRunWatch. While it runs, no background start and the
    // background wake waits for it (_onWake).
    property var _scheduledRun: null
    // Failed background runs of the day, "YYYY-MM-DD|n" (TaskScheduling.failuresOn)
    ConfigurationValue { id: scheduledRunFailuresConfig; key: "/SailorAI/scheduled_run_failures"; defaultValue: "" }
    // Notices for the user while the app was in the background: shown when it comes to the front
    property var _laterNotices: []

    function _noticeWhenInFront(text) {
        if (app.applicationActive) Notices.show(text)
        else _laterNotices = _laterNotices.concat([text])
    }

    function _scheduledRunBusy() {
        var r = _scheduledRun
        return !!r && !!r.page && r.page.isGenerating === true
    }

    // Today's assistant conversation has a live page (answering, or open somewhere on the stack):
    // a background run into it would type into the user's chat or run two answers. Claude Generated
    function _todayAssistantPageLive() {
        var list = chatPages.pages
        for (var i = 0; i < list.length; i++) {
            var p = list[i]
            if (p && p.isTodayAssistantChat && p.isTodayAssistantChat()) return true
        }
        return false
    }

    function _trackScheduledRun(page, task, day, background) {
        _scheduledRun = { page: page, task: task, day: day, background: background, started: Date.now() }
        scheduledRunWatch.restart()
    }

    // The tracked run ended (answer done, failed or stopped), or its page is gone. Claude Generated
    function _endScheduledRun(page, why) {
        var run = _scheduledRun
        if (!run || run.page !== page) return
        _scheduledRun = null
        scheduledRunWatch.stop()
        var stopped = !!page && page.endedByStop === true
        var failed = !page || (!stopped && page.lastAnswerFailed && page.lastAnswerFailed())
        DebugLogger.logInfo("Scheduler", (run.background ? "Background" : "Scheduled") + " run of task '" + run.task.name + "' finished ("
                            + why + "): " + (stopped ? "stopped by the user" : (failed ? "FAILED, no answer" : "answer saved"))
                            + ", " + Math.round((Date.now() - run.started) / 1000) + " s")
        if (run.background && failed && !stopped) _backgroundRunFailed(run.task, run.day, why)
        if (_wakeHeld) _finishWake("scheduled run ended")
    }

    // Rule against a loop of paid requests: the task is already marked as run today (never retried
    // by itself); the failure is counted, and from MAX_FAILURES_PER_DAY on no task starts in the
    // background that day. One notice when the app is in front. Claude Generated
    function _backgroundRunFailed(task, day, why) {
        var stored = TaskScheduling.addFailure(scheduledRunFailuresConfig.value, day)
        scheduledRunFailuresConfig.value = stored
        var n = TaskScheduling.failuresOn(stored, day)
        DebugLogger.logNormal("Scheduler", "Background run of task '" + task.name + "' failed (" + why + "); failed runs today: " + n
                              + (n >= TaskScheduling.MAX_FAILURES_PER_DAY ? ", no further background start today" : ""))
        _noticeWhenInFront(qsTr("“%1” could not run in the background. Run it by hand from the Assistant tab.").arg(task.name))
    }

    // Safety net: a run whose page is gone or that never started generating is ended here
    // (notifyAnswerFinished covers the normal end). Claude Generated
    Timer {
        id: scheduledRunWatch
        interval: 30000
        repeat: true
        onTriggered: {
            var r = app._scheduledRun
            if (!r) { stop(); return }
            if (!r.page) app._endScheduledRun(r.page, "page gone")
            else if (!r.page.isGenerating) app._endScheduledRun(r.page, "not generating")
        }
    }

    function runDueAssistantTasks() {
        var now = new Date()
        var day = Qt.formatDate(now, "yyyy-MM-dd")
        var due = simpleDb.dueAssistantTasks(day, Qt.formatTime(now, "hh:mm"))
        dueTaskIds = due.map(function(t) { return t.id })
        if (due.length === 0) return
        var task = due[0]
        var front = _assistantFront()
        var chat = front === "chat" ? pageStack.currentPage : null
        var d = TaskScheduling.decide({
            task: task,
            day: day,
            front: front,
            appActive: app.applicationActive,
            providerOk: LLMApi.getProviderAliases().indexOf(task.provider_alias) !== -1,
            modelOk: !!task.model_name,
            chatBusy: chat ? (chat.isGenerating || chat.textInputBusy()) : false,
            dayBusy: front === "" ? _todayAssistantPageLive() : false,
            runBusy: _scheduledRunBusy(),
            failuresToday: TaskScheduling.failuresOn(scheduledRunFailuresConfig.value, day)
        })
        if (d.action === "wait") {
            if (d.reason === "chat-busy") {
                DebugLogger.logInfo("Scheduler", "Task '" + task.name + "' is due; today's chat is busy, trying again at the next tick")
                _dueNoticeOnce(day, task, qsTr("Task “%1” is due. It starts when this chat is free.").arg(task.name))
            } else if (d.reason === "run-busy" || d.reason === "day-busy") {
                DebugLogger.logInfo("Scheduler", "Task '" + task.name + "' is due; background start waits ("
                                    + (d.reason === "run-busy" ? "another scheduled run is still going" : "today's assistant chat is open or answering") + ")")
            } else {
                // not-in-front (switch off) or failed-today: the old rule
                DebugLogger.logInfo("Scheduler", "Task '" + task.name + "' is due; waiting until the Assistant tab or today's assistant chat is in front ("
                                    + due.length + " due" + (d.reason === "failed-today" ? ", background starts stopped after failed runs today" : "") + ")")
                _dueNoticeOnce(day, task, qsTr("Task “%1” is due. Open the Assistant tab to run it.").arg(task.name))
                _dueNotificationOnce(task)
            }
            return
        }
        simpleDb.markTaskAutoRun(task.id, day)
        dueTaskIds = dueTaskIds.filter(function(id) { return id !== task.id })
        if (d.action === "skip") {
            DebugLogger.logNormal("Scheduler", "Task '" + task.name + "' skipped (" + d.reason + "): its provider or model is no longer configured")
            var skipText = qsTr("Task “%1” was skipped: its model is no longer configured.").arg(task.name)
            if (front === "") _noticeWhenInFront(skipText)
            else Notices.show(skipText)
            return
        }
        if (d.action === "inChat") {
            // Today's chat is open: run the task right there, with the chat's model and read tools only
            DebugLogger.logNormal("Scheduler", "Starting assistant task '" + task.name + "' in the open chat (due " + task.schedule + ")")
            chat.runTaskInChat(task, task.prompt, false, true)
            _rememberScheduledRun(chat, task.name)
            _trackScheduledRun(chat, task, day, false)
            return
        }
        if (d.action === "background") {
            _startBackgroundRun(task, day)
            return
        }
        DebugLogger.logNormal("Scheduler", "Starting assistant task '" + task.name + "' (due " + task.schedule + ", front " + front + ")")
        // runTask returns the chat page (app.openChat); a reused live page of the assistant day
        // is not an unattended run page and is not remembered. Claude Generated
        var runPage = TaskRunner.runTask(app, simpleDb, task, true)
        if (runPage && runPage.unattended === true) {
            _rememberScheduledRun(runPage, task.name)
            _trackScheduledRun(runPage, task, day, false)
        }
    }

    // Claude Generated (decision "A", Dec 22, 2026): start a due task unattended without touching
    // the page stack. The page is made by the chat-page registry off the stack (keep generating),
    // writes into today's assistant chat or the task's own conversation (task.dest) and is
    // destroyed by the registry's sweep once the answer has ended. The task is marked as run
    // before (once per day, also when it fails).
    function _startBackgroundRun(task, day) {
        DebugLogger.logInfo("Scheduler", "Background run of task '" + task.name + "' starts (due " + task.schedule + ", result in "
                            + (task.dest === "own" ? "its own conversation" : "today's assistant chat") + ", app "
                            + (app.applicationActive ? "in front" : "in the background") + ")")
        var page = TaskRunner.runTask(app, simpleDb, task, true, { background: true })
        if (!page) {
            DebugLogger.logError("Scheduler", "Background run of task '" + task.name + "': no chat page")
            _backgroundRunFailed(task, day, "no chat page")
            return
        }
        _rememberScheduledRun(page, task.name)
        _trackScheduledRun(page, task, day, true)
        // Ended already inside its creation (e.g. no API key): answerEndTimer reports it; the
        // watch ends a run that never started at its next tick
        if (!page.isGenerating) DebugLogger.logInfo("Scheduler", "Background run of task '" + task.name + "' is not generating after its start")
    }

    // ------------------------------------------------------------------------------------------
    // Claude Generated: notifications, background wake and mail watch (docs/ASSISTANT.md
    // "Notifications"). Everything is off by default and works only while the app process runs.

    // NotificationService through a Loader: if Nemo.Notifications cannot be loaded, the app still
    // starts and notifications are simply off (notifier is null).
    Loader {
        id: notifierLoader
        source: "components/NotificationService.qml"
        onStatusChanged: if (status === Loader.Error) DebugLogger.logError("Notify", "NotificationService could not be loaded")
    }
    property Item notifier: notifierLoader.status === Loader.Ready ? notifierLoader.item : null

    // The mail models exist only while the mail watch is on
    Loader {
        id: mailWatcherLoader
        active: app.notifier !== null && app.notifier.mailWatchOn
        source: "components/MailWatcher.qml"
        onLoaded: item.notifier = app.notifier
        onStatusChanged: if (status === Loader.Error) DebugLogger.logError("MailWatch", "MailWatcher could not be loaded")
    }

    // Scheduled runs whose end becomes a "run finished" notification: [{ page, name }]
    property var _scheduledRuns: []
    function _rememberScheduledRun(page, name) {
        _scheduledRuns = _scheduledRuns.filter(function(r) { return r.page && r.page !== page })
        _scheduledRuns.push({ page: page, name: name })
    }

    // Called by ChatPage when an answer has finished (isGenerating true -> false). A scheduled run
    // gives "run finished" (once per run), any other answer "answer finished"; both only while the
    // app is not in front.
    // Keep generating (Claude Generated): an answer that ends while its page is off the stack
    // (the user left the chat) is saved by the page itself; with the app in front a notice says
    // so, otherwise the notification's tap opens the Chats or Assistant tab (the page is gone by
    // then). An answer the user stopped (Stop button, cover Stop, "Cancel answer") gives neither.
    function notifyAnswerFinished(page) {
        if (!page) return
        _notifyAnswerFinished(page)
        // The scheduler's run ended (after its notification, so a held wake ends last). Claude Generated
        if (_scheduledRun && _scheduledRun.page === page) _endScheduledRun(page, "answer ended")
    }
    function _notifyAnswerFinished(page) {
        var run = null
        var rest = []
        for (var i = 0; i < _scheduledRuns.length; i++) {
            var r = _scheduledRuns[i]
            if (!r.page) continue
            if (r.page === page && run === null) run = r
            else rest.push(r)
        }
        _scheduledRuns = rest
        if (page.endedByStop === true) return
        var offStack = !_chatPageOnStack(page)
        var name = page.displayConversationName ? page.displayConversationName(page.conversationName) : (page.conversationName || "")
        if (app.applicationActive) {
            // A failed scheduled run gets the scheduler's own notice instead (_backgroundRunFailed). Claude Generated
            if (offStack && !(run && page.lastAnswerFailed && page.lastAnswerFailed())) Notices.show(qsTr("Answer ready: %1").arg(name))
            return
        }
        if (!notifier) return
        var target = offStack ? (page.assistantMode ? "assistant" : "chats") : "current"
        if (run) {
            // A run that ended without an answer (error) says so instead of "is ready". Claude Generated
            if (page.lastAnswerFailed && page.lastAnswerFailed()) {
                notifier.notify("run", qsTr("“%1” did not finish").arg(run.name), qsTr("The scheduled task ended without an answer."),
                                { slot: "run", page: target,
                                  genericSummary: qsTr("Scheduled task failed"), genericBody: qsTr("Open SailorAI to see why.") })
                return
            }
            notifier.notify("run", qsTr("“%1” is ready").arg(run.name), qsTr("The scheduled task has finished."),
                            { slot: "run", page: target,
                              genericSummary: qsTr("Scheduled task finished"), genericBody: qsTr("Open SailorAI to read the result.") })
            return
        }
        notifier.notify("answer", qsTr("Answer ready"), name,
                        { slot: "answer", page: target,
                          genericSummary: qsTr("Answer ready"), genericBody: qsTr("Open SailorAI to read it.") })
    }

    // Overdue to-dos: once per item and day (persisted key), grouped
    function checkOverdueTodos() {
        if (!notifier || !notifier.kindOn("todo")) return
        var today = Qt.formatDate(new Date(), "yyyy-MM-dd")
        var overdue = MailWatch.overdueTodos(simpleDb.loadTodos("open", 200), today)
        var fresh = overdue.filter(function(t) { return notifier.claimOnce("todo|" + t.id) })
        DebugLogger.logInfo("Notify", "to-dos: overdue " + overdue.length + ", new today " + fresh.length)
        notifier.notifyGroup("todo", fresh, function(t) {
            return { id: t.id, summary: qsTr("Overdue: %1").arg(t.title), body: qsTr("Was due on %1").arg(t.due),
                     genericSummary: qsTr("Overdue to-do"), genericBody: qsTr("A to-do is overdue.") }
        }, function(n) {
            return { summary: qsTr("Overdue to-dos"), body: qsTr("%n more overdue to-do(s).", "", n) }
        }, "todos")
    }

    // ------------------------------------------------------------------------------------------
    // Claude Generated: reminders at a to-do's due time (docs/ASSISTANT.md "To-dos"). Rules in
    // js/TodoReminders.js: open items with date + time, due time reached, not older than 24 h,
    // reminder not sent yet (reminded_at). Sent with the "To-dos" notification switch only;
    // reminded_at is written even if publishing fails, so a broken notifier cannot loop.
    // While the app runs, todoReminderTimer fires at the next due time (on the minute); in the
    // background the wake's check run (runChecks) calls this too, so there it is only as exact
    // as the wake interval. The timer does not depend on the wake.
    function checkTodoReminders() {
        if (!notifier || !notifier.kindOn("todo")) return
        var now = Date.now()
        var due = TodoReminders.dueReminders(simpleDb.loadTodoReminderCandidates(), now)
        if (due.length === 0) return
        DebugLogger.logInfo("Notify", "to-do reminders due: " + due.length)
        for (var i = 0; i < due.length; i++) simpleDb.markTodoReminded(due[i].id, now)
        notifier.notifyGroup("todo", due, function(t) {
            return { id: "remind" + t.id, summary: t.title, body: qsTr("Due now (%1)").arg(t.due_time),
                     genericSummary: qsTr("To-do reminder"), genericBody: qsTr("A to-do is due now.") }
        }, function(n) {
            return { summary: qsTr("To-do reminders"), body: qsTr("%n more to-do(s) due now.", "", n) }
        }, "todos")
    }

    // Arms todoReminderTimer for the next reminder (at most 10 min ahead, then re-armed), or
    // stops it. Called at start, after every change to the to-dos (SimpleDatabase
    // todoDataChanged), after each check run and when the "To-dos" switch changes. Claude Generated
    function armTodoReminder() {
        if (!notifier || !notifier.kindOn("todo")) {
            if (todoReminderTimer.running) DebugLogger.logInfo("Notify", "to-do reminder timer off")
            todoReminderTimer.stop()
            return
        }
        var now = Date.now()
        var at = TodoReminders.nextReminderAt(simpleDb.loadTodoReminderCandidates(), now)
        // +500 ms: fire just after the minute, not a hair before it
        var interval = TodoReminders.timerInterval(at > 0 ? at + 500 : 0, now, 1000, 600000)
        if (interval <= 0) { todoReminderTimer.stop(); return }
        todoReminderTimer.interval = interval
        todoReminderTimer.restart()
        DebugLogger.logVerbose("Notify", "to-do reminder timer in " + Math.round(interval / 1000) + " s")
    }
    Timer {
        id: todoReminderTimer
        repeat: false
        onTriggered: {
            try { app.checkTodoReminders() } catch (e) { DebugLogger.logError("Notify", "to-do reminders failed: " + e) }
            app.armTodoReminder()
        }
    }
    // Several writes in one action (e.g. marking three reminders) re-arm once
    Timer {
        id: todoReminderRearm
        interval: 0
        repeat: false
        onTriggered: app.armTodoReminder()
    }
    Connections {
        target: simpleDb
        onTodoDataChanged: todoReminderRearm.restart()
    }

    // One check run: due tasks, overdue to-dos, mail watch. done() is called at the end (the
    // background wake goes back to sleep then). Overlapping triggers wait for the running check.
    property bool _checking: false
    property var _checkDone: []
    property double _lastCheck: 0
    function runChecks(trigger, done) {
        if (done) _checkDone.push(done)
        if (_checking) return
        _checking = true
        _lastCheck = Date.now()
        DebugLogger.logInfo("Notify", "check run (" + trigger + ")")
        var finish = function() {
            app._checking = false
            app.armTodoReminder()
            var callbacks = app._checkDone
            app._checkDone = []
            for (var i = 0; i < callbacks.length; i++) {
                try { callbacks[i]() } catch (e) { DebugLogger.logError("Notify", "check callback failed: " + e) }
            }
        }
        try {
            runDueAssistantTasks()
            checkOverdueTodos()
            checkTodoReminders()
        } catch (e) {
            DebugLogger.logError("Notify", "check failed: " + e)
        }
        if (mailWatcherLoader.status === Loader.Ready && mailWatcherLoader.item) {
            checkGuard.restart()
            mailWatcherLoader.item.check(function() { checkGuard.stop(); finish() })
        } else {
            finish()
        }
    }
    // A mail check that never answers must not keep the wake running (MailAccess has its own 20 s
    // watchdog per request; the rating request 60 s)
    Timer {
        id: checkGuard
        interval: 150000
        onTriggered: {
            DebugLogger.logError("Notify", "check run did not finish in time")
            app._checking = false
            var callbacks = app._checkDone
            app._checkDone = []
            for (var i = 0; i < callbacks.length; i++) { try { callbacks[i]() } catch (e) { } }
        }
    }

    // Foreground (and background while the phone is awake): the checks other than due tasks run
    // at the chosen interval, from the scheduler's 60 s timer
    // Returns true when a check run was started (it includes runDueAssistantTasks).
    function runChecksIfDue(trigger) {
        if (!notifier || !notifier.anyOn || _checking) return false
        if (Date.now() - _lastCheck < notifier.checkMinutes * 60000 - 5000) return false
        runChecks(trigger)
        return true
    }

    // Background wake: Nemo.KeepAlive's BackgroundJob (the type name on SFOS 5.2: DeclarativeBackgroundJob,
    // exported as BackgroundJob 1.1/1.2; read from the phone's plugins.qmltypes) wakes the RUNNING app at
    // the chosen interval, also with the screen off; `triggered` fires, `finished()` ends the job. Created with Qt.createQmlObject so that a missing module
    // or a refused sandbox only disables the wake (the 60 s timer still works while the phone is
    // awake). It exists only while a notification feature and "Check while the screen is off" are on.
    property var _wake: null
    function updateWake() {
        var want = notifier !== null && notifier.wakeWanted
        if (!want) {
            if (_wake) {
                try { _wake.enabled = false } catch (e) { }
                _wake.destroy()
                _wake = null
                DebugLogger.logInfo("Notify", "background wake off")
            }
            return
        }
        if (!_wake) {
            var versions = ["1.2", "1.1"]
            for (var i = 0; i < versions.length && !_wake; i++) {
                try {
                    _wake = Qt.createQmlObject(
                        "import QtQuick 2.0\n" +
                        "import Nemo.KeepAlive " + versions[i] + "\n" +
                        "BackgroundJob {\n" +
                        "    property int minutes: 15\n" +
                        "    signal wakeUp()\n" +
                        "    enabled: true\n" +
                        "    frequency: minutes <= 5 ? BackgroundJob.FiveMinutes\n" +
                        "             : minutes <= 15 ? BackgroundJob.FifteenMinutes\n" +
                        "             : minutes <= 30 ? BackgroundJob.ThirtyMinutes : BackgroundJob.OneHour\n" +
                        "    onTriggered: wakeUp()\n" +
                        "}\n", app, "BackgroundWake")
                    DebugLogger.logInfo("Notify", "background wake created (Nemo.KeepAlive " + versions[i] + ")")
                } catch (e) {
                    DebugLogger.logError("Notify", "background wake not available with Nemo.KeepAlive " + versions[i] + ": " + e)
                    _wake = null
                }
            }
            if (!_wake) return
            _wake.wakeUp.connect(app._onWake)
        }
        _wake.minutes = notifier.checkMinutes
        _wake.enabled = true
        DebugLogger.logInfo("Notify", "background wake enabled, every " + notifier.checkMinutes + " min")
    }
    function _onWake() {
        DebugLogger.logInfo("Notify", "background wake")
        // Claude Generated: with the app in front the foreground timer does the checks; a wake check
        // running a mail query next to the user's actions coincided with a crash (Dec 21, 2026, log
        // ended at "MailAccess: request list account=3"), so the wake skips then.
        if (app.applicationActive) {
            DebugLogger.logInfo("Notify", "background wake skipped: app is in front")
            if (app._wake) { try { app._wake.finished() } catch (e) { } }
            return
        }
        runChecks("wake", function() {
            // A scheduled run is going on (started by this check or before): the wake ends only when
            // it is done, at most wakeHoldTimer.interval later, so the device can sleep again.
            // Claude Generated (decision "A", Dec 22, 2026)
            if (app._scheduledRunBusy()) {
                app._wakeHeld = true
                if (!wakeHoldTimer.running) wakeHoldTimer.start()
                DebugLogger.logInfo("Notify", "background wake held: scheduled run of '" + app._scheduledRun.task.name
                                    + "' still going (at most " + Math.round(wakeHoldTimer.interval / 60000) + " min)")
                return
            }
            app._finishWake("checks done")
        })
    }
    property bool _wakeHeld: false
    function _finishWake(why) {
        wakeHoldTimer.stop()
        var held = _wakeHeld
        _wakeHeld = false
        if (held) DebugLogger.logInfo("Notify", "background wake finished: " + why)
        if (app._wake) { try { app._wake.finished() } catch (e) { } }
    }
    // Hard cap of a held wake: the run goes on (the process lives), but the device may sleep
    Timer {
        id: wakeHoldTimer
        interval: 300000
        repeat: false
        onTriggered: app._finishWake("5 min cap reached, the scheduled run goes on")
    }
    Connections {
        target: app.notifier
        ignoreUnknownSignals: true
        onWakeWantedChanged: app.updateWake()
        onCheckMinutesChanged: app.updateWake()
        onTodoOnChanged: todoReminderRearm.restart()
    }
    onNotifierChanged: { updateWake(); todoReminderRearm.restart() }

    // Notifications about the app's own events are obsolete once the app is in front
    // Claude Generated: notices kept while the app was in the background (background runs) come now
    onApplicationActiveChanged: {
        if (applicationActive && notifier) notifier.closeKinds(["due", "run", "answer"])
        if (applicationActive && _laterNotices.length > 0) {
            var texts = _laterNotices
            _laterNotices = []
            for (var i = 0; i < texts.length; i++) Notices.show(texts[i])
        }
    }

    // Notification tap (D-Bus openPage): show a tab of the tab host, or just raise the window
    // ("current"). Deferred a little, so a cold start has its page stack first.
    property string _pendingOpenPage: ""
    function openPage(name) {
        app.activate()
        _pendingOpenPage = String(name || "current")
        openPageTimer.restart()
    }
    Timer {
        id: openPageTimer
        interval: 300
        onTriggered: {
            var name = app._pendingOpenPage
            app._pendingOpenPage = ""
            DebugLogger.logInfo("Notify", "open page '" + name + "'")
            if (name === "" || name === "current") return
            if (pageStack.depth > 1) pageStack.pop(null, PageStackAction.Immediate)
            var host = pageStack.currentPage
            // Tasks are a page over the tab host, not a tab (TasksPage.qml). Claude Generated
            if (name === "tasks" && host && host.openTasks) host.openTasks()
            else if (host && host.showTab) host.showTab(name)
        }
    }

    // The full check run (due tasks + notifications) replaces the plain scheduler call when it is
    // due, so a tick never runs the scheduler twice. Claude Generated
    Timer {
        interval: 60000
        repeat: true
        running: true
        onTriggered: if (!app.runChecksIfDue("timer")) app.runDueAssistantTasks()
    }

    Timer {
        interval: 6000   // catch-up after start, once the providers are loaded
        running: true
        onTriggered: if (!app.runChecksIfDue("start")) app.runDueAssistantTasks()
    }

    // Claude Generated: everything that waits for the user's confirmation, in ONE place. Read by
    // ReviewPage (one row each), the cover ("%n action(s) required" = length) and the Assistant
    // tab ("%n to review"). Returns [{ kind, id, title, detail, item }], grouped by kind:
    //   "todo-proposed"     new to-do proposed by an unattended run      (Accept / Dismiss)
    //   "todo-done"         the assistant suggests an open to-do is done (Accept / Reject)
    //   "task-due"          assistant task due but no chat could open   (Run now / Later)
    // To-dos count only with the to-do switch on; they use the same lists as the To-dos tab's
    // "Suggested" section (loadTodos "proposed" / "suggestedDone").
    //   "proposal-event"    calendar proposal card, pending or failed: new event (Add / Change /
    //                       Dismiss), change of an event (Move / Change / Dismiss), deletion (Delete / Dismiss)
    //   "proposal-note"     note proposal of memory_propose, pending or failed (Save / Edit / Dismiss)
    //   "proposal-note-change"  change of an existing note (memory_update / memory_remove / note
    //                       audit): Apply / Edit / Dismiss, Remove / Dismiss, Merge / Edit / Dismiss
    //   "proposal-mail"     mail draft of mail_draft (Save draft / Edit / Dismiss; Dec 23, 2026)
    // Proposals (LLMApi.proposalReviewRows) count whatever the switches say: they exist only
    // because the assistant proposed them and wait until the user decides. A later kind is
    // appended in Proposals.js proposalReviewRows and gets its section in ReviewPage.
    // Every row also carries its origin (ReviewLogic.withOrigin: conversationId, messageId, when)
    // and the list is in dashboard order (ReviewLogic.orderRows: events by start, notes, to-dos, tasks).
    ConfigurationValue { id: reviewTodosConfig; key: "/SailorAI/assistant_todos_enabled"; defaultValue: true }

    // 'YYYY-MM-DD', 'YYYY-MM-DD HH:MM' or "" of a to-do row. Claude Generated
    function _todoDueText(t) {
        return t && t.due ? t.due + (t.due_time ? " " + t.due_time : "") : ""
    }

    function pendingActions() {
        var out = []
        var todosOn = reviewTodosConfig.value === true || reviewTodosConfig.value === "true"
        if (todosOn) {
            var proposed = simpleDb.loadTodos("proposed", -1)
            // due: 'YYYY-MM-DD' or 'YYYY-MM-DD HH:MM' with a due time (ReviewPage shows it)
            for (var i = 0; i < proposed.length; i++)
                out.push({ kind: "todo-proposed", id: proposed[i].id, title: proposed[i].title,
                           detail: proposed[i].source || "", due: _todoDueText(proposed[i]), item: proposed[i] })
            var done = simpleDb.loadTodos("suggestedDone", -1)
            for (var j = 0; j < done.length; j++)
                out.push({ kind: "todo-done", id: done[j].id, title: done[j].title,
                           detail: _todoDueText(done[j]), due: _todoDueText(done[j]), item: done[j] })
        }
        // Event and note proposals waiting for the user (docs/ASSISTANT.md "Action levels"). Claude Generated
        out = out.concat(LLMApi.proposalReviewRows(simpleDb.loadProposals("open")))
        if (dueTaskIds.length > 0) {
            var tasks = simpleDb.loadTasks()
            for (var k = 0; k < tasks.length; k++) {
                if (dueTaskIds.indexOf(tasks[k].id) === -1) continue
                out.push({ kind: "task-due", id: tasks[k].id, title: tasks[k].name,
                           detail: tasks[k].schedule || "", item: tasks[k] })
            }
        }
        return ReviewLogic.orderRows(out.map(ReviewLogic.withOrigin))
    }

    // ------------------------------------------------------------------------------------------
    // Claude Generated: ONE function per decision (docs/ASSISTANT.md "To review: the action
    // dashboard"). The To-dos tab, the dashboard (ReviewPage) and the proposal cards in a chat all
    // end here; the state is only in the database, whose signals (todoDataChanged,
    // proposalDataChanged) and app.dueTaskIds refresh every place that shows it. Each returns
    // true when the row changed; a second tap, or a tap in the other place, finds the row decided
    // and changes nothing (the SQL keeps each transition to its start state).
    function acceptTodoSuggestion(id) { return _todoDecision("acceptProposedTodo", id) }
    // Dismiss deletes the suggested item (only while it is still 'proposed')
    function dismissTodoSuggestion(id) { return _todoDecision("dismissProposedTodo", id) }
    function acceptTodoDone(id) { return _todoDecision("acceptTodoDoneProposal", id) }
    function rejectTodoDone(id) { return _todoDecision("rejectTodoDoneProposal", id) }
    function _todoDecision(method, id) {
        var ok = simpleDb[method](id)
        if (ok) DebugLogger.logInfo("Review", "To-do " + id + ": " + method)
        else DebugLogger.logNormal("Review", "To-do " + id + ": " + method + " had no effect (already decided?)")
        return ok
    }

    // "Dismiss all" of the dashboard: the ids taken when the user tapped the menu entry. Never a
    // bulk accept. Returns the number of rows dismissed. Claude Generated
    function dismissTodoSuggestions(ids) {
        var n = 0
        for (var i = 0; i < (ids || []).length; i++) if (dismissTodoSuggestion(ids[i])) n++
        DebugLogger.logNormal("Review", "Dismiss all: " + n + " of " + (ids || []).length + " suggested to-do(s) dismissed")
        return n
    }
    function dismissProposals(ids) {
        var n = 0
        for (var i = 0; i < (ids || []).length; i++) if (LLMApi.dismissProposal(simpleDb, ids[i])) n++
        DebugLogger.logNormal("Review", "Dismiss all: " + n + " of " + (ids || []).length + " proposal(s) dismissed")
        return n
    }

    // Claude Generated: "Run now" of a task by hand (Tasks page, a task's run history, a due row
    // of the dashboard). A due scheduled task run by hand counts as today's scheduled run, so the
    // scheduler does not start it a second time. Returns the chat page, or null when the task's
    // provider is gone (a dialog says so).
    function runTaskNow(task) {
        if (!task) return null
        if (LLMApi.getProviderAliases().indexOf(task.provider_alias) === -1) {
            pageStack.push(Qt.resolvedUrl("dialogs/InfoDialog.qml"), {
                "title": qsTr("Provider unavailable"),
                "message": qsTr("This task's provider is no longer configured. Edit the task and pick a model.")
            })
            return null
        }
        if (dueTaskIds.indexOf(task.id) !== -1) {
            simpleDb.markTaskAutoRun(task.id, Qt.formatDate(new Date(), "yyyy-MM-dd"))
            dueTaskIds = dueTaskIds.filter(function(id) { return id !== task.id })
            DebugLogger.logInfo("Review", "Due task " + task.id + " run by hand")
        }
        return TaskRunner.runTask(app, simpleDb, task, false)
    }

    // Claude Generated: open the conversation an action came from (the origin line of a dashboard
    // row). Goes through openChat, so a page that is still answering there is reused. An assistant
    // day opens in assistant mode, a task run or chat as the lists open them. messageId > 0: the
    // chat scrolls to that message (the bot message a proposal card sits under). Returns the page,
    // or null when the conversation is gone.
    function openConversation(conversationId, messageId) {
        var info = simpleDb.conversationInfo(conversationId)
        if (!info) {
            DebugLogger.logNormal("Review", "Conversation " + conversationId + " no longer exists")
            return null
        }
        var props = { "conversationId": info.id, "conversationName": info.name }
        if (info.kind === "assistant") props.assistantMode = true
        var chat = openChat(props)
        if (chat && messageId > 0 && chat.showMessage) chat.showMessage(messageId)
        return chat
    }

    // ------------------------------------------------------------------------------------------
    // Claude Generated: proposal cards (docs/ASSISTANT.md "Action levels and proposal cards").
    // The buttons of every card (chat and "To review") end here, so a card works the same in any
    // page; js/Proposals.js has the rules, the database the state. Accepting builds the calendar
    // config from the settings at the moment of the tap (switches, chosen calendar) and writes
    // through the same checks as calendar_create.
    ConfigurationValue { id: propCalendarEnabledConfig; key: "/SailorAI/assistant_calendar_enabled"; defaultValue: false }
    ConfigurationValue { id: propCalendarWriteConfig; key: "/SailorAI/assistant_calendar_write"; defaultValue: false }
    ConfigurationValue { id: propCalendarNotebookConfig; key: "/SailorAI/assistant_calendar_write_notebook"; defaultValue: "" }
    ConfigurationValue { id: propCalendarNotebookNameConfig; key: "/SailorAI/assistant_calendar_write_notebook_name"; defaultValue: "" }
    // Changing/deleting events (cards 'event_update' / 'event_delete'). Claude Generated
    ConfigurationValue { id: propCalendarModifyConfig; key: "/SailorAI/assistant_calendar_modify"; defaultValue: false }
    function _propOn(v) { return v === true || v === "true" }
    // The calendar for accepting cards: loaded only while writing events is allowed (the list of
    // calendars loads asynchronously; a tap before it is there fails with "try again")
    Loader {
        id: proposalCalendarLoader
        active: app._propOn(propCalendarEnabledConfig.value)
                && (app._propOn(propCalendarWriteConfig.value) || app._propOn(propCalendarModifyConfig.value))
        // by URL, as the cover does: a missing calendar module must not stop the app
        source: "components/CalendarAccess.qml"
        onLoaded: item.notebooksActive = true
        onStatusChanged: if (status === Loader.Error) DebugLogger.logError("Proposals", "CalendarAccess could not be loaded")
    }
    property var _acceptingProposals: ({})   // id -> true while a tap is handled (second guard after the DB claim)

    function _proposalCalendar() {
        var ca = proposalCalendarLoader.item
        return {
            enabled: _propOn(propCalendarEnabledConfig.value),
            writeAllowed: _propOn(propCalendarWriteConfig.value),
            writeNotebook: String(propCalendarNotebookConfig.value || ""),
            notebooks: ca ? ca.notebooks : function() { return [] },
            create: ca ? ca.create : null,
            // Claude Generated: for 'event_update' / 'event_delete' cards
            modifyAllowed: _propOn(propCalendarModifyConfig.value),
            list: ca ? ca.list : null,
            update: ca ? ca.update : null,
            remove: ca ? ca.remove : null
        }
    }

    // Claude Generated: the notes for accepting a note card (kinds 'note', 'note_update',
    // 'note_remove', 'note_merge'): the same key as
    // Settings → Assistant → Notes; the note is appended by LLMApi.memoryAddNote (Proposals.js
    // acceptNoteProposal), the one function the notes page uses as well
    ConfigurationValue { id: propMemoryConfig; key: "/SailorAI/assistant_memory"; defaultValue: "" }
    function _proposalMemory() {
        return {
            items: function() { return LLMApi.parseMemory(propMemoryConfig.value) },
            save: function(items) { propMemoryConfig.value = LLMApi.memorySerialize(items); return true }
        }
    }

    // ------------------------------------------------------------------------------------------
    // Claude Generated (Dec 23, 2026, decision "make mail drafts"): mail draft cards. "Save draft"
    // writes the draft into the Drafts folder of the account (components/MailDraftWriter.qml,
    // loaded only while mail access is on, by URL: a missing Nemo.Email must not stop the app).
    // Nothing is ever sent. "Open in Mail" / "Copy" (in the Edit dialog) only hand the text over.
    ConfigurationValue { id: propMailEnabledConfig; key: "/SailorAI/assistant_mail_enabled"; defaultValue: false }
    Loader {
        id: proposalMailLoader
        active: app._propOn(propMailEnabledConfig.value)
        source: "components/MailDraftWriter.qml"
        onStatusChanged: if (status === Loader.Error) DebugLogger.logError("Proposals", "MailDraftWriter could not be loaded")
    }
    function _proposalMailer() {
        var w = proposalMailLoader.item
        return {
            enabled: _propOn(propMailEnabledConfig.value),
            accounts: w ? w.accountList : function() { return [] },
            saveDraft: w ? w.saveDraft : null
        }
    }
    // fields = { to, cc, subject, body } (a payload or the Edit dialog's fields); opens the system
    // composer with them (jolla-email handles mailto: through new-mail.desktop). Sends nothing.
    function openMailDraftExternally(fields) {
        var url = LLMApi.mailDraftMailto(fields)
        DebugLogger.logInfo("Proposals", "Open in Mail: mailto link of " + url.length + " characters")
        Qt.openUrlExternally(url)
    }
    function copyMailDraft(fields) {
        Clipboard.text = LLMApi.mailDraftPlainText(fields)
        Notices.show(qsTr("Draft copied"))
    }
    // Claude Generated: "Edit" on a mail draft card: To, Cc, subject and text. Saving the dialog only
    // changes the proposal (pending again); the draft is written by "Save draft" on the card.
    function _editMailDraftProposal(p) {
        var pl = p.payload || {}
        var dlg = pageStack.push(Qt.resolvedUrl("dialogs/MailDraftEditDialog.qml"), {
                                     "toText": (pl.to || []).join(", "), "ccText": (pl.cc || []).join(", "),
                                     "subject": String(pl.subject || ""), "body": String(pl.body || ""),
                                     "accountName": String(pl.accountName || ""), "original": String(pl.original || "") })
        dlg.accepted.connect(function() {
            var r = LLMApi.updateMailDraftProposal(simpleDb, p.id, dlg.fields())
            DebugLogger.logInfo("Proposals", "Proposal " + p.id + ": mail draft " + (r.ok ? "changed" : "change refused: " + r.error))
        })
    }

    function acceptProposal(id) {
        if (_acceptingProposals[id]) { DebugLogger.logInfo("Proposals", "Proposal " + id + ": tap ignored, already handling it"); return }
        _acceptingProposals[id] = true
        try {
            // by kind: new event, change, deletion, note or mail draft (Proposals.js). Claude Generated
            LLMApi.acceptProposalAny(simpleDb, _proposalCalendar(), id, function(ok, text, status) {
                DebugLogger.logInfo("Proposals", "Proposal " + id + ": " + (ok ? "done" : "not done") + " (" + status + "): " + text)
            }, _proposalMemory(), _proposalMailer())
        } catch (e) {
            DebugLogger.logError("Proposals", "Proposal " + id + ": accept failed: " + e)
        }
        delete _acceptingProposals[id]
    }

    function dismissProposal(id) {
        DebugLogger.logInfo("Proposals", "Proposal " + id + ": dismiss " + (LLMApi.dismissProposal(simpleDb, id) ? "done" : "had no effect"))
    }

    function editProposal(id) {
        var p = simpleDb.getProposal(id)
        if (!p || !LLMApi.proposalIsOpen(p)) return
        if (p.kind === "event_update") { _editChangeProposal(p); return }
        if (p.kind === "note") { _editNoteProposal(p); return }
        if (p.kind === "note_update" || p.kind === "note_merge") { _editNoteChangeProposal(p); return }
        if (p.kind === "mail_draft") { _editMailDraftProposal(p); return }   // Claude Generated (Dec 23, 2026)
        if (p.kind !== "event") return
        var dlg = pageStack.push(Qt.resolvedUrl("dialogs/ProposalEventDialog.qml"))
        dlg.setFromPayload(p.payload)
        dlg.calendarName = String(propCalendarNotebookNameConfig.value || "")
        dlg.accepted.connect(function() {
            var args = dlg.eventArgs()
            args.notes = p.payload.notes || ""
            var r = LLMApi.updateEventProposal(simpleDb, id, args)
            DebugLogger.logInfo("Proposals", "Proposal " + id + ": change " + (r.ok ? "saved" : "refused: " + r.error))
        })
    }

    // Claude Generated: "Edit" on a note card: the notes dialog on the proposed text. Saving the
    // dialog only changes the proposal (pending again); the note is written by "Save" on the card.
    function _editNoteProposal(p) {
        var dlg = pageStack.push(Qt.resolvedUrl("dialogs/MemoryEditDialog.qml"),
                                 { "note": String((p.payload || {}).text || ""), "title": qsTr("Note proposal") })
        dlg.accepted.connect(function() {
            var r = LLMApi.updateNoteProposal(simpleDb, p.id, dlg.note)
            DebugLogger.logInfo("Proposals", "Proposal " + p.id + ": note " + (r.ok ? "changed" : "change refused: " + r.error))
        })
    }

    // Claude Generated (Dec 22, 2026): "Edit" on a "Change note" card (new text and the pin) or a
    // "Merge notes" card (the merged text). Saving the dialog only changes the proposal (pending
    // again); the notes are written by Apply / Merge on the card.
    function _editNoteChangeProposal(p) {
        var pl = p.payload || {}
        var isUpdate = p.kind === "note_update"
        var dlg = pageStack.push(Qt.resolvedUrl("dialogs/MemoryEditDialog.qml"), {
                                     "note": String((isUpdate ? pl.after : pl.text) || ""),
                                     "title": isUpdate ? qsTr("Change note") : qsTr("Merge notes"),
                                     "showPinned": isUpdate,
                                     "pinned": isUpdate ? (typeof pl.pinned === "boolean" ? pl.pinned : pl.pinnedBefore === true) : false,
                                     "maxChars": LLMApi.MEMORY_MAX_NOTE })
        dlg.accepted.connect(function() {
            var r = LLMApi.updateNoteChangeProposal(simpleDb, p.id, dlg.note, isUpdate ? dlg.pinned : undefined)
            DebugLogger.logInfo("Proposals", "Proposal " + p.id + ": " + p.kind + " " + (r.ok ? "changed" : "change refused: " + r.error))
            if (!r.ok && r.code === "same") Notices.show(qsTr("Not changed: the note already has this text."))
        })
    }

    // ------------------------------------------------------------------------------------------
    // Claude Generated (Dec 22, 2026, decision "note audit as an option"): the note audit. Started
    // only by the user from the notes page (after a dialog with the cost), never on a schedule. The
    // job (components/NoteAuditJob.qml) lives here so it goes on when the notes page is closed; it
    // only creates proposals ("Note changes" in To review). Model: the default model for new chats
    // (Settings), else the last selected one, as a new chat would use.
    ConfigurationValue { id: auditDefaultAliasConfig; key: "/SailorAI/default_provider_alias"; defaultValue: "" }
    ConfigurationValue { id: auditDefaultModelConfig; key: "/SailorAI/default_model"; defaultValue: "" }
    ConfigurationValue { id: auditLastAliasConfig; key: "/SailorAI/last_selected_alias"; defaultValue: "" }
    ConfigurationValue { id: auditLastModelConfig; key: "/SailorAI/last_selected_model"; defaultValue: "" }
    NoteAuditJob {
        id: noteAuditJob
        onFinished: app._noteAuditFinished(result)
    }
    property alias noteAudit: noteAuditJob

    // { aliasId, model, aliasName } of the audit, or null when no configured model is known
    function noteAuditModel() {
        var aliasId = String(auditDefaultAliasConfig.value || "")
        var model = String(auditDefaultModelConfig.value || "")
        if (!aliasId || !model) {
            aliasId = String(auditLastAliasConfig.value || "")
            model = String(auditLastModelConfig.value || "")
        }
        var alias = aliasId ? LLMApi.getProviderAlias(aliasId) : null
        if (!alias || !model) return null
        return { aliasId: aliasId, model: model, aliasName: String(alias.name || aliasId) }
    }

    // Returns true when the audit started; otherwise a notice says why
    function startNoteAudit() {
        var m = noteAuditModel()
        if (!m) {
            Notices.show(qsTr("No model for new chats is set. Choose one in Settings, then start the audit again."))
            return false
        }
        var r = noteAuditJob.start({ aliasId: m.aliasId, model: m.model, db: simpleDb,
                                     items: function() { return LLMApi.parseMemory(propMemoryConfig.value) },
                                     today: Qt.formatDate(new Date(), "yyyy-MM-dd") })
        if (!r.ok) {
            DebugLogger.logNormal("NoteAudit", "Audit not started: " + r.error)
            if (r.error === "notes") Notices.show(qsTr("There are no notes to audit."))
            return false
        }
        return true
    }

    function stopNoteAudit() { noteAuditJob.stop() }

    function _noteAuditFinished(result) {
        var text
        if (result.cancelled) text = qsTr("Note audit stopped. %n suggestion(s) so far, see To review.", "", result.created)
        else if (!result.ok) text = qsTr("Note audit failed: %1").arg(result.error === "unreadable answer"
                                                                     ? qsTr("the model's answer could not be read") : result.error)
        else if (result.created > 0) text = qsTr("Note audit: %n suggestion(s), see To review.", "", result.created)
        else text = qsTr("Note audit: nothing to change.")
        _noticeWhenInFront(text)
    }

    // Claude Generated: "Change" on a card that moves an existing event: the dialog shows the new
    // values; the event and its calendar stay.
    function _editChangeProposal(p) {
        var dlg = pageStack.push(Qt.resolvedUrl("dialogs/ProposalEventDialog.qml"))
        var after = p.payload.after || {}
        dlg.setFromPayload({ title: after.title, start: after.start, end: after.end, allDay: after.allDay,
                             location: after.location, calendarName: p.payload.calendarName })
        dlg.note = qsTr("Changes the existing event in “%1”.").arg(String(p.payload.calendarName || ""))
        dlg.accepted.connect(function() {
            var r = LLMApi.updateEventChangeProposal(simpleDb, p.id, dlg.eventArgs())
            DebugLogger.logInfo("Proposals", "Proposal " + p.id + ": change " + (r.ok ? "saved" : "refused: " + r.error))
        })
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

    // Claude Generated: number of chat pages that are generating an answer right now (user
    // requests, task runs and scheduled/unattended runs alike). Each ChatPage adds itself while
    // its isGenerating is true and removes itself when it ends or the page is destroyed
    // (ChatPage._syncAppGenerating). Read by the cover ("Answer running").
    property int generatingCount: 0
    readonly property bool generating: generatingCount > 0

    // ------------------------------------------------------------------------------------------
    // Claude Generated: "keep generating" (decision of Dec 21, 2026, option 2). Every ChatPage is
    // made and pushed as an object by the registry (components/ChatPageRegistry.qml), so leaving a
    // chat does not destroy it and its answer goes on; the registry destroys pages that are off
    // the stack and idle. Never push ChatPage.qml by URL: always app.openChat(props[, options]).
    ChatPageRegistry {
        id: chatPages
        stack: pageStack
        pageUrl: Qt.resolvedUrl("pages/ChatPage.qml")
    }
    // Bumped on every start/end of an answer and registry change (bindings per conversation)
    readonly property int chatPagesRevision: chatPages.revision

    function openChat(props, options) { return chatPages.openChat(props, options) }
    function liveChatPage(conversationId) { return chatPages.livePage(conversationId) }
    function isChatGenerating(conversationId) { return chatPages.isGenerating(conversationId) }
    function _chatPageOnStack(p) { return chatPages.onStack(p) }
    // Called by ChatPage when isGenerating changes and when it becomes inactive
    function chatPageStateChanged(p) { chatPages.pageStateChanged() }
    // Chat list "Cancel answer" and before deleting a conversation
    function cancelChat(conversationId) { return chatPages.cancel(conversationId) }
    // Cover action Stop
    function stopAllGenerations() {
        var n = chatPages.stopAll()
        DebugLogger.logNormal("Cover", "Stop: " + n + " answer(s) stopped, counter now " + generatingCount)
        return n
    }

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

        // Claude Generated: tap on one of the app's notifications (NotificationService remoteActions).
        // name: "assistant" | "todos" | "tasks" | "chats" | "current"
        function openPage(name) {
            app.openPage(name)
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

    // Claude Generated: the width rule for landscape (CLAUDE.md "Orientation"). Forms, dialogs,
    // chat bubbles and cards are at most this wide and centred, so lines stay readable on a wide
    // screen (about 90 characters at fontSizeSmall). Never narrower than the portrait screen
    // (Screen.width is the short edge), so portrait is unchanged.
    readonly property real contentMaxWidth: Math.max(Screen.width, Math.round(Theme.fontSizeSmall * 45))

    // Qt.callLater is not available in Qt 5.6 (Sailfish) — use zero-interval Timers instead

    // Claude Generated: cover actions. The app is raised, the page stack is taken back to the tab
    // host (as the old New chat action did) and the action runs shortly after on the host, once
    // the stack has settled: "chat" = a new chat, "assistant" = Assistant tab and today's
    // assistant chat on top of it, "todo" = To-dos tab and its new-item dialog, "review" = the
    // "To review" page (ReviewPage.qml) over the Assistant tab.
    property string _coverAction: ""

    Timer {
        id: coverActionTimer
        interval: 50
        repeat: false
        onTriggered: {
            var host = pageStack.currentPage
            var action = app._coverAction
            app._coverAction = ""
            if (!host || !host.newConversation) {
                DebugLogger.logError("Cover", "Action '" + action + "' dropped: the tab host is not in front")
                return
            }
            if (action === "chat") host.newConversation()
            else if (action === "assistant") host.openTodayAssistant()
            else if (action === "todo") host.startNewTodo()
            else if (action === "review") host.openReview()
        }
    }

    function runCoverAction(action) {
        DebugLogger.logNormal("Cover", "Action: " + action + " (page depth " + pageStack.depth + ")")
        app.activate()
        // Today's assistant chat already in front: just show it, do not interrupt it
        if (action === "assistant" && _assistantFront() === "chat") return
        if (pageStack.depth > 1) pageStack.pop(null, PageStackAction.Immediate)
        app._coverAction = action
        coverActionTimer.restart()
    }

    cover: Component {
        CoverPage {
            id: coverPage
            conversationCount: app.conversationCount
            hasActiveProviders: app.hasActiveProviders
            generating: app.generating
            dueTaskCount: app.dueTaskIds.length

            onNewChatRequested: app.runCoverAction("chat")
            onAssistantRequested: app.runCoverAction("assistant")
            onNewTodoRequested: app.runCoverAction("todo")
            onReviewRequested: app.runCoverAction("review")
            // Keep generating: stop every running answer; the app stays in the background
            onStopRequested: app.stopAllGenerations()
        }
    }

}
