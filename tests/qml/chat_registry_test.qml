// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Claude Generated: Headless test of components/ChatPageRegistry.qml (keep generating chats alive off the stack) with a fake page stack and FakePage.qml.
import QtQuick 2.0
import "../../qml/components" as C
Item {
    id: root
    property int created: 0
    property int destroyedCount: 0
    property int fails: 0
    property int checks: 0
    function check(cond, msg) { checks++; if (!cond) { fails++; console.log("FAIL: " + msg) } else console.log("ok: " + msg) }

    // Minimal page stack with Silica's object semantics: popped object pages go back to their owner
    Item {
        id: stack
        property var arr: []
        property bool busy: false
        property int depth: arr.length
        property var currentPage: arr.length ? arr[arr.length - 1] : null
        property int pops: 0
        function _set(a) { arr = a }
        function push(p) { if (busy) return null; var a = arr.slice(); a.push(p); p.parent = stack; _set(a); return p }
        function pop(target) {
            pops++
            var a = arr.slice()
            if (target) { while (a.length && a[a.length-1] !== target) { var x = a.pop(); if (x !== hostPage) x.parent = reg } }
            else { var y = a.pop(); y.parent = reg }
            _set(a)
        }
        function replaceAbove(target, p) { var a = arr.slice(); while (a.length && a[a.length-1] !== target) { var x = a.pop(); x.parent = reg } a.push(p); p.parent = stack; _set(a); return p }
        function find(fn) { for (var i = arr.length - 1; i >= 0; i--) if (fn(arr[i])) return arr[i]; return null }
    }
    Item { id: hostPage }
    Item { id: otherPage }

    C.ChatPageRegistry { id: reg; stack: stack; pageUrl: Qt.resolvedUrl("FakePage.qml") }

    property bool bound: reg.revision >= 0 && reg.isGenerating(5)

    Component.onCompleted: {
        stack.push(hostPage)
        // 1 new chat, leave idle -> destroyed
        var p1 = reg.openChat({ conversationId: 0 })
        check(p1 && stack.currentPage === p1 && reg.pages.length === 1, "new chat created and pushed")
        stack.pop()
        check(reg.sweep() === 1 && reg.pages.length === 0, "idle page off the stack destroyed by sweep")
        // 2 generating new chat gets id lazily, survives pop
        var p2 = reg.openChat({ conversationId: 0, autoGen: true })
        check(p2.isGenerating, "auto-send started inside createObject")
        p2.currentConversationId = 5
        stack.pop()
        reg.sweep()
        check(reg.pages.length === 1 && reg.livePage(5) === p2, "generating page kept off the stack, found by lazy id")
        check(root.bound === true, "binding isGenerating(5) true")
        // 3 reopen reuses
        var again = reg.openChat({ conversationId: 5, conversationName: "x" })
        check(again === p2 && stack.currentPage === p2 && reg.pages.length === 1, "reopen pushes the live page, no second page")
        // 4 incoming task prompt on live page
        reg.openChat({ conversationId: 5, autoSendText: true, initialPrompt: "do it", unattended: true })
        check(p2.queued === "do it" && p2.queuedUnattended === true, "task prompt handed to the live page")
        check(stack.arr.length === 2, "no double push when already in front")
        // 5 live page under another page: pop back to it
        stack.push(otherPage)
        var popsBefore = stack.pops
        reg.openChat({ conversationId: 5 })
        check(stack.pops === popsBefore + 1 && stack.currentPage === p2, "live page below another page: popped back to it")
        // 6 leave, finish -> destroyed
        stack.pop()
        p2.isGenerating = false
        check(root.bound === false, "binding follows the end of the answer")
        check(reg.sweep() === 1 && reg.pages.length === 0, "finished off-stack page destroyed")
        // 7 idle popped page replaced by a fresh one
        var p7 = reg.openChat({ conversationId: 7 })
        stack.pop()
        var p7b = reg.openChat({ conversationId: 7 })
        check(p7b !== p7 && reg.pages.length === 1 && stack.currentPage === p7b, "idle popped page replaced by a new one")
        stack.pop(); reg.sweep()
        // 8 cancel
        var p8 = reg.openChat({ conversationId: 8, autoGen: true })
        stack.pop()
        check(reg.cancel(8) === true && p8.stops === 1 && !p8.isGenerating, "cancel stops the off-stack answer")
        check(reg.cancel(8) === false, "cancel on an idle conversation is a no-op")
        reg.sweep()
        check(reg.livePage(8) === null, "cancelled off-stack page destroyed")
        // 9 stopAll: one on stack, one off
        var pa = reg.openChat({ conversationId: 9, autoGen: true })
        stack.pop()
        var pb = reg.openChat({ conversationId: 10, autoGen: true })
        check(reg.stopAll() === 2 && !pa.isGenerating && !pb.isGenerating, "stopAll stops both")
        reg.sweep()
        check(reg.pages.length === 1 && reg.pages[0] === pb, "after stopAll only the on-stack page stays")
        // background option (Claude Generated): made, not pushed, kept while generating, swept when idle
        var depthBefore = stack.arr.length
        var bg = reg.openChat({ conversationId: 21, autoGen: true }, { background: true })
        check(bg && stack.arr.length === depthBefore && !reg.onStack(bg) && reg.livePage(21) === bg, "background page made but not pushed")
        check(reg.sweep() === 0 && reg.livePage(21) === bg, "generating background page kept by the sweep")
        check(reg.openChat({ conversationId: 21, autoGen: true }, { background: true }) === null && stack.arr.length === depthBefore,
              "background open refused while the conversation has a live page")
        bg.isGenerating = false
        check(reg.sweep() === 1 && reg.livePage(21) === null, "idle background page destroyed")
        var bgIdle = reg.openChat({ conversationId: 0 }, { background: true })
        check(bgIdle && reg.sweep() === 1, "background page that never generated is destroyed")
        // 10 busy stack defers
        stack.pop()
        stack.busy = true
        check(reg.sweep() === 0 && reg.pages.length === 1, "no destruction while the stack is busy")
        stack.busy = false
        // the Connections (onBusyChanged) + timer must sweep now
        endTimer.start()
    }
    Timer {
        id: endTimer
        interval: 800
        onTriggered: {
            check(reg.pages.length === 0, "timer sweep after busy ended")
            // replaceAbove option
            var cam = otherPage
            stack.push(cam)
            var pr = reg.openChat({ conversationId: 0 }, { replaceAbove: hostPage })
            check(stack.arr.length === 2 && stack.arr[1] === pr, "replaceAbove replaces the pages above the host")
            check(root.created - root.destroyedCount === reg.pages.length, "no leak: created " + root.created + ", destroyed " + root.destroyedCount + ", live " + reg.pages.length)
            console.log((root.checks - root.fails) + "/" + root.checks + " passed")
            console.log("RESULT: " + root.fails + " failures")
            Qt.quit()
        }
    }
}
