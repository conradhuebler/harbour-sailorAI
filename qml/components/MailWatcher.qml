// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Mail watch (docs/ASSISTANT.md "Notifications", levels 2 and 3). Loaded by harbour-sailorAI.qml
// only while Settings -> Notifications -> Mail watch is on. One check run (check(done)):
//   1. read the newest MailWatch.MAIL_ROWS_PER_ACCOUNT inbox rows of every watched account from
//      the local mail store (MailAccess, read only; no network, nothing is marked or sent),
//   2. new = id above the highest id seen for that account (the first run only records it),
//      unread only,
//   3. a new mail that matches a sender rule or a subject word -> notification (kind "mail"),
//   4. optional (level 3): the other new mails are rated by the chosen model, at most
//      MailWatch.RATE_BATCH per request, never above the daily limit, never twice; only sender,
//      subject and at most 200 characters of the preview are sent; no tools, web off; the
//      answer can only mark a mail important (kind "important").
// The log gets counts and ids, never senders, subjects or model text. Claude Generated.

import QtQuick 2.0
import Nemo.Configuration 1.0
import "../js/MailWatch.js" as MailWatch
import "../js/LLMApi.js" as LLMApi
import "../js/DebugLogger.js" as DebugLogger

Item {
    id: watcher

    property var notifier: null   // NotificationService

    ConfigurationValue { id: accountsConfig; key: "/SailorAI/mailwatch_accounts"; defaultValue: "" }   // "" = all accounts
    ConfigurationValue { id: sendersConfig; key: "/SailorAI/mailwatch_senders"; defaultValue: "[]" }
    ConfigurationValue { id: wordsConfig; key: "/SailorAI/mailwatch_words"; defaultValue: "[]" }
    ConfigurationValue { id: stateConfig; key: "/SailorAI/mailwatch_state"; defaultValue: "{}" }   // { "<account id>": highest seen id }
    ConfigurationValue { id: rateAliasConfig; key: "/SailorAI/mailwatch_rate_alias"; defaultValue: "" }
    ConfigurationValue { id: rateModelConfig; key: "/SailorAI/mailwatch_rate_model"; defaultValue: "" }
    ConfigurationValue { id: rateImportantConfig; key: "/SailorAI/mailwatch_rate_important"; defaultValue: "" }
    ConfigurationValue { id: rateLimitConfig; key: "/SailorAI/mailwatch_rate_limit"; defaultValue: 50 }
    ConfigurationValue { id: rateStateConfig; key: "/SailorAI/mailwatch_rate_state"; defaultValue: "{}" }

    MailAccess { id: mail }

    property bool busy: false
    property var _done: []

    function _finish() {
        busy = false
        var callbacks = _done
        _done = []
        for (var i = 0; i < callbacks.length; i++) {
            try { callbacks[i]() } catch (e) { DebugLogger.logError("MailWatch", "callback failed: " + e) }
        }
    }

    // The ids of the watched accounts: the stored list, or every account when none was stored
    function watchedAccountIds() {
        var all = mail.accountList().map(function(a) { return a.id })
        var stored = MailWatch.parseJson(accountsConfig.value, null)
        if (!Array.isArray(stored)) return all
        return all.filter(function(id) { return stored.indexOf(id) !== -1 })
    }

    // done() is called when the run is over (also when nothing was to do)
    function check(done) {
        if (done) _done.push(done)
        if (busy) return
        busy = true
        var ids = []
        try { ids = watchedAccountIds() } catch (e) { DebugLogger.logError("MailWatch", "accounts failed: " + e) }
        if (ids.length === 0) {
            DebugLogger.logInfo("MailWatch", "no watched account (or the mail store is not loaded yet)")
            _finish()
            return
        }
        var rowsByAccount = {}
        var next = function(i) {
            if (i >= ids.length) { _process(ids, rowsByAccount); return }
            mail.list(ids[i], MailWatch.MAIL_ROWS_PER_ACCOUNT, false, function(rows, error) {
                if (error) DebugLogger.logInfo("MailWatch", "account " + ids[i] + ": read failed")
                rowsByAccount[ids[i]] = (rows || []).filter(function(r) { return Number(r.account) === Number(ids[i]) })
                next(i + 1)
            })
        }
        next(0)
    }

    function _process(ids, rowsByAccount) {
        try {
            var state = MailWatch.parseJson(stateConfig.value, {})
            if (!state || typeof state !== "object") state = {}
            var senders = MailWatch.normalizeRules(MailWatch.parseJson(sendersConfig.value, []))
            var words = MailWatch.normalizeRules(MailWatch.parseJson(wordsConfig.value, []))
            var matched = []
            var candidates = []
            var allRows = []
            var firstRuns = 0
            for (var i = 0; i < ids.length; i++) {
                var rows = rowsByAccount[ids[i]] || []
                allRows = allRows.concat(rows)
                var det = MailWatch.detectNewMail(rows, state[String(ids[i])])
                if (det.newest !== null) state[String(ids[i])] = det.newest
                if (det.firstRun) { if (det.newest !== null) firstRuns++; continue }
                for (var k = 0; k < det.fresh.length; k++) {
                    var m = det.fresh[k]
                    if (m.read) continue
                    if (MailWatch.matchMail(m, senders, words) !== "") matched.push(m)
                    else candidates.push(m)
                }
            }
            stateConfig.value = JSON.stringify(state)
            DebugLogger.logInfo("MailWatch", "run: accounts=" + ids.length + " rows=" + allRows.length + " first runs=" + firstRuns
                                + " matched=" + matched.length + " unmatched new=" + candidates.length)
            _notifyMatched(matched)
            if (notifier && notifier.ratingOn) {
                _rate(candidates, allRows)
                return
            }
        } catch (e) {
            DebugLogger.logError("MailWatch", "run failed: " + e)
        }
        _finish()
    }

    function _notifyMatched(list) {
        if (!notifier || list.length === 0) return
        notifier.notifyGroup("mail", list, function(m) {
            return { id: m.id, summary: m.from || m.address, body: m.subject,
                     genericSummary: qsTr("New mail"), genericBody: qsTr("A new mail matches your rules.") }
        }, function(n) {
            return { summary: qsTr("New mail"), body: qsTr("%n more new mail(s) match your rules.", "", n) }
        }, "assistant")
    }

    // --- Level 3: rating by the model ---

    property var _rateToken: null
    property var _rateSettle: null

    Timer {
        id: rateTimeout
        interval: 60000
        onTriggered: if (watcher._rateSettle) watcher._rateSettle(null, "timeout")
    }

    function _rate(candidates, allRows) {
        var today = MailWatch.isoDay(new Date())
        var st = MailWatch.normalizeRateState(rateStateConfig.value, today)
        MailWatch.enqueueForRating(st, candidates.map(function(m) { return m.id }))
        var limit = parseInt(rateLimitConfig.value, 10) || MailWatch.RATE_LIMIT_DEFAULT
        var batch = MailWatch.pickRatingBatch(st, allRows, limit, Date.now())
        var aliasId = String(rateAliasConfig.value || "")
        var model = String(rateModelConfig.value || "")
        if (batch.length === 0 || !LLMApi.getProviderAlias(aliasId)) {
            if (batch.length > 0) DebugLogger.logInfo("MailWatch", "rating skipped: the chosen provider is not configured")
            rateStateConfig.value = JSON.stringify(st)
            DebugLogger.logInfo("MailWatch", "rating: nothing to send (waiting " + st.queue.length + ", rated today " + st.count
                                + "/" + limit + ")")
            _finish()
            return
        }
        var importance = String(rateImportantConfig.value || "").trim() || defaultImportance()
        var req = MailWatch.buildRatingRequest(batch, importance)
        MailWatch.noteRatingSent(st, batch)
        rateStateConfig.value = JSON.stringify(st)   // counted before the answer: the data is sent now
        var started = Date.now()
        DebugLogger.logInfo("MailWatch", "rating: sending " + batch.length + " mail(s) (ids " + batch.map(function(m) { return m.id }).join(",")
                            + "), rated today " + st.count + "/" + limit)
        var settled = false
        var settle = function(text, reason) {
            if (settled) return
            settled = true
            rateTimeout.stop()
            watcher._rateSettle = null
            if (reason !== "ok" && watcher._rateToken) LLMApi.cancelGeneration(watcher._rateToken)
            watcher._rateToken = null
            var s2 = MailWatch.normalizeRateState(st, MailWatch.isoDay(new Date()))
            var result = reason === "ok" ? MailWatch.parseRatingAnswer(text, batch.length) : null
            if (result === null) {
                var first = MailWatch.noteRatingFailed(s2, batch, Date.now(), MailWatch.isoDay(new Date()))
                if (first) DebugLogger.logError("MailWatch", "rating failed (" + (reason === "ok" ? "unusable answer" : reason)
                                                + "); backing off, each mail is retried once")
                rateStateConfig.value = JSON.stringify(s2)
                _finish()
                return
            }
            MailWatch.noteRatingDone(s2, batch)
            rateStateConfig.value = JSON.stringify(s2)
            var important = []
            for (var i = 0; i < result.length; i++) {
                if (result[i].important) important.push({ mail: batch[result[i].n - 1], reason: result[i].reason })
            }
            DebugLogger.logInfo("MailWatch", "rating: " + result.length + " of " + batch.length + " answered, important "
                                + important.length + ", " + (Date.now() - started) + " ms")
            _notifyImportant(important)
            _finish()
        }
        _rateSettle = settle
        rateTimeout.interval = LLMApi.requestTimeoutMs(aliasId, 60000)   // longer for the on-device server. Claude Generated
        rateTimeout.restart()
        try {
            var token = LLMApi.newCancelToken()
            _rateToken = token
            // Same mechanism as ChatPage.requestSummary: not streamed, no assistant tools, web off
            LLMApi.withTemporaryWebToolOverride(aliasId, false, false, function() {
                LLMApi.generateContent(aliasId, model, req.prompt, [],
                    function(response) { settle(response, "ok") },
                    function(error) { settle(null, "error") },
                    null,
                    { systemPrompt: req.system, cancelToken: token })
            })
        } catch (e) {
            settle(null, "exception")
        }
    }

    // The notification text is built from sender and subject; the model's reason (cut to 80
    // characters, one line) is only appended as a second line.
    function _notifyImportant(list) {
        if (!notifier || list.length === 0) return
        notifier.notifyGroup("important", list, function(x) {
            var m = x.mail
            return { id: m.id, summary: m.from || m.address,
                     body: m.subject + (x.reason ? "\n" + qsTr("Model: %1").arg(x.reason) : ""),
                     genericSummary: qsTr("Important mail"), genericBody: qsTr("The model marked a new mail as important.") }
        }, function(n) {
            return { summary: qsTr("Important mail"), body: qsTr("%n more new mail(s) marked as important.", "", n) }
        }, "assistant")
    }

    function defaultImportance() {
        return qsTr("Mails from real people (not newsletters or advertising) that ask me something or need an answer or action from me, and mails about appointments, deadlines, bills or travel.")
    }
}
