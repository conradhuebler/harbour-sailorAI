// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// System notifications of the app (docs/ASSISTANT.md "Notifications"): one small wrapper around
// Nemo.Notifications with the per-kind switches, quiet hours, the "show details" switch,
// grouping (at most MailWatch.MAX_PER_RUN per kind and run, then one "N more"), one
// notification object per slot (a repeated slot replaces its notification instead of stacking)
// and the persisted "notified once per day" keys. Loaded by harbour-sailorAI.qml through a
// Loader, so a missing module only disables notifications. Everything is off by default.
// The log gets kinds, slots and counts only, never a notification text. Claude Generated.

import QtQuick 2.0
import Nemo.Notifications 1.0
import Nemo.Configuration 1.0
import "../js/MailWatch.js" as MailWatch
import "../js/DebugLogger.js" as DebugLogger

Item {
    id: service

    // --- Settings (keys and defaults: docs/ASSISTANT.md "Notifications") ---
    ConfigurationValue { id: dueConfig; key: "/SailorAI/notify_due_enabled"; defaultValue: false }
    ConfigurationValue { id: runConfig; key: "/SailorAI/notify_run_enabled"; defaultValue: false }
    ConfigurationValue { id: todoConfig; key: "/SailorAI/notify_todo_enabled"; defaultValue: false }
    ConfigurationValue { id: answerConfig; key: "/SailorAI/notify_answer_enabled"; defaultValue: false }
    ConfigurationValue { id: mailConfig; key: "/SailorAI/mailwatch_enabled"; defaultValue: false }
    ConfigurationValue { id: rateConfig; key: "/SailorAI/mailwatch_rate_enabled"; defaultValue: false }
    ConfigurationValue { id: rateAliasConfig; key: "/SailorAI/mailwatch_rate_alias"; defaultValue: "" }
    ConfigurationValue { id: rateModelConfig; key: "/SailorAI/mailwatch_rate_model"; defaultValue: "" }
    ConfigurationValue { id: wakeConfig; key: "/SailorAI/notify_wake_enabled"; defaultValue: false }
    ConfigurationValue { id: wakeMinutesConfig; key: "/SailorAI/notify_wake_minutes"; defaultValue: 15 }
    ConfigurationValue { id: quietConfig; key: "/SailorAI/notify_quiet_enabled"; defaultValue: false }
    ConfigurationValue { id: quietStartConfig; key: "/SailorAI/notify_quiet_start"; defaultValue: "22:00" }
    ConfigurationValue { id: quietEndConfig; key: "/SailorAI/notify_quiet_end"; defaultValue: "07:00" }
    ConfigurationValue { id: detailsConfig; key: "/SailorAI/notify_show_details"; defaultValue: true }
    // { "<key>": "YYYY-MM-DD" }: what was notified today (to-do ids, due tasks), so the two check
    // triggers (foreground timer and background wake) never notify the same thing twice
    ConfigurationValue { id: sentKeysConfig; key: "/SailorAI/notify_sent_keys"; defaultValue: "{}" }

    function _on(v) { return v === true || v === "true" }

    readonly property bool mailWatchOn: _on(mailConfig.value)
    readonly property bool ratingOn: mailWatchOn && _on(rateConfig.value)
                                     && String(rateAliasConfig.value || "") !== "" && String(rateModelConfig.value || "") !== ""
    readonly property bool anyOn: _on(dueConfig.value) || _on(runConfig.value) || _on(todoConfig.value)
                                  || _on(answerConfig.value) || mailWatchOn
    readonly property bool wakeWanted: anyOn && _on(wakeConfig.value)
    // The "To-dos" switch (overdue items and reminders at a due time); the app re-arms its
    // reminder timer when it changes. Claude Generated
    readonly property bool todoOn: _on(todoConfig.value)
    readonly property int checkMinutes: {
        var m = parseInt(wakeMinutesConfig.value, 10)
        return (m === 5 || m === 15 || m === 30 || m === 60) ? m : 15
    }

    // "due" | "run" | "todo" | "answer" | "mail" | "important" | "test"
    function kindOn(kind) {
        if (kind === "due") return _on(dueConfig.value)
        if (kind === "run") return _on(runConfig.value)
        if (kind === "todo") return _on(todoConfig.value)
        if (kind === "answer") return _on(answerConfig.value)
        if (kind === "mail") return mailWatchOn
        if (kind === "important") return ratingOn
        return kind === "test"
    }

    function showDetails() { return _on(detailsConfig.value) }

    function quietNow() {
        return _on(quietConfig.value)
               && MailWatch.inQuietHours(MailWatch.hhmm(new Date()), quietStartConfig.value, quietEndConfig.value)
    }

    // --- Once per day ---
    // True (and recorded) when `key` was not claimed today. Persisted at once.
    function claimOnce(key) {
        var today = MailWatch.isoDay(new Date())
        var store = MailWatch.pruneKeys(MailWatch.parseJson(sentKeysConfig.value, {}), today)
        var fresh = MailWatch.claimKey(store, key, today)
        if (fresh) sentKeysConfig.value = JSON.stringify(store)
        return fresh
    }

    // --- Notification objects, one per slot ---
    property var _slots: ({})
    property var _slotOrder: []
    readonly property int _maxSlots: 40

    Component {
        id: notificationComponent
        Notification {
            appName: "SailorAI"
            appIcon: "harbour-sailorAI"
        }
    }

    // Tap on a notification: the app's D-Bus adaptor (harbour-sailorAI.qml, openPage) raises
    // the window and shows `page`: a tab ("assistant", "todos", "chats"), the Tasks page
    // ("tasks") or just the window ("current").
    function _actions(page) {
        var target = {
            "service": "harbour.harbour-sailorAI",
            "path": "/harbour/harbour_sailorAI",
            "iface": "harbour.harbour_sailorAI",
            "method": "openPage",
            "arguments": [ page ]
        }
        var def = { "name": "default", "displayName": qsTr("Open") }
        var appAction = { "name": "app", "displayName": qsTr("Open") }
        for (var k in target) { def[k] = target[k]; appAction[k] = target[k] }
        return [ def, appAction ]
    }

    function _slot(slot) {
        var n = _slots[slot]
        if (n) return n
        n = notificationComponent.createObject(service)
        if (!n) return null
        _slots[slot] = n
        _slotOrder.push(slot)
        while (_slotOrder.length > _maxSlots) {
            // Forget the oldest object; its notification stays in the Events view
            var old = _slotOrder.shift()
            if (_slots[old]) { _slots[old].destroy(); delete _slots[old] }
        }
        return n
    }

    // options: { slot (default: kind), page (default "current"), genericSummary, genericBody }.
    // Without "show details" the generic texts are used (they must not name senders, subjects,
    // tasks or to-dos). In quiet hours the notification goes to the Events view without a pop-up.
    // Returns true when published.
    function notify(kind, summary, body, options) {
        var o = options || {}
        if (!kindOn(kind)) return false
        var details = showDetails() || kind === "test"
        var s = details ? summary : (o.genericSummary || qsTr("SailorAI"))
        var b = details ? body : (o.genericBody || "")
        var slot = o.slot || kind
        var quiet = quietNow()
        try {
            var n = _slot(slot)
            if (!n) return false
            n.summary = s
            n.body = b
            n.previewSummary = quiet ? "" : s
            n.previewBody = quiet ? "" : b
            n.urgency = quiet ? Notification.Low : Notification.Normal
            n.timestamp = new Date()
            n.remoteActions = _actions(o.page || "current")
            n.publish()
            DebugLogger.logInfo("Notify", "published kind=" + kind + " slot=" + slot + (quiet ? " (quiet hours)" : "")
                                + (details ? "" : " (generic text)"))
            return true
        } catch (e) {
            DebugLogger.logError("Notify", "publish failed for kind=" + kind + ": " + e)
            return false
        }
    }

    // items: anything; describe(item) -> { id, summary, body, genericSummary, genericBody };
    // moreText(n) -> { summary, body } for the "N more" notification (no details in it).
    // At most MailWatch.MAX_PER_RUN single notifications, then one replacing "N more".
    function notifyGroup(kind, items, describe, moreText, page) {
        if (!kindOn(kind) || !items || items.length === 0) return 0
        var plan = MailWatch.planGroup(items, MailWatch.MAX_PER_RUN)
        var count = 0
        for (var i = 0; i < plan.shown.length; i++) {
            var d = describe(plan.shown[i])
            if (notify(kind, d.summary, d.body, { slot: kind + ":" + d.id, page: page,
                                                   genericSummary: d.genericSummary, genericBody: d.genericBody })) count++
        }
        if (plan.more > 0) {
            var m = moreText(plan.more)
            if (notify(kind, m.summary, m.body, { slot: kind + ":more", page: page,
                                                   genericSummary: m.summary, genericBody: m.body })) count++
        }
        DebugLogger.logInfo("Notify", "group kind=" + kind + " items=" + items.length + " shown=" + plan.shown.length
                            + " more=" + plan.more)
        return count
    }

    // Close the notifications of these kinds (the app came to the front: they are obsolete)
    function closeKinds(kinds) {
        var closed = 0
        for (var slot in _slots) {
            if (!_slots.hasOwnProperty(slot)) continue
            var kind = slot.split(":")[0]
            if (kinds.indexOf(kind) === -1) continue
            try { _slots[slot].close(); closed++ } catch (e) { }
        }
        if (closed > 0) DebugLogger.logInfo("Notify", "closed " + closed + " notification(s) of " + kinds.join(","))
    }
}
