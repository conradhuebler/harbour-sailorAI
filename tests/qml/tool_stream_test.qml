// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Claude Generated (Dec 29, 2026): streamed rounds of the tool loop (ApiAbstraction._generateWithTools)
// against mock_stream_server.py, the reader functions on their own, and the numbers of the chat's
// status line (js/GenerationStatus.js). ChatPage and GenerationStatus.qml need Silica: device only.
import QtQuick
import "../../qml/js/LLMApi.js" as L
import "../../qml/js/GenerationStatus.js" as Status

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
    Timer { id: later; property var fn: null; onTriggered: fn() }
    function after(ms, fn) { later.fn = fn; later.interval = ms; later.restart() }

    property var asked: []   // the arguments the to-do tool was run with
    function assistant() {
        var f = function() {}
        return { todos: { enabled: true, list: function(status) { root.asked.push(status); return [] }, get: f, add: f, markDone: f, reopen: f } }
    }

    // One generation. done(r): r.text = the bubble, r.events = what arrived, r.log = the requests
    function run(alias, model, options, done) {
        asked = []
        var r = { text: "", events: [], pieces: 0, error: null, ends: 0, token: L.newCancelToken() }
        var o = { toolLabels: {}, cancelToken: r.token, assistant: assistant(), systemPrompt: "S",
                  progressCallback: function(kind, info) { r.events.push(kind); if (kind === "reading") r.progress = info } }
        for (var k in options) o[k] = options[k]
        var end = function(error) {
            r.ends++
            r.error = error
            after(60, function() { http("GET", "/log", function(log) { r.log = log; http("POST", "/reset", function() { done(r); next() }) }) })
        }
        L.generateContent(alias, model, "hi", [], function(text) { if (text) r.text += text; end(null) }, end, options && options.noStream ? null : function(text, kind, count) {
            r.events.push(kind)
            if (kind === "retract") r.text = r.text.substring(0, r.text.length - count)
            else r.text += text
            if (kind === "text") r.pieces++
            if (o.onText) o.onText(r)
        }, o)
        return r
    }
    function lastMessages(r) { return r.log[r.log.length - 1].body.messages }

    function feedAll(dialect, raw, cut) {
        var st = L._newToolLoopStream(dialect), shown = ""
        var emit = function(t, kind, n) { shown = kind === "retract" ? shown.substring(0, shown.length - n) : shown + t }
        L._pumpToolLoopStream(st, raw.substring(0, cut), false, emit, function() {})
        L._pumpToolLoopStream(st, raw, true, emit, function() {})
        return JSON.stringify([shown, L._toolLoopStreamResult(st), st.done, st.finishReason])
    }
    function sse(list) { return list.map(function(e) { return "data: " + (typeof e === "string" ? e : JSON.stringify(e)) + "\n\n" }).join("") }
    function delta(d) { return { choices: [{ index: 0, delta: d }] } }

    function testReader() {
        var raw = ": ping\r\n\r\n" + sse([delta({ content: "Hallo ü" }), delta({ tool_calls: [{ index: 0, id: "a", "function": { name: "x", arguments: "" } }] }),
            delta({ tool_calls: [{ index: 0, "function": { arguments: '{"q":' } }] }), delta({ tool_calls: [{ index: 0, "function": { arguments: '"1"}' } }] }), "[DONE]"])
        var whole = feedAll("openai", raw, 0), bad = 0
        for (var i = 1; i < raw.length; i++) if (feedAll("openai", raw, i) !== whole) bad++
        check("cut at any character: same result", bad === 0 && whole === '["Hallo ü",{"content":"Hallo ü","thinking":"","toolCalls":[{"id":"a","name":"x","args":{"q":"1"}}],"truncated":false},true,""]', bad + " " + whole)

        var acc = function(dialect, list) {
            var st = L._newToolLoopStream(dialect)
            list.forEach(function(d) { L._accumulateToolCallDelta(st, d) })
            return L._toolLoopStreamResult(st).toolCalls.map(function(c) { return c.id + ":" + c.name + ":" + JSON.stringify(c.args) }).join(" ")
        }
        var f = function(n, a) { return n ? { name: n, arguments: a } : { arguments: a } }
        check("two calls, pieces interleaved", acc("openai", [[{ index: 0, id: "a", "function": f("x", '{"n"') }], [{ index: 1, id: "b", "function": f("y", '{"m"') }],
              [{ index: 0, "function": f("", ':1}') }, { index: 1, "function": f("", ':2}') }]]) === 'a:x:{"n":1} b:y:{"m":2}')
        check("no index: a piece without a name continues", acc("openai", [[{ id: "a", "function": f("x", '{"n"') }], [{ "function": f("", ':1}') }], [{ id: "b", "function": f("x", '{}') }]]) === 'a:x:{"n":1} b:x:{}')
        check("every call numbered 0, other ids", acc("openai", [[{ index: 0, id: "a", "function": f("x", '{}') }], [{ index: 0, id: "b", "function": f("x", '{"n":') }], [{ index: 0, "function": f("", '3}') }]]) === 'a:x:{} b:x:{"n":3}')
        check("name and id repeated in each piece", acc("openai", [[{ index: 0, id: "a", "function": f("x", '{"n"') }], [{ index: 0, id: "a", "function": f("x", ':1}') }]]) === 'a:x:{"n":1}')
        check("no id: one is made; no arguments: {}", acc("openai", [[{ index: 0, "function": { name: "x" } }]]) === 'call_0:x:{}')
        check("ollama: each entry is a call", acc("ollama", [[{ "function": { name: "x", arguments: { n: 1 } } }], [{ "function": { index: 0, name: "x", arguments: { n: 2 } } }]]) === 'undefined:x:{"n":1} undefined:x:{"n":2}')
        check("nothing usable", acc("openai", [null, undefined, [], [null]]) === "")
    }

    function testStatus() {
        var e = Status.formatElapsed
        check("elapsed", e(0) === "0:00" && e(42900) === "0:42" && e(725000) === "12:05" && e(3725000) === "1:02:05" && e(-5) === "0:00")
        check("words", Status.countWords("  ein  zwei\ndrei ") === 3 && Status.countWords("") === 0)
        check("tokens/s", Status.tokensPerSecond(120, 10000) === 3 && Status.tokensPerSecond(120, 500) === 0)
        check("percent read: without the reused part", Status.percentRead({ total: 100, cache: 20, processed: 40 }) === 50 && Status.percentRead(null) === -1
              && Status.percentRead({ total: 100, cache: 100, processed: 0 }) === 100 && Status.percentRead({ total: 0 }) === -1)
        var s = Status.create(1000), v
        v = Status.view(s, 60999, true)
        check("before 60 s: waiting, no hint", v.phase === "waiting" && v.elapsed === "0:59" && !v.slow)
        check("after 60 s: hint for the on-device server only", Status.view(s, 61000, true).slow && !Status.view(s, 61000, false).slow)
        Status.apply(s, "reading", 62000, { total: 10, cache: 0, processed: 5 })
        v = Status.view(s, 63000, true)
        check("reading: percent, hint stays", v.percent === 50 && v.slow)
        check("first text changes the phase, the next does not", Status.apply(s, "text", 70000, "one two ") && !Status.apply(s, "text", 71000, "three four"))
        v = Status.view(s, 74000, true)
        check("answering: words, rate, no hint", v.phase === "text" && v.words === 4 && v.rate === 18 / 4 / 4 && !v.slow && v.elapsed === "1:13", JSON.stringify(v))
        Status.apply(s, "log", 74000, "🔧 line")
        check("tool lines are not counted", Status.view(s, 74000, true).words === 4)
        Status.apply(s, "tool", 75000); Status.apply(s, "request", 76000)
        v = Status.view(s, 77000, true)
        check("next round: the time goes on, hint and words start again", v.phase === "waiting" && v.elapsed === "1:16" && !v.slow && v.words === 0)
        Status.apply(s, "text", 78000, "a b c"); Status.apply(s, "retract", 78000, 2)
        check("text taken back", Status.view(s, 80000, true).words === 2)
    }

    Component.onCompleted: {
        testReader(); testStatus()
        L.addProviderAlias("oa", "O", "openai", base + "/v1", "k", "", "", 10000)
        L.addProviderAlias("lo", "L", "local", base, "", "", "", 0)
        L.addProviderAlias("ol", "Ol", "ollama", base, "", "", "", 10000)
        steps = [
            function() { run("oa", "text", {}, function(r) {
                check("text arrives in pieces", r.text === "Grüße aus 東京" && r.pieces === 2 && !r.error, r.pieces + " " + r.text)
                check("request: stream on, tools sent, no local field", r.log[0].body.stream === true && r.log[0].body.tools.length > 0 && r.log[0].body.return_progress === undefined) }) },
            function() { run("lo", "cut-text", {}, function(r) {
                check("pieces cut inside lines and characters (local)", r.text === "Grüße aus 東京", r.text)
                check("local: prompt progress asked for and passed on", r.log[0].body.return_progress === true && r.events[0] === "request" && r.events[1] === "reading" && r.progress.processed === 40, r.events.join()) }) },
            function() { run("oa", "tool", {}, function(r) {
                check("text, then a tool call in pieces: the bubble", r.text === "Let me look.\n🔧 To-dos: list\n\nIt is done.", JSON.stringify(r.text))
                check("the tool ran once with the joined arguments", asked.join() === "open,proposed", asked.join())
                var m = lastMessages(r)
                check("second request carries text, call and result", r.log.length === 2 && m[2].content === "Let me look." && m[2].tool_calls[0].id === "call_a"
                      && m[2].tool_calls[0].function.arguments === '{"status":"open"}' && m[3].role === "tool" && m[3].tool_call_id === "call_a", JSON.stringify(m.slice(2)))
                check("order of the signs of life", r.events.filter(function(x, i, a) { return x !== a[i - 1] }).join() === "request,text,toolcall,log,tool,log,request,log,text", r.events.join()) }) },
            function() { run("oa", "cut-two", {}, function(r) {
                var m = lastMessages(r)
                check("two parallel calls", asked.join() === "open,proposed,done" && m[2].tool_calls.length === 2 && m[3].tool_call_id === "a" && m[4].tool_call_id === "b", asked.join()) }) },
            // a model that ignores "no tools" in the final round: ask once for the answer (Dec 29, 2026: the bubble stayed empty)
            function() { run("oa", "stubborn", { maxToolIterations: 2 }, function(r) {
                var last = r.log[r.log.length - 1].body
                check("final round without text: asked once for the answer, then it comes", r.text.indexOf("It is done.") >= 0 && !r.error && r.ends === 1
                      && r.log.length === 3 && last.messages[last.messages.length - 1].content.indexOf("Do not call any more tools") === 0, r.log.length + " " + JSON.stringify(r.text) + " " + r.error) }) },
            function() { run("oa", "stubborn-always", { maxToolIterations: 2 }, function(r) {
                check("still no text after the nudge: an error, not an empty bubble", /wrote no answer/.test(r.error) && r.ends === 1 && r.log.length === 3, r.log.length + " " + r.error) }) },
            function() { run("oa", "nodone", {}, function(r) { check("no [DONE]: the text counts", r.text === "No end mark" && !r.error && r.ends === 1, r.text) }) },
            function() { run("oa", "broken", {}, function(r) { check("broken off inside a call: error, nothing run", /broke off/.test(r.error) && asked.length === 0 && r.ends === 1, r.error) }) },
            function() { run("oa", "error", {}, function(r) { check("error inside the stream, recognised for the compaction", L.compactIsContextError(r.error) && r.ends === 1, r.error) }) },
            function() { run("lo", "error", { assistant: null }, function(r) { check("the same without tools (local)", L.compactIsContextError(r.error) && r.ends === 1 && r.log[0].body.tools === undefined, r.error) }) },
            function() { run("lo", "reset", {}, function(r) { check("text sent again (bmoe.reset) replaces the old one", r.text === "A clean answer", r.text) }) },
            function() { run("lo", "cut-text", { assistant: null }, function(r) { check("local without tools: streamed, progress", r.text === "Grüße aus 東京" && r.events.indexOf("reading") >= 0, r.text) }) },
            function() { run("lo", "think", {}, function(r) { check("thinking is reported, not shown", r.text === "Yes" && r.events.indexOf("thinking") > 0, r.events.join()) }) },
            function() { run("oa", "plain", {}, function(r) {
                check("stream ignored, plain JSON: tool run, whole answer", r.text === "One moment\n🔧 To-dos: list\n\nWhole" && asked.length === 2 && r.log.length === 2 && !r.error, JSON.stringify(r.text)) }) },
            function() { run("lo", "plain", { assistant: null }, function(r) { check("the same without tools (local)", r.text === "One moment", r.text) }) },
            function() { run("oa", "refuse", { maxToolIterations: 2 }, function(r) {
                check("streaming with tools refused: asked again without", r.text === "Whole" && r.log.length === 2 && r.log[1].body.stream === false && r.log[1].body.tool_choice === "auto", JSON.stringify(r.text)) }) },
            function() { run("oa", "refuse", {}, function(r) { check("remembered for the next request", r.log.length === 1 && r.log[0].body.stream === false) }) },
            function() { run("oa", "tool", { maxToolIterations: 1 }, function(r) {
                check("iteration cap: a call in the last round is not run", asked.length === 0 && r.text === "Let me look." && r.log[0].body.tool_choice === "none", r.text) }) },
            function() { run("oa", "tool", { noStream: true }, function(r) {
                check("no stream callback: not streamed, as before", r.log[0].body.stream === false && r.text === "One moment\n🔧 To-dos: list\n\nWhole", JSON.stringify(r.text)) }) },
            function() { run("ol", "m", {}, function(r) {
                check("Ollama: two calls, then the streamed answer", asked.join() === "open,proposed,done" && r.text === "🔧 To-dos: list\n\nFound it" && r.log[0].path === "/api/chat" && r.log[0].body.stream === true, JSON.stringify(r.text)) }) },
            function() {   // a stream that stalls after the first text; then Stop
                var r = run("lo", "stall", {}, function() {})
                after(900, function() {
                    check("stalled stream: the text is there, no end reported", r.text === "Begin" && r.ends === 0, r.text)
                    var n = L.cancelGeneration(r.token), events = r.events.length
                    after(700, function() { http("GET", "/log", function(log) {
                        check("Stop aborts the running request and tells the on-device server", n === 1 && log.length === 2 && log[1] === "cancel", JSON.stringify(log).slice(-40))
                        check("nothing arrives after Stop", r.ends === 0 && r.events.length === events)
                        http("POST", "/reset", function() { next() }) }) })
                })
            },
            function() {   // Stop from inside the first text of a round with a tool call: the tool must not run
                var r = run("oa", "tool", { onText: function(x) { L.cancelGeneration(x.token) } }, function() {})
                after(700, function() { http("GET", "/log", function(log) {
                    check("Stop during a round with a tool call: no tool, no second request, no /api/cancel to others", asked.length === 0 && log.length === 1 && r.ends === 0 && r.text === "Let me look.")
                    next() }) })
            }
        ]
        next()
    }
}
