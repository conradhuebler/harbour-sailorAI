// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Claude Generated (Dec 29, 2026): the model's thinking. The <think> splitter with every cut, the
// thinking fields and tags through the real ApiAbstraction against mock_stream_server.py, the column
// messages.thinking on the real SimpleDatabase.qml (needs its own XDG_DATA_HOME), what goes back to
// the model (never the thinking), limit, word count, status line and export. In the mock every
// thinking text holds the word SECRET, so a leak into an answer or a request is found by that word.
// The bubble, the dialog and the switch need Silica: device only.
import QtQuick
import QtQuick.LocalStorage
import "../../qml/components"
import "../../qml/js/LLMApi.js" as L
import "../../qml/js/ThinkingText.js" as T
import "../../qml/js/GenerationStatus.js" as Status
import "../../qml/js/ExportFunctions.js" as Export

Item {
    id: root
    property int fails: 0
    property int port: { var a = Qt.application.arguments; var i = a.indexOf("--port"); return i >= 0 ? parseInt(a[i + 1]) : 18767 }
    property string base: "http://127.0.0.1:" + port
    property var steps: []

    function check(name, cond, info) {
        if (!cond) fails++
        console.log((cond ? "PASS " : "FAIL ") + name + (info !== undefined ? "  [" + info + "]" : ""))
    }
    function next() {
        if (steps.length === 0) { console.log("RESULT: " + fails + " failures"); Qt.exit(fails === 0 ? 0 : 1); return }
        steps.shift()()
    }
    function http(method, path, cb) {
        var x = new XMLHttpRequest()
        x.onreadystatechange = function() { if (x.readyState === XMLHttpRequest.DONE) cb(x.responseText ? JSON.parse(x.responseText) : null) }
        x.open(method, base + path); x.send("")
    }
    Timer { interval: 60000; running: true; onTriggered: { console.log("FAIL overall timeout"); Qt.exit(1) } }
    Component { id: dbC; SimpleDatabase {} }

    // --- the splitter ------------------------------------------------------------------------------
    function split(pieces) {
        var sp = L._newThinkSplitter(), text = "", thinking = ""
        for (var i = 0; i <= pieces.length; i++) {
            var p = L._thinkSplit(sp, i < pieces.length ? pieces[i] : "", i === pieces.length)
            text += p.text; thinking += p.thinking
        }
        return text + "|" + thinking
    }
    function testSplitter() {
        var cases = [   // name, input, "answer|thinking"
            ["no tags", "Just a < b and <b>x</b>.", "Just a < b and <b>x</b>.|"],
            ["at the start", "<think>\nI see\n</think>\n\nYes, 1 < 2", "Yes, 1 < 2|I see\n"],
            ["<thinking>", "<thinking>hm</thinking>ok", "ok|hm"],
            ["text before the tag stays", "Well. <think>hm</think> Yes", "Well.  Yes|hm"],
            ["not closed", "<think>never </thi ended <", "|never </thi ended <"],
            ["not closed, after text", "Start\n<think>rest", "Start\n|rest"],
            ["empty (thinking off)", "<think>\n\n</think>\n\nHi", "Hi|"],
            ["two spans", "<think>a</think>b<think>c</think>d", "bd|a\n\nc"],
            ["a tag begins after a <", "<<think>x</think>y", "<y|x"],
            ["the other closing tag does not close", "<think>a</thinking>b</think>c", "c|a</thinking>b"],
            ["unfinished tag at the end is text", "Look: <thin", "Look: <thin|"],
            ["inline code", "The tag `<think>` opens it", "The tag `<think>` opens it|"],
            ["code block", "```\n<think>x</think>\n```\n<think>y</think>z", "```\n<think>x</think>\n```\nz|y"],
            ["characters outside ASCII", "<think>東京 🙂</think>Grüße 🙂", "Grüße 🙂|東京 🙂"],
            ["white space kept inside the answer", "a\n\n  b\n", "a\n\n  b\n|"]
        ]
        for (var c = 0; c < cases.length; c++) {
            var text = cases[c][1], want = cases[c][2], bad = [], n = 0
            for (var i = 0; i <= text.length; i++) {
                for (var j = i; j <= text.length; j++) {   // three pieces, every pair of cuts
                    n++
                    var got = split([text.substring(0, i), text.substring(i, j), text.substring(j)])
                    if (got !== want) bad.push(i + "/" + j + ":" + got)
                }
            }
            if (split(text.split("")) !== want) bad.push("single characters")
            check("splitter, " + cases[c][0] + ": " + n + " cuts", bad.length === 0, bad.length ? JSON.stringify(bad[0]) : undefined)
        }
    }

    // --- rules without a server --------------------------------------------------------------------
    function testRules() {
        check("words", T.countWords("  ein  zwei\ndrei ") === 3 && T.countWords("") === 0 && T.countWords(undefined) === 0 && T.countWords(" \n") === 0)
        var long = new Array(70001).join("x"), cut = T.cap(long)
        check("limit: 60000 with the marker, shorter text unchanged", cut.length === 60000 && cut.slice(-3) === "[…]"
              && T.cap(new Array(60001).join("x")).length === 60000 && T.cap("abc") === "abc" && T.cap(undefined) === "" && T.cap(T.cap(long)) === cut)
        var emoji = T.cap(new Array(40000).join("🙂"))
        var last = emoji.charCodeAt(emoji.length - T.CUT_MARKER.length - 1)
        check("limit: no half character", emoji.length <= 60000 && last >= 0xDC00 && last <= 0xDFFF)

        var words = "", starts = {}, okTail = true
        for (var i = 0; i < 2000; i++) {
            words += "word" + i + " "
            var tail = T.tail(words)
            if (words.slice(-tail.length) !== tail || (words.length > 2400 && (tail.length < 1300 || tail.length > 2400))) okTail = false
            starts[words.length - tail.length] = true
        }
        check("live part: the end, 1300 to 2400 characters, its start moves in steps", okTail && Object.keys(starts).length < words.length / 700, Object.keys(starts).length)
        check("live part: short text whole", T.tail("abc") === "abc" && T.tail("") === "")

        var s = Status.create(0)
        Status.apply(s, "thinking", 1000)
        check("status: thinking without its text", Status.view(s, 2000, true).phase === "thinking" && Status.view(s, 2000, true).words === 0)
        Status.apply(s, "thinking", 1000, "one two "); Status.apply(s, "request", 2000); Status.apply(s, "thinking", 3000, "three")
        check("status: words of the thinking so far, over all rounds", Status.view(s, 42000, true).words === 3 && Status.view(s, 42000, true).elapsed === "0:42")
        Status.apply(s, "unthink", 3000, 5)
        check("status: thinking taken back", Status.view(s, 4000, true).words === 2)
        Status.apply(s, "text", 5000, "Yes")
        check("status: then the words of the answer", Status.view(s, 6000, true).phase === "text" && Status.view(s, 6000, true).words === 1)
    }

    function testExport(rows) {
        var plain = Export.formatMessages(rows, "text"), md = Export.formatMessages(rows, "markdown")
        check("export: no thinking by default", plain.indexOf("SECRET") < 0 && md.indexOf("SECRET") < 0 && Export.formatMessages(rows, "text", false) === plain)
        check("export: an answer that is only thinking", plain.indexOf("Bot: (no answer)") >= 0, plain)
        plain = Export.formatMessages(rows, "text", true); md = Export.formatMessages(rows, "markdown", true)
        check("export: quoted before its answer (text)", plain.indexOf("Thinking:\n> SECRET a\n> b\n\nBot: Answer one") >= 0, plain)
        check("export: quoted before its answer (Markdown)", md.indexOf("> *Thinking:*\n> SECRET a\n> b\n\n> **Bot:** Answer one") >= 0, md)
    }

    // --- what goes back to the model ---------------------------------------------------------------
    function read(rel) {
        var x = new XMLHttpRequest()
        x.open("GET", Qt.resolvedUrl("../../qml/" + rel), false); x.send()
        return x.responseText || ""
    }
    function testHistory(rows) {
        // buildApiHistory cut out of the real ChatPage.qml
        var src = read("pages/ChatPage.qml"), at = src.indexOf("    function buildApiHistory() {")
        var body = src.substring(src.indexOf("{", at) + 1, src.indexOf("\n    }\n", at))
        var build = new Function("chatModel", "messageForModel", "LLMApi", "apiPromptIndex", "localOptions", body)
        var list = rows.concat([{ role: "user", id: 99, message: "next" }])
        var modelOf = { count: list.length, get: function(i) { return list[i] } }
        var h = {}, same = function(t) { return t }
        h.normal = build(modelOf, same, L, -1, { local: false })
        h.local = build(modelOf, same, L, -1, { local: true })
        check("history (ChatPage.buildApiHistory): messages only", h.normal.length === 4 && h.normal[1].message === "Answer one"
              && JSON.stringify(h).indexOf("SECRET") < 0 && h.local.length === 4, JSON.stringify(h.normal))
        check("history: an answer that is only thinking keeps the turn, as a placeholder", h.normal[3].role === "bot" && h.normal[3].message === "(no answer)" && h.local[3].message === "(no answer)")
        var plan = L.compactPlan("S", h.normal, "next", { thresholdTokens: 5, summary: "", summaryUpto: 0, toolChars: 0, force: true })
        check("compaction: plan and summary input", JSON.stringify(plan).indexOf("SECRET") < 0
              && L.compactBuildSummaryInput("", rows, 100000).indexOf("SECRET") < 0 && L.compactBuildSummaryInput("", rows, 100000).indexOf("Answer one") > 0)
        check("compaction: the estimate does not count it", L.compactEstimateRequest("S", h.normal, "next", 0)
              === L.compactEstimateRequest("S", h.normal.map(function(m) { return { role: m.role, message: m.message, id: m.id } }), "next", 0))
        return h.normal
    }

    // --- the database ------------------------------------------------------------------------------
    function testDatabase() {
        var raw = LocalStorage.openDatabaseSync("SailorAI", "1.0", "SailorAI Database", 1000000)
        raw.transaction(function(tx) {   // a database of an earlier version
            tx.executeSql('CREATE TABLE conversations (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT)')
            tx.executeSql('CREATE TABLE messages (id INTEGER PRIMARY KEY AUTOINCREMENT, conversation_id INTEGER, role TEXT, message TEXT, timestamp INTEGER, provider_alias TEXT, model_name TEXT, image_paths TEXT, display TEXT)')
            tx.executeSql("INSERT INTO conversations (name) VALUES ('old')")
            tx.executeSql("INSERT INTO messages (conversation_id, role, message, timestamp) VALUES (1, 'bot', 'old answer', 1)")
        })
        var db = dbC.createObject(root)
        var old = db.loadMessages(1)
        check("database: old table gets the column, old rows none", old.length === 1 && old[0].message === "old answer" && old[0].thinking === "", JSON.stringify(old))
        check("database: second start", dbC.createObject(root).loadMessages(1).length === 1)

        var c = db.createConversation("t")
        db.saveMessage(c, "user", "Question one", null, null, null, "")
        var a = db.saveMessage(c, "bot", "Answer one", "al", "m", null, "", "SECRET a\nb")
        db.saveMessage(c, "user", "Question two")
        var b = db.saveMessage(c, "bot", "", "al", "m", null, "", "SECRET only")
        var rows = db.loadMessages(c).sort(function(x, y) { return x.id - y.id })
        check("database: round trip", rows.length === 4 && rows[0].thinking === "" && rows[1].thinking === "SECRET a\nb" && rows[1].message === "Answer one"
              && rows[1].model_name === "m" && rows[3].message === "" && rows[3].thinking === "SECRET only")
        var nulls = -1, len = 0
        db.saveMessage(1, "bot", "x", "al", "m", null, "", new Array(70001).join("y"))
        raw.transaction(function(tx) {
            nulls = tx.executeSql("SELECT COUNT(*) AS n FROM messages WHERE thinking IS NULL").rows.item(0).n
            len = tx.executeSql("SELECT MAX(LENGTH(thinking)) AS n FROM messages").rows.item(0).n
        })
        check("database: none is NULL, long text cut", nulls === 3 && len === 60000, nulls + " " + len)
        var tool = db.messagesForTool(c)
        check("chat_read, chat_search: messages only", tool.length === 3 && JSON.stringify(tool).indexOf("SECRET") < 0 && db.searchMessagesForTool("SECRET", 10).length === 0
              && db.searchMessagesForTool("Answer one", 10).length === 1)
        testExport(rows)
        var history = testHistory(rows)
        db.deleteMessage(a)
        db.deleteConversation(1)
        var left = 0
        raw.transaction(function(tx) { left = tx.executeSql("SELECT COUNT(*) AS n FROM messages WHERE thinking IS NOT NULL").rows.item(0).n })
        check("database: deleted with its message and its conversation", left === 1 && b > 0, left)
        return history
    }

    // --- through ApiAbstraction --------------------------------------------------------------------
    // r.text = the bubble, r.live = what thinkingCallback built, r.result = second argument at the end
    function run(alias, model, options, done) {
        var f = function() {}
        var r = { text: "", live: "", pieces: 0, order: [], error: null, ends: 0, last: undefined, result: undefined }
        var o = { toolLabels: {}, cancelToken: L.newCancelToken(), systemPrompt: "S",
                  assistant: options.tools ? { todos: { enabled: true, list: function() { return [] }, get: f, add: f, markDone: f, reopen: f } } : null,
                  progressCallback: function(kind) { r.order.push(kind) },
                  thinkingCallback: function(text, kind, count) {
                      r.pieces++; r.order.push("T")
                      r.live = kind === "retract" ? r.live.substring(0, r.live.length - count) : r.live + text
                  } }
        if (options.noCallback) delete o.thinkingCallback
        var end = function() { r.ends++; http("GET", "/log", function(log) { r.log = log; http("POST", "/reset", function() { done(r); next() }) }) }
        var ok = function(text, thinking) { r.last = text; r.result = thinking; if (text) r.text += text; end() }
        var bad = function(e) { r.error = e; end() }
        var stream = options.noStream ? null : function(text, kind, count) {
            r.order.push("A")
            r.text = kind === "retract" ? r.text.substring(0, r.text.length - count) : r.text + text
        }
        if (options.image) L.generateContentWithImages(alias, model, "hi", options.history || [], [{ data: "QUJD", mimeType: "image/png" }], ok, bad, stream, o)
        else L.generateContent(alias, model, "hi", options.history || [], ok, bad, stream, o)
    }
    // One case: name, alias, model, options, expected bubble, expected thinking
    function expect(name, alias, model, options, text, thinking, more) {
        steps.push(function() { run(alias, model, options, function(r) {
            var liveOk = options.noCallback || r.live === thinking
            check(name, r.text === text && r.result === thinking && liveOk && r.ends === 1 && !r.error && JSON.stringify(r.log).indexOf("SECRET") < 0,
                  JSON.stringify([r.text, r.live, r.result, r.error]))
            if (more) more(r)
        }) })
    }

    Component.onCompleted: {
        testSplitter(); testRules()
        var history = testDatabase()
        L.addProviderAlias("oa", "O", "openai", base + "/v1", "k", "", "", 10000)
        L.addProviderAlias("lo", "L", "local", base, "", "", "", 0)
        L.addProviderAlias("ol", "Ol", "ollama", base, "", "", "", 10000)
        L.addProviderAlias("an", "A", "anthropic", base + "/v1", "k", "", "", 10000)

        // plain requests (no tools)
        expect("plain, reasoning_content", "oa", "think", {}, "Yes", "hmm", function(r) {
            check("plain: thinking live, in pieces, before the answer", r.pieces === 2 && r.order.join("") === "TTA", r.order.join()) })
        expect("plain, reasoning", "oa", "f-reasoning", {}, "Yes", "SECRET one two")
        expect("plain, thinking", "oa", "f-thinking", {}, "Yes", "SECRET one two")
        expect("plain, <think> tags", "oa", "tags", {}, "Blue <b>ok", "SECRET a < b and ü 東")
        expect("plain, lines and characters cut by the network", "oa", "cut-tags", {}, "Blue <b>ok", "SECRET a < b and ü 東")
        expect("plain, text without thinking, cut lines: nothing lost", "oa", "cut-text", {}, "Grüße aus 東京", "")
        expect("plain, tag never closed", "oa", "tag-open", {}, "", "SECRET never closed </thi")
        expect("plain, only thinking", "oa", "only-think", {}, "", "SECRET only")
        expect("with a photo", "oa", "cut-tags", { image: true }, "Blue <b>ok", "SECRET a < b and ü 東")
        expect("Ollama, message.thinking", "ol", "think", {}, "Yes", "SECRET one two")
        expect("Anthropic, thinking_delta", "an", "m", {}, "Yes", "SECRET one two")
        expect("on-device server", "lo", "think", {}, "Yes", "hmm")
        expect("on-device server, tags", "lo", "cut-tags", {}, "Blue <b>ok", "SECRET a < b and ü 東")
        expect("on-device server, bmoe.reset moves text into the thinking", "lo", "think-reset", {}, "Fine", "SECRET a b")
        expect("on-device server, stream ignored: field and tags of one body", "lo", "whole", {}, "Whole", "SECRET field\n\nSECRET tag")
        // not streamed (summaries, note audit, mail rating pass no stream callback)
        expect("not streamed: the text is clean", "oa", "whole", { noStream: true }, "Whole", "SECRET field\n\nSECRET tag")
        expect("not streamed, Ollama", "ol", "think", { noStream: true }, "Yes", "SECRET one two")
        expect("not streamed, Anthropic", "an", "m", { noStream: true }, "Yes", "SECRET one two")
        expect("no thinkingCallback: old callers", "oa", "tags", { noCallback: true }, "Blue <b>ok", "SECRET a < b and ü 東")
        // the tool loop
        var tools = function(r) {
            check("  the second round carries the call, not the thinking", r.log.length === 2 && r.log[1].body.messages.length === 4
                  && r.log[1].body.messages[2].tool_calls.length === 1, JSON.stringify(r.log[1] && r.log[1].body.messages[2])) }
        expect("tool loop, thinking before the call and before the answer", "oa", "think-tool", { tools: true }, "🔧 To-dos: list\n\nDone.", "SECRET first\n\nSECRET second", tools)
        expect("tool loop, tags", "oa", "cut-tags-tool", { tools: true }, "Look.\n🔧 To-dos: list\n\nDone.", "SECRET first\n\nSECRET second", tools)
        expect("tool loop, on-device server", "lo", "cut-think-tool", { tools: true }, "🔧 To-dos: list\n\nDone.", "SECRET first\n\nSECRET second", tools)
        expect("tool loop, reset", "lo", "think-reset", { tools: true }, "Fine", "SECRET a b")
        expect("tool loop, one JSON body", "oa", "whole", { tools: true }, "Whole", "SECRET field\n\nSECRET tag")
        expect("tool loop, Ollama", "ol", "think", { tools: true }, "Yes", "SECRET one two")
        expect("tool loop, Anthropic (one piece)", "an", "m", { tools: true }, "Yes", "SECRET one two")
        // a history with thinking rows, sent for real
        expect("request with earlier answers: no thinking in it", "oa", "text", { history: history }, "Grüße aus 東京", "", function(r) {
            var m = r.log[0].body.messages
            check("  every turn is there, in order", m.length === 6 && m[2].content === "Answer one" && m[4].content === "(no answer)" && m[5].content === "hi", JSON.stringify(m)) })
        next()
    }
}
