// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Claude Generated (Dec 30, 2026): branch, regenerate, variants and answers stored while they are
// written (docs/CHAT_MODEL.md). The functions and the PartialSaver block are cut out of the REAL
// ChatPage.qml and run with a real ListModel, the real components/PartialSaver.qml and the real
// SimpleDatabase.qml (own XDG_DATA_HOME); only the request itself (generateWithPreparation) is a
// stand-in that the test answers. The menus, the switcher and the lines in the bubble need Silica:
// device only. Also js/VariantView.js (variants looked at in older answers).
import QtQuick
import QtQuick.LocalStorage
import "../../qml/components"
import "../../qml/js/LLMApi.js" as L
import "../../qml/js/VariantView.js" as VariantView

Item {
    id: root
    property int fails: 0
    property var steps: []
    property var opened: null
    property var notices: []
    function check(name, cond, info) {
        if (!cond) fails++
        console.log((cond ? "PASS " : "FAIL ") + name + (info !== undefined ? "  [" + info + "]" : ""))
    }
    function next() {
        if (steps.length === 0) { console.log("RESULT: " + fails + " failures"); Qt.exit(fails === 0 ? 0 : 1); return }
        steps.shift()()
    }
    Timer { id: later; property var go: null; onTriggered: { var f = go; go = null; f() } }
    function after(ms, f) { later.go = f; later.interval = ms; later.start() }

    SimpleDatabase { id: db }
    Item {
        id: app
        property var database: db
        function isChatGenerating(id) { return false }
        function openChat(props) { root.opened = props; return null }
    }
    Item { id: notes; function show(text) { root.notices.push(text) } }

    function read(rel) {
        var x = new XMLHttpRequest()
        x.open("GET", Qt.resolvedUrl("../../qml/" + rel), false); x.send()
        return x.responseText || ""
    }
    property string src: read("pages/ChatPage.qml").replace(/Notices\./g, "notes.")
    // One member of the page: from its first line to the closing brace with the same indent
    function cut(head) {
        var at = src.indexOf("\n    " + head)
        if (at < 0) { check("ChatPage has " + head, false); return "" }
        return src.substring(at, src.indexOf("\n    }\n", at) + 7)
    }
    function line(head) {
        var at = src.indexOf("\n    " + head)
        if (at < 0) check("ChatPage has " + head, false)
        return src.substring(at, src.indexOf("\n", at + 1) + 1)
    }
    function makePage(cid) {
        var body = 'import QtQuick 2.0\nimport "../components"\nimport "../js/LLMApi.js" as LLMApi\nimport "../js/DebugLogger.js" as DebugLogger\nimport "../js/ThinkingText.js" as ThinkingText\nimport "../js/VariantView.js" as VariantView\n'
            + 'Item { id: page\n ListModel { id: chatModel }\n property alias rows: chatModel\n property alias saver: partialSaver\n'
            + ' property int currentConversationId: 0\n property string conversationName: "Trip"\n property bool isGenerating: false\n property bool assistantMode: false\n'
            + ' property string selectedAliasId: "al"\n property string selectedModel: "new-model"\n property var localOptions: ({ local: false })\n'
            + ' property var requests: []\n property bool contextRetryUsed: false\n property var activeCancelToken: null\n property bool hasOpenProposalCard: false\n property var proposalsByMessage: ({})\n property int proposalRevision: 0\n property var liveProposalIds: []\n'
            + ' Timer { id: thinkingCollapsed }\n Timer { id: localWatchdog; function feed(x) {} }\n Timer { id: imageRequestTimer }\n Item { id: generationStatus; function event(a, b) {} }\n Item { id: chatView }\n'
            + ' function displayConversationName(n) { return n }\n function messageForModel(t) { return t }\n function compactionEnabled() { return true }\n'
            + ' function generateWithPreparation(prompt, images) { requests.push({ prompt: prompt, images: images, history: buildApiHistory() }); isGenerating = true }\n'
            + line("property string streamingContent:") + line("property int streamingMessageIndex:") + line("property string streamingThinking:")
            + line("property bool thinkingLive:") + line("property int apiPromptIndex:") + line("property var forkOrigin:") + line("property int regenerateRow:")
            + line("property int regenerateOldId:") + line("property var viewedVariants:") + cut("readonly property int lastMessageRow:") + cut("PartialSaver {")
        var names = ["generationEvent", "appendStreamed", "appendThinking", "resetThinking", "buildApiHistory", "retryOnContextError", "storeProposal", "linkLiveProposals",
                     "reloadProposals", "proposalsFor", "finalizeStreamingMessage", "refreshRow", "beginAnswerRow", "dropAnswerRow", "addWholeAnswer", "isAnswerRow",
                     "deleteRow", "rowImages", "promptRowOf", "answerMessage", "regenerateAnswer", "branchFrom", "viewedAt", "switchVariant", "continueFromVariant", "loadChat", "saveMessage"]
        for (var i = 0; i < names.length; i++) body += cut("function " + names[i] + "(")
        var p = Qt.createQmlObject(body.replace(/pageStack\.previousPage/g, "false") + "\n property int taskId: 0\n property var chatFolderAccess: null\n}", root, Qt.resolvedUrl("../../qml/pages/Cut.qml"))
        p.loadChat(cid)
        return p
    }
    function shown(p) {
        var out = []
        for (var i = 0; i < p.rows.count; i++) out.push(p.rows.get(i).message)
        return out.join("|")
    }
    function stored(cid) { return db.loadMessages(cid).map(function(m) { return m.message }).join("|") }
    function count() { var n; LocalStorage.openDatabaseSync("SailorAI", "1.0", "", 1000000).readTransaction(function(tx) { n = tx.executeSql("SELECT COUNT(*) AS n FROM messages").rows.item(0).n }); return n }
    function chat() {
        var c = parseInt(db.createConversation("Trip"), 10)
        db.saveMessage(c, "user", "u1", null, null, ["/p.jpg"]); db.saveMessage(c, "bot", "b1", "al", "old-model")
        db.saveMessage(c, "user", "u2"); db.saveMessage(c, "bot", "b2", "al", "old-model")
        return c
    }
    function answer(p, text) { p.beginAnswerRow(); p.appendStreamed(text, "text"); p.finalizeStreamingMessage(); p.isGenerating = false }

    function testRegenerate() {
        var c = chat(), p = makePage(c), old = p.rows.get(3).id
        var card = db.createProposal("event", {}, c, old)
        p.reloadProposals()
        check("card under the old answer", p.proposalsFor(old, 3, 0).length === 1 && p.hasOpenProposalCard)
        p.rows.append({ role: "error", message: "failed", timestamp: 1 })
        check("last message: error bubbles do not count", p.lastMessageRow === 3)
        p.regenerateAnswer(3)
        var r = p.requests[0]
        check("regenerate the last: its question again, only what was before as history", r.prompt === "u2" && r.images.length === 0
              && r.history.map(function(h) { return h.message }).join("|") === "u1|b1", JSON.stringify(r))
        check("... no new row, the error bubble is gone, the old text stays until the answer begins", shown(p) === "u1|b1|u2|b2" && p.isAnswerRow(3))
        p.beginAnswerRow()
        check("... then the same bubble is empty", shown(p) === "u1|b1|u2|" && p.streamingMessageIndex === 3 && stored(c) === "u1|b1|u2|b2")
        p.appendStreamed("b2 ", "text"); p.appendStreamed("new", "text"); p.finalizeStreamingMessage(); p.isGenerating = false
        var row = p.rows.get(3)
        check("... and has a second variant", shown(p) === "u1|b1|u2|b2 new" && stored(c) === shown(p) && row.variant_count === 2 && row.variant_index === 2 && row.id !== old)
        check("... of the chat's model, the old one keeps its own", row.model_name === "new-model" && db.loadMessages(c, old)[0].model_name === "old-model")
        check("... the old answer's card is not shown, but still open", p.proposalsFor(row.id, 3, 0).length === 0 && !p.hasOpenProposalCard && db.loadProposals("open").length === 1)
        p.switchVariant(3, 1)
        check("switch: nothing after the last", p.rows.get(3).id === row.id)
        p.switchVariant(3, -1)
        check("switch back: text, model and card", shown(p) === "u1|b1|u2|b2" && stored(c) === shown(p) && p.rows.get(3).variant_index === 1
              && p.rows.get(3).model_name === "old-model" && p.proposalsFor(old, 3, 0).length === 1 && p.hasOpenProposalCard)
        db.setProposalStatus(card, "dismissed", "", ["pending"])

        p.regenerateAnswer(3); p.beginAnswerRow(); p.finalizeStreamingMessage(); p.isGenerating = false
        check("nothing came (Stop, error): the old answer is back", shown(p) === "u1|b1|u2|b2" && p.rows.get(3).id === old && p.rows.get(3).model_name === "old-model" && p.rows.get(3).variant_count === 2)
        p.regenerateAnswer(3); p.beginAnswerRow(); p.appendStreamed("half", "text"); p.finalizeStreamingMessage(); p.isGenerating = false
        check("stopped after some text: kept as a variant", stored(c) === "u1|b1|u2|half" && p.rows.get(3).variant_count === 3)
        p.regenerateAnswer(3); p.beginAnswerRow(); p.addWholeAnswer("in one piece", "hm"); p.isGenerating = false
        check("not streamed: a variant too", stored(c) === "u1|b1|u2|in one piece" && p.rows.get(3).variant_count === 4 && p.rows.get(3).thinking === "hm")

        // a request that was too long: compacted and sent again
        p.regenerateAnswer(3); p.beginAnswerRow(); p.appendStreamed("tool line", "log"); p.saver.write()
        check("written while it streams", db.loadMessages(c)[3].partial === 1 && db.loadMessages(c)[3].message === "tool line")
        check("resend: the attempt is taken back", p.retryOnContextError("maximum context length is 8192 tokens", "u2", []) && stored(c) === "u1|b1|u2|in one piece" && shown(p) === stored(c) && p.regenerateRow === 3)
        answer(p, "second try")
        check("... and the answer still goes into the same bubble", shown(p) === "u1|b1|u2|second try" && p.rows.count === 4 && p.rows.get(3).variant_count === 5)

        // --- an older answer
        var rows = count(), before = shown(p)
        p.regenerateAnswer(1)
        check("regenerate an older one: a branch up to its question", !!opened && opened.answerOnOpen === true && stored(opened.conversationId) === "u1" && opened.selectedModel === "new-model"
              && count() === rows && db.forkOrigin(opened.conversationId).id === c, JSON.stringify(opened))
        check("... this chat stays as it is", shown(p) === before && stored(c) === before && !p.isGenerating && notices.length === 1, notices)
        var q = makePage(opened.conversationId)
        q.answerMessage(q.lastMessageRow, -1)
        check("... there the question is asked again, with its photo", q.requests[0].prompt === "u1" && q.requests[0].history.length === 0 && q.requests[0].images.join() === "/p.jpg")
        answer(q, "b1 new")
        check("... the answer is in the branch only", stored(opened.conversationId) === "u1|b1 new" && stored(c) === before && shown(q) === "u1|b1 new")

        opened = null
        p.branchFrom(1, false)
        check("branch from an answer", opened.conversationName === "Trip (branch)" && opened.answerOnOpen === false && stored(opened.conversationId) === "u1|b1")
        p.conversationName = opened.conversationName; p.branchFrom(0, false)
        check("a branch of a branch keeps the name", opened.conversationName === "Trip (branch)" && stored(opened.conversationId) === "u1")
        p.assistantMode = true; opened = null; p.regenerateAnswer(1)
        check("assistant day: older answers are not regenerated", opened === null && !p.isGenerating)
        p.regenerateAnswer(3)
        check("... the last one is", p.isGenerating && p.regenerateRow === 3)
        p.isGenerating = false

        // --- rows that move while an answer is written
        p.regenerateAnswer(3); p.beginAnswerRow()
        p.deleteRow(0, p.rows.get(0).id)
        p.appendStreamed("moved", "text"); p.deleteRow(2, p.rows.get(2).id)
        check("delete an older message meanwhile; the answer itself cannot be deleted", p.streamingMessageIndex === 2 && shown(p) === "b1|u2|moved")
        p.finalizeStreamingMessage(); p.isGenerating = false
        check("... it ends in its bubble", shown(p) === "b1|u2|moved" && stored(c) === shown(p))
        next()
    }

    // js/VariantView.js alone
    function testViewRules() {
        var a = VariantView.withView({}, 5, { id: 7 }), b = VariantView.withView(a, 9, { id: 11 })
        check("view: kept per answer, in a new object", Object.keys(a).join() === "5" && Object.keys(b).sort().join() === "5,9" && VariantView.viewed(b, 5, false).id === 7)
        check("view: never at the end of the chat, not for rows without an id", VariantView.viewed(b, 5, true) === null && VariantView.viewed(b, 0, false) === null
              && VariantView.viewed(b, undefined, false) === null && VariantView.viewed(b, 6, false) === null)
        check("view: the active answer or nothing ends it", Object.keys(VariantView.withView(b, 5, { id: 5 })).join() === "9" && Object.keys(VariantView.withView(b, 9, null)).join() === "5")
        check("neighbour", VariantView.neighbour([5, 7, 9], 7, 1) === 9 && VariantView.neighbour([5, 7, 9], "7", -1) === 5 && VariantView.neighbour([5, 7, 9], 9, 1) === 0
              && VariantView.neighbour([5, 7, 9], 5, -1) === 0 && VariantView.neighbour([5, 7, 9], 6, 1) === 0 && VariantView.neighbour([], 5, 1) === 0)
        next()
    }

    // Variants of an answer the chat has gone on from: looked at, continued in a branch
    function testViewing() {
        var c = parseInt(db.createConversation("Trip"), 10)
        db.saveMessage(c, "user", "u1")
        var v1 = db.saveMessage(c, "bot", "one", "al", "m1"), at = db.positionOf(c, v1)
        var v2 = db.saveMessage(c, "bot", "two", "al", "m2", null, "", "thought", { position: at })
        var v3 = db.saveMessage(c, "bot", "three", "al", "m3", null, "", "", { position: at })
        db.setActiveVariant(c, v1)
        db.saveMessage(c, "user", "u2"); db.saveMessage(c, "bot", "b2")
        var card = db.createProposal("event", {}, c, v2)
        var p = makePage(c), all = "u1|one|u2|b2", rows = count()
        check("older answer: starts with the active variant, no view", p.viewedAt(1) === null && shown(p) === all && !p.hasOpenProposalCard)
        p.switchVariant(1, -1)
        check("... nothing before the first", p.viewedAt(1) === null)
        p.switchVariant(1, 1)
        var seen = p.viewedAt(1)
        check("... an arrow shows the next one with its own model, thinking and number", seen.id === v2 && seen.message === "two" && seen.model_name === "m2" && seen.thinking === "thought"
              && seen.variant_index === 2 && seen.variant_count === 3 && seen.timestamp > 0)
        check("... its cards are the ones of the bubble", p.proposalsFor(seen.id, 1, 0).length === 1 && p.proposalsFor(v1, 1, 0).length === 0 && p.hasOpenProposalCard)
        check("... the chat stays as it is: rows, database, what is sent to the model", shown(p) === all && p.rows.get(1).id === v1 && stored(c) === all
              && p.buildApiHistory().map(function(h) { return h.message }).join("|").indexOf("two") < 0)
        p.switchVariant(1, 1); p.switchVariant(1, 1)
        check("... to the last one and not further", p.viewedAt(1).id === v3 && !p.hasOpenProposalCard)
        p.isGenerating = true; p.switchVariant(1, -1); p.switchVariant(3, 1); p.isGenerating = false
        check("... also while an answer is written", p.viewedAt(1).id === v2 && p.viewedAt(3) === null)

        p.branchFrom(1, false)
        check("Branch from here takes the active variant, not the one looked at", stored(opened.conversationId) === "u1|one")
        opened = null
        p.continueFromVariant(3)
        check("continue: only for a variant that is looked at", opened === null)
        p.continueFromVariant(1)
        var f = opened.conversationId, m = db.loadMessages(f)
        check("continue: a branch that ends with it", opened.conversationName === "Trip (branch)" && opened.answerOnOpen === false && stored(f) === "u1|two" && m[1].id === v2
              && m[1].variant_count === 1 && m[1].position === at && db.variantsOf(f, v2).join() === String(v2))
        check("... the messages are shared, the origin is known", count() === rows && db.loadMessages(c)[0].id === m[0].id && db.forkOrigin(f).id === c && db.forkOrigin(f).messageId === v2)
        check("... the origin is unchanged", stored(c) === all && db.loadMessages(c)[1].id === v1 && db.variantsOf(c, v1).join() === [v1, v2, v3].join() && shown(p) === all)
        check("... the card is under it in the branch too", db.loadConversationProposals(f).length === 1)
        db.saveMessage(f, "user", "new")
        check("... writing on there stays there", stored(f) === "u1|two|new" && stored(c) === all)
        db.deleteConversation(f)
        check("branch deleted: the origin keeps everything", stored(c) === all && db.variantsOf(c, v1).length === 3 && db.loadMessages(c, v2)[0].message === "two"
              && count() === rows && db.loadConversationProposals(c).length === 1)

        check("database: the active variant works too, unknown or half written ones do not", stored(db.branchWithVariant(c, v1, "x")) === "u1|one" && db.branchWithVariant(c, 99999, "x") === 0)
        check("database: a plain branch still refuses a variant that is not active", db.forkConversation(c, v2, "x") === 0)
        db.updateMessage(v3, "three", "", 1)
        check("... also one that is still written", db.branchWithVariant(c, v3, "x") === 0)
        db.updateMessage(v3, "three", "", 0)
        db.saveCompactionSummary(c, "about one", v1)
        check("summary of the active variant is not taken along with another one", db.compactionState(db.branchWithVariant(c, v2, "x")).summary === "" && db.compactionState(db.branchWithVariant(c, v1, "x")).summary === "about one")
        db.saveCompactionSummary(c, "about u1", m[0].id)
        check("... one of the messages before it is", db.compactionState(db.branchWithVariant(c, v2, "x")).summary === "about u1")

        check("loading the chat again ends the view", !!p.viewedAt(1) && (p.loadChat(c), p.viewedAt(1) === null))
        p.switchVariant(1, 1)
        p.deleteRow(3, p.rows.get(3).id); p.deleteRow(2, p.rows.get(2).id)
        check("the answer is the last one again: active variant, view gone", p.viewedAt(1) === null && Object.keys(p.viewedVariants).length === 0 && stored(c) === "u1|one")
        p.switchVariant(1, 1)
        check("... and the arrows change the active one", stored(c) === "u1|two" && shown(p) === "u1|two" && p.viewedAt(1) === null)
        db.setProposalStatus(card, "dismissed", "", ["pending"])
        next()
    }

    // The way the bubble reads its row: model, or the variant looked at instead. A stand-in with the
    // property lines cut out of the delegate; the row must follow the ListModel and the view
    function testBubbleRow() {
        var c = parseInt(db.createConversation("t"), 10)
        db.saveMessage(c, "user", "q"); var v1 = db.saveMessage(c, "bot", "one"), at = db.positionOf(c, v1)
        db.saveMessage(c, "bot", "two", "", "", null, "", "", { position: at }); db.setActiveVariant(c, v1)
        db.saveMessage(c, "user", "q2")
        var from = src.indexOf("property var viewedVariant:"), lines = src.substring(from, src.indexOf("\n", src.indexOf("property string shownMessage:", from)))
        var p = makePage(c)
        var view = Qt.createQmlObject('import QtQuick 2.0\nimport "../js/VariantView.js" as VariantView\nItem { id: outer; property var page; Repeater { id: rep; model: outer.page ? outer.page.rows : null\n'
            + 'Item { ' + lines + ' } }\n function text(i) { return rep.itemAt(i).shownMessage } }', root, Qt.resolvedUrl("../../qml/pages/CutRow.qml"))
        view.page = p
        check("bubble: the active one", view.text(1) === "one" && view.text(0) === "q")
        p.rows.setProperty(1, "message", "one more")
        check("bubble: follows the text while it grows", view.text(1) === "one more")
        p.switchVariant(1, 1)
        check("bubble: the variant looked at", view.text(1) === "two" && view.text(2) === "q2")
        p.switchVariant(1, -1)
        check("bubble: back, and follows again", view.text(1) === "one more" && (p.rows.setProperty(1, "message", "x"), view.text(1) === "x"))
        view.destroy()
        next()
    }

    // Partial answers: rhythm, one row, cards
    function testSaving() {
        var c = parseInt(db.createConversation("t"), 10)
        db.saveMessage(c, "user", "q")
        var p = makePage(c), n0 = count()
        check("the interval of the app is 3 s", p.saver.interval === 3000)
        p.saver.interval = 300
        p.isGenerating = true
        p.beginAnswerRow()
        var pieces = 0, t0 = Date.now(), spent = 0, most = 0
        var stream = Qt.createQmlObject("import QtQuick 2.0; Timer { interval: 5; repeat: true }", root)
        stream.triggered.connect(function() {
            var t = Date.now()
            p.appendStreamed("piece " + pieces + " ", "text"); pieces++
            t = Date.now() - t; spent += t; most = Math.max(most, t)
            if (pieces === 20) p.storeProposal("event", { title: "early" }, function() {})
            if (Date.now() - t0 < 1700) return
            stream.stop()
            var w = p.saver.writes, max = Math.floor((Date.now() - t0) / 300)
            check("at most one write per interval, whatever the stream does", w >= 3 && w <= max, w + " writes, " + pieces + " pieces, limit " + max + "; appendStreamed " + spent + " ms in all, longest " + most + " ms")
            var m = db.loadMessages(c)
            check("one row, linked, being written", count() === n0 + 1 && m.length === 2 && m[1].partial === 1 && m[1].model_name === "new-model" && m[1].message.indexOf("piece 0 ") === 0)
            var card = db.loadConversationProposals(c)[0]
            check("a card made meanwhile belongs to it already", card.message_id === m[1].id && p.proposalsFor(m[1].id, 1, 0).length === 1, JSON.stringify(card))
            // The app ends here: another start of the app finds this
            var id = m[1].id, text = shown(p)
            p.finalizeStreamingMessage()
            m = db.loadMessages(c)
            check("the end completes the same row", count() === n0 + 1 && m[1].id === id && m[1].partial === 0 && "q|" + m[1].message === text)
            w = p.saver.writes
            after(400, function() {
                check("nothing is written after the end", p.saver.writes === w && !p.saver.active)
                next()
            })
        })
        stream.start()
    }

    function testRounds() {
        var c = parseInt(db.createConversation("t"), 10), n0 = count()
        db.saveMessage(c, "user", "q")
        var p = makePage(c)
        p.saver.interval = 250
        p.beginAnswerRow()
        p.appendThinking("  "); p.saver.write()
        check("nothing readable: no row", p.saver.writes === 0 && count() === n0 + 1)
        p.appendStreamed("🔧 To-dos: list\n", "log"); p.generationEvent("request")
        check("end of a round less than an interval ago: the timer stores it", p.saver.writes === 0)
        after(400, function() {
            check("... it did", p.saver.writes === 1)
            p.appendThinking("because"); p.saver.timer.stop()   // so that only the end of the round can store it
            after(300, function() {
                p.generationEvent("request")
                check("end of a round: stored at once", p.saver.writes === 2 && db.loadMessages(c)[1].thinking.indexOf("because") >= 0)
                // Everything written so far was taken back again (the text was a tool call)
                p.appendStreamed("", "retract", 1000); p.appendThinking("", "retract", 1000)
                p.finalizeStreamingMessage()
                check("an answer that ends empty leaves no row", count() === n0 + 1 && db.loadMessages(c).length === 1 && shown(p) === "q")

                p.beginAnswerRow(); p.appendStreamed("cut", "text"); p.saver.write()
                var again = makePage(c)
                check("app ended: shown as interrupted", again.rows.get(1).partial === 2 && shown(again) === "q|cut")
                again.regenerateAnswer(1); answer(again, "whole")
                check("... and can be regenerated", stored(c) === "q|whole" && again.rows.get(1).variant_count === 2 && again.rows.get(1).partial === 0)
                again.switchVariant(1, -1)
                check("... the interrupted one stays marked", again.rows.get(1).partial === 2)
                next()
            })
        })
    }

    Component.onCompleted: { steps = [testRegenerate, testViewRules, testViewing, testBubbleRow, testSaving, testRounds]; next() }
}
