// Copyright (C) 2024 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// ChatPageRegistry.qml: "keep generating" (decision of Dec 21, 2026, option 2). Leaving a chat
// while the model answers must not abort the answer. Claude Generated.
//
// A page pushed by URL is destroyed by Silica on pop, and with it the running request. So every
// ChatPage is made here as an object (openChat) with `holder` as its parent and pushed as an
// object: Silica's PageStack then only reparents it back to its owner (`holder`) on pop and never
// destroys it (Sailfish.Silica PageStack.qml, container.cleanup: "container is not the owner of
// the page - re-parent back to original owner"). This component owns the lifecycle instead:
//   - pages lists every ChatPage made by openChat (the registry). The conversation of a page is
//     its currentConversationId, so a new chat (id 0, created lazily on first send) is found
//     under its id as soon as it has one.
//   - openChat with an id whose page is alive reuses that page (pushes it again or pops back to
//     it) instead of making a second one, so one conversation never runs two answers at once.
//     An idle page that already left the stack is destroyed and replaced by a fresh one.
//   - sweep() destroys every page that is neither on the page stack nor generating. It runs
//     deferred (sweepTimer, never inside the page's own handler) after every stack change, every
//     start/end of an answer and every page deactivation, and waits while the stack is busy
//     (in a transition).
// Closing the app ends a running answer; what was written so far is stored (PartialSaver.qml).
import QtQuick 2.0
import "../js/DebugLogger.js" as DebugLogger

Item {
    id: registry
    visible: false   // also the parent of pages off the stack: never drawn over the UI

    // The application's page stack (Silica PageStack: push, pop, replaceAbove, find, busy,
    // currentPage, depth)
    property var stack: null
    // The ChatPage QML file
    property url pageUrl
    // Every live page (do not assign from outside)
    property var pages: []
    // Bumped when a page starts/ends an answer or leaves the registry; a binding that shows the
    // state per conversation (chat list busy indicator) reads it so it re-evaluates.
    property int revision: 0
    property var _component: null

    function onStack(p) {
        if (!stack || !p) return false
        return stack.find(function(candidate) { return candidate === p }) !== null
    }

    // The live page of a conversation, or null
    function livePage(conversationId) {
        if (!(conversationId > 0)) return null
        for (var i = 0; i < pages.length; i++) {
            var p = pages[i]
            if (p && p.currentConversationId === conversationId) return p
        }
        return null
    }

    // Is an answer running in this conversation? Reads revision, so a binding follows it.
    function isGenerating(conversationId) {
        if (revision < 0) return false
        var p = livePage(conversationId)
        return !!p && p.isGenerating === true
    }

    // props: the ChatPage properties, applied before its Component.onCompleted (as the old
    // pageStack.push(url, props) did). options.replaceAbove: replace the pages above that page.
    // options.background (Claude Generated, scheduled background run, decision "A" of Dec 22,
    // 2026): the page is made but NOT pushed; it lives off the stack while it generates and the
    // sweep destroys it when it is idle. With a live page of that conversation nothing is made
    // (null): a background run never touches a page the user may see or type in.
    // Returns the page (new or reused) or null.
    function openChat(props, options) {
        props = props || {}
        options = options || {}
        var cid = props.conversationId > 0 ? props.conversationId : 0
        var live = cid > 0 ? livePage(cid) : null
        if (options.background === true && live) {
            DebugLogger.logNormal("ChatPages", "Conversation " + cid + " has a live page: no background page made")
            return null
        }
        if (live && !live.isGenerating && !onStack(live)) {
            // Idle and already popped, only waiting for the sweep: a fresh page applies the new
            // properties (task overrides, assistant mode) cleanly.
            DebugLogger.logInfo("ChatPages", "Conversation " + cid + ": idle page off the stack replaced by a new one")
            _destroy(live)
            live = null
        }
        if (live) {
            DebugLogger.logNormal("ChatPages", "Conversation " + cid + " has a live page (generating "
                                  + live.isGenerating + "): showing it instead of a new one")
            // A task prompt for this conversation goes through the chat's normal task start,
            // which refuses (notice, prompt kept in the input) while an answer runs.
            if (props.autoSendText === true && props.initialPrompt && live.queueIncomingPrompt)
                live.queueIncomingPrompt(props.initialPrompt, props.initialDisplay || "", props.unattended === true)
            if (onStack(live)) {
                if (stack.currentPage !== live) stack.pop(live)
            } else if (options.replaceAbove) {
                stack.replaceAbove(options.replaceAbove, live)
            } else {
                stack.push(live)
            }
            return live
        }
        if (!_component) _component = Qt.createComponent(pageUrl)
        if (_component.status !== Component.Ready) {
            DebugLogger.logError("ChatPages", "ChatPage cannot be created: " + _component.errorString())
            return null
        }
        // Component.onCompleted (and a task's auto-send) runs inside createObject
        var page = _component.createObject(registry, props)
        if (!page) {
            DebugLogger.logError("ChatPages", "ChatPage creation returned null")
            return null
        }
        pages.push(page)
        revision++
        if (options.background === true) {
            DebugLogger.logInfo("ChatPages", "Background chat page created for conversation " + cid + " (not on the stack, generating "
                                + page.isGenerating + ", " + pages.length + " live)")
            scheduleSweep()
            return page
        }
        var pushed = options.replaceAbove ? stack.replaceAbove(options.replaceAbove, page) : stack.push(page)
        if (!pushed) DebugLogger.logError("ChatPages", "Push refused (page stack busy?): the page is swept unless it generates")
        DebugLogger.logInfo("ChatPages", "Chat page created for conversation " + cid + " (" + pages.length + " live)")
        scheduleSweep()
        return page
    }

    function _destroy(p) {
        pages = pages.filter(function(x) { return x && x !== p })
        revision++
        DebugLogger.logInfo("ChatPages", "Chat page destroyed (conversation " + p.currentConversationId + ", "
                            + pages.length + " live)")
        p.destroy()
    }

    // Called by ChatPage (through app.chatPageStateChanged) when isGenerating changes and when it
    // becomes inactive
    function pageStateChanged() {
        revision++
        scheduleSweep()
    }

    function scheduleSweep() { sweepTimer.restart() }

    function sweep() {
        if (stack && stack.busy) { sweepTimer.restart(); return 0 }
        var keep = []
        var gone = []
        for (var i = 0; i < pages.length; i++) {
            var p = pages[i]
            if (!p) continue
            if (p.isGenerating || onStack(p)) keep.push(p)
            else gone.push(p)
        }
        if (gone.length === 0 && keep.length === pages.length) return 0
        pages = keep
        revision++
        for (var j = 0; j < gone.length; j++) {
            DebugLogger.logInfo("ChatPages", "Chat page off the stack and idle: destroyed (conversation "
                                + gone[j].currentConversationId + ")")
            gone[j].destroy()
        }
        DebugLogger.logInfo("ChatPages", pages.length + " live chat page(s) after sweep")
        return gone.length
    }

    Timer {
        id: sweepTimer
        interval: 400
        onTriggered: registry.sweep()
    }

    Connections {
        target: registry.stack
        ignoreUnknownSignals: true
        onDepthChanged: registry.scheduleSweep()
        onBusyChanged: if (!registry.stack.busy) registry.scheduleSweep()
    }

    // Stop the answer of one conversation. Returns true when one was running.
    function cancel(conversationId) {
        var p = livePage(conversationId)
        if (!p || !p.isGenerating) return false
        DebugLogger.logNormal("ChatPages", "Cancelling the answer of conversation " + conversationId)
        p.stopGeneration()
        scheduleSweep()
        return true
    }

    // Every running answer, also of pages on the stack. Returns the number stopped.
    function stopAll() {
        var n = 0
        var list = pages.slice()
        for (var i = 0; i < list.length; i++) {
            if (list[i] && list[i].isGenerating) { list[i].stopGeneration(); n++ }
        }
        DebugLogger.logNormal("ChatPages", "Stop all: " + n + " answer(s) stopped")
        scheduleSweep()
        return n
    }
}
