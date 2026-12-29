// Copyright (C) 2025 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Reads the Sailfish OS mail store (Nemo.Email) for the assistant's mail tools: the accounts, the
// newest inbox messages of every account (read or unread), a text search, and one message's text. Read-only: nothing is
// marked as read, sent or deleted. Needs the Email, Accounts and Privileged sandbox permissions.
// Claude Generated.

import QtQuick 2.0
import Nemo.Email 0.1
import "../js/DebugLogger.js" as DebugLogger

Item {
    id: root

    property var _queue: []
    property var _current: null
    property bool _busy: false

    // [{ id, name, address }] of the mail accounts
    function accountList() {
        DebugLogger.logInfo("MailAccess", "accounts=" + accounts.numberOfAccounts)
        var out = []
        for (var i = 0; i < accounts.numberOfAccounts; i++) {
            var id = accounts.accountId(i)
            var helper = accountRepeater.itemAt(i)
            DebugLogger.logInfo("MailAccess", "account " + id + " " + accounts.displayName(i) + ": "
                                + (helper ? helper.diagnostics() : "helper not loaded"))
            out.push({ id: id, name: accounts.displayName(i), address: accounts.emailAddress(i) })
        }
        return out
    }

    // callback(messages, error) with messages = [{ id, from, address, subject, date (ms), preview, read, account }];
    // accountId < 0 means all accounts
    function list(accountId, limit, unreadOnly, callback) {
        _enqueue({ kind: "list", account: accountId, limit: limit, unreadOnly: unreadOnly, callback: callback })
    }

    function search(accountId, query, limit, callback) {
        _enqueue({ kind: "search", account: accountId, query: query, limit: limit, callback: callback })
    }

    // callback(message, error) with message = { id, from, to, subject, date (ms), body, accountId,
    // fromAddress, replyTo } (the last three for mail_draft replies, Dec 23, 2026)
    function read(messageId, callback) {
        _enqueue({ kind: "read", id: messageId, callback: callback })
    }

    function _enqueue(request) {
        DebugLogger.logInfo("MailAccess", "request " + request.kind + " account=" + request.account + " id=" + request.id)
        _queue.push(request)
        _next()
    }

    function _next() {
        if (_busy || _queue.length === 0) return
        _busy = true
        _current = _queue.shift()
        emptyRetries = 0
        if (_current.kind === "list") {
            collectTimer.interval = 400 // the models fill in asynchronously
        } else if (_current.kind === "search") {
            for (var i = 0; i < accountRepeater.count; i++) {
                var a = accountRepeater.itemAt(i)
                if (a && (_current.account < 0 || a.accountId === _current.account)) a.search(String(_current.query))
            }
            collectTimer.interval = 1800
        } else {
            message.messageId = _current.id
            attempts = 0
            collectTimer.interval = 500
        }
        collectTimer.restart()
        watchdog.restart()
    }

    property int attempts: 0
    property int emptyRetries: 0

    function _finish(result, error) {
        DebugLogger.logInfo("MailAccess", "finish " + (_current ? _current.kind : "?") + ": "
                            + (error ? "error " + error : (result && result.length !== undefined ? result.length + " rows" : "ok")))
        collectTimer.stop()
        watchdog.stop()
        var request = _current
        _current = null
        _busy = false
        if (request) request.callback(result, error)
        _next()
    }

    // Rows of every wanted account, merged newest first
    function _gather(accountId, limit, fetch) {
        var all = []
        for (var i = 0; i < accountRepeater.count; i++) {
            var a = accountRepeater.itemAt(i)
            if (!a || (accountId >= 0 && a.accountId !== accountId)) continue
            all = all.concat(fetch(a))
        }
        all.sort(function(x, y) { return y.date - x.date })
        return all.slice(0, limit)
    }

    // Names ("Name (#id)") of the wanted accounts whose inbox folder is not attached. Claude Generated
    function _accountsWithoutInbox(accountId) {
        var out = []
        for (var i = 0; i < accountRepeater.count; i++) {
            var a = accountRepeater.itemAt(i)
            if (!a || (accountId >= 0 && a.accountId !== accountId)) continue
            if (!a.inboxAttached) out.push(a.accountName + " (#" + a.accountId + ")")
        }
        return out
    }

    function _stripHtml(html) {
        return String(html).replace(/<(style|script)[\s\S]*?<\/\1>/gi, " ").replace(/<br\s*\/?>/gi, "\n")
                           .replace(/<\/(p|div|tr|li|h[1-6])>/gi, "\n").replace(/<[^>]*>/g, " ")
                           .replace(/&nbsp;/g, " ").replace(/&amp;/g, "&").replace(/&lt;/g, "<").replace(/&gt;/g, ">")
                           .replace(/[ \t]+/g, " ").replace(/\n\s*\n+/g, "\n\n").trim()
    }

    function _collect() {
        if (!_busy) return
        try {
            _collectUnsafe()
        } catch (e) {
            // never leave the agent loop waiting for an answer that cannot come
            _finish(null, "Mail access failed: " + e)
        }
    }

    function _collectUnsafe() {
        if (_current.kind === "list") {
            var found = _gather(_current.account, _current.limit, function(a) {
                return a.inboxRows(30, _current.unreadOnly === true)
            })
            // The per-account models load asynchronously: an empty first answer is retried briefly
            if (found.length === 0 && emptyRetries < 4) { emptyRetries++; collectTimer.interval = 600; collectTimer.restart(); return }
            // Nothing found and an account's inbox folder is missing: say so instead of "No mails"
            // (there is no search fallback any more). Claude Generated
            if (found.length === 0) {
                var missing = _accountsWithoutInbox(_current.account)
                if (missing.length > 0) {
                    DebugLogger.logNormal("MailAccess", "list: inbox not found for " + missing.join(", "))
                    _finish(null, "Inbox not found for mail account " + missing.join(", ")
                                  + " (the mail store has no inbox folder for it yet). Try again later or use mail_search.")
                    return
                }
            }
            _finish(found, null)
        } else if (_current.kind === "search") {
            var hits = _gather(_current.account, _current.limit, function(a) { return a.searchRows(30) })
            if (hits.length === 0 && emptyRetries < 3) { emptyRetries++; collectTimer.interval = 800; collectTimer.restart(); return }
            _finish(hits, null)
        } else {
            var text = message.body && message.body.length ? message.body : _stripHtml(message.htmlBody || "")
            if (text.length === 0 && attempts === 0) {
                // headers only: ask the mail service for the body and wait for it
                attempts = 1
                message.downloadMessage()
                collectTimer.interval = 8000
                collectTimer.restart()
                return
            }
            if (text.length === 0 && message.subject.length === 0) {
                _finish(null, "No message with this id.")
            } else {
                _finish({ id: message.messageId, from: message.from, to: message.to, subject: message.subject,
                          date: message.date ? message.date.getTime() : 0, body: text,
                          // Claude Generated (Dec 23, 2026): mail_draft prefills a reply from these
                          accountId: message.accountId, fromAddress: message.fromAddress || "",
                          replyTo: message.replyTo || "" }, null)
            }
        }
    }

    EmailAccountListModel { id: accounts }

    // One helper per mail account (inbox + search model)
    Repeater {
        id: accountRepeater
        model: accounts.numberOfAccounts
        delegate: AccountMail {
            accountId: accounts.accountId(index)
            accountName: accounts.displayName(index)
            accountAddress: accounts.emailAddress(index)
        }
    }

    EmailMessage {
        id: message
        onMessageDownloaded: { collectTimer.interval = 150; collectTimer.restart() }
        onMessageDownloadFailed: { collectTimer.interval = 50; collectTimer.restart() }
    }

    Timer {
        id: collectTimer
        interval: 700
        onTriggered: root._collect()
    }

    // Hard limit for one request, so a stuck mail service cannot block the chat
    Timer {
        id: watchdog
        interval: 20000
        onTriggered: root._finish(null, "The mail service did not answer in time.")
    }
}
