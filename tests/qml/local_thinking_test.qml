// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Claude Generated (Dec 29, 2026): the options "Thinking" and "Maximum answer length" of a local
// alias (docs/LOCAL_MODEL.md): defaults for aliases saved before, the fields of every kind of request
// as mock_stream_server.py receives them, a server that refuses a field, and the error when thinking
// used up the answer limit. The settings, the error bubble and the status line need Silica: device only.
import QtQuick
import "../../qml/js/LLMApi.js" as L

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

    // One request as the app makes it. o: { tools, noStream, system, prompt }; done(r): r.bodies = what the server got
    function run(alias, model, o, done) {
        steps.push(function() {
            var f = function() {}
            var r = { text: "", thinking: "", error: null, ends: 0 }
            var end = function() { r.ends++; http("GET", "/log", function(log) {
                r.bodies = log.map(function(e) { return e.body }); http("POST", "/reset", function() { done(r); next() }) }) }
            L.generateContent(alias, model, o.prompt || "hi", [], function(text) { r.text += text; end() }, function(e) { r.error = e; end() },
                o.noStream ? null : function(text, kind, n) { r.text = kind === "retract" ? r.text.substring(0, r.text.length - n) : r.text + text },
                { systemPrompt: o.system || "S", cancelToken: L.newCancelToken(), thinkingCallback: function(t) { r.thinking += t },
                  assistant: o.tools ? { todos: { enabled: true, list: function() { return [] }, get: f, add: f, markDone: f, reopen: f } } : null })
        })
    }
    function fields(b) { return JSON.stringify([b.max_tokens, b.reasoning_budget_tokens, b.chat_template_kwargs]) }
    function set(o) { steps.push(function() { L.setLocalOptions("lo", o); next() }) }

    // The three modes in every kind of request the app makes to an alias
    function testRequests() {
        var pick = L.memoryPickRequest([{ id: "n1", text: "Likes tea" }], "hi")
        var kinds = [["chat", "text", {}], ["tool loop", "tool", { tools: true }], ["tool loop, not streamed", "plain", { tools: true, noStream: true }],
                     ["summary", "whole", { noStream: true, system: L.compactSummaryInstruction("conversation"), prompt: "User: a" }],
                     ["note selection", "whole", { noStream: true, system: pick.instruction, prompt: pick.input }]]
        var modes = [[{ thinkingMode: "limited", thinkingBudget: 512, maxAnswerTokens: 4096 }, "[4096,512,null]"],
                     [{ thinkingMode: "limited", thinkingBudget: 256, maxAnswerTokens: 1024 }, "[1024,256,null]"],
                     [{ thinkingMode: "off", maxAnswerTokens: 8192 }, '[8192,null,{"enable_thinking":false}]'],
                     [{ thinkingMode: "free", maxAnswerTokens: 4096 }, "[4096,null,null]"]]
        modes.forEach(function(m) {
            set(m[0])
            kinds.forEach(function(k) {
                run("lo", k[1], k[2], function(r) {
                    check(m[0].thinkingMode + ", " + k[0], !r.error && r.bodies.length === (k[2].tools ? 2 : 1)
                          && r.bodies.every(function(b) { return fields(b) === m[1] }), r.bodies.map(fields).join(" ")) })
            })
        })
        kinds.forEach(function(k) {
            run("oa", k[1], k[2], function(r) {
                check("another type, " + k[0] + ": 2048, no thinking field", !r.error && r.bodies.every(function(b) { return fields(b) === "[2048,null,null]" }), r.bodies.map(fields).join(" ")) })
        })
    }

    function testAlias() {
        L.loadProviderAliases(JSON.stringify({ old: { name: "Old", type: "local", url: base + "/v1", api_key: "", timeout: 600000, contextWindow: 8192,
                                                      economyMode: false, economyTools: "none", serverUnit: "x.service", favoriteModel: "m" },
                                               oai: { name: "O", type: "openai", url: base + "/v1", api_key: "k" } }))
        var o = L.getLocalOptions("old"), a = L.getProviderAlias("old")
        check("alias saved before: limited, 512, 4096", o.thinking === "limited" && o.thinkingBudget === 512 && o.maxTokens === 4096, JSON.stringify(o))
        check("  and nothing else changed", !a.economyMode && a.economyTools === "none" && a.serverUnit === "x.service" && a.contextWindow === 8192 && a.favoriteModel === "m")
        check("another type gets no such option", L.getProviderAlias("oai").thinkingMode === undefined && L.getProviderAlias("oai").maxAnswerTokens === undefined)
        L.setLocalOptions("old", { thinkingMode: "off", thinkingBudget: 2048, maxAnswerTokens: 8192 })
        L.setLocalOptions("old", { economyMode: true })
        L.loadProviderAliases(L.saveProviderAliases())
        o = L.getLocalOptions("old")
        check("options survive save, load and other edits", o.thinking === "off" && o.thinkingBudget === 2048 && o.maxTokens === 8192, JSON.stringify(o))
        L.setLocalOptions("old", { thinkingMode: "x", thinkingBudget: "abc", maxAnswerTokens: -1 })
        o = L.getLocalOptions("old")
        check("unusable values give the defaults", o.thinking === "limited" && o.thinkingBudget === 512 && o.maxTokens === 4096, JSON.stringify(o))
        L.setAliasType("oai", "local")
        check("type changed to local: defaults", L.getProviderAlias("oai").thinkingMode === "limited" && L.getProviderAlias("oai").maxAnswerTokens === 4096)
    }

    function testRules() {
        var t = L.thinkingUsedAnswerLimit
        check("length, no text, thinking", t("length", "", "hm") && t("length", " \n", "hm"))
        check("otherwise not", !t("length", "Yes", "hm") && !t("length", "", "") && !t("stop", "", "hm") && !t("", "", "hm") && !t(undefined, undefined, undefined))
        check("the error is known to the chat, and no context error", L.isThinkingLimitError(L.THINKING_LIMIT_ERROR) && !L.isThinkingLimitError("HTTP 500")
              && !L.compactIsContextError(L.THINKING_LIMIT_ERROR))
    }

    function testRefused() {
        // Each case has its own alias: a refusal is remembered per alias
        [["HTTP 400", "reject", {}], ["error inside the stream", "reject-sse", {}], ["not streamed", "reject", { noStream: true }],
         ["tool loop", "reject", { tools: true }], ["tool loop, inside the stream", "reject-sse", { tools: true }]].forEach(function(c, i) {
            var id = "ref" + i
            L.addProviderAlias(id, "R", "local", base, "", "", "", 0)
            run(id, c[1], c[2], function(r) {
                check("budget refused, " + c[0] + ": sent once more without it", r.text === "It is done." && !r.error && r.ends === 1
                      && r.bodies.map(fields).join() === "[4096,512,null],[4096,null,null]", r.bodies.map(fields).join() + " " + r.error) })
            run(id, c[1], c[2], function(r) { check("  remembered", r.text === "It is done." && r.bodies.length === 1, r.bodies.map(fields).join()) })
        })
        steps.push(function() { L.setLocalOptions("ref0", { thinkingMode: "off" }); next() })
        run("ref0", "reject", {}, function(r) { check("the other field is tried on its own", r.text === "It is done." && r.bodies.length === 2 && r.bodies[0].chat_template_kwargs !== undefined && fields(r.bodies[1]) === "[4096,null,null]") })
        L.addProviderAlias("web", "W", "local", base, "", "", "", 0)
        steps.push(function() { L.getProviderAlias("web").enableWebSearch = true; next() })   // a plain request whose override has ended
        steps.push(function() {
            L.withTemporaryWebToolOverride("web", false, false, function() {
                L.generateContent("web", "reject", "hi", [], function(t) { check("sent again: still without tools", t === "It is done.", t); http("POST", "/reset", next) },
                                  function(e) { check("sent again: still without tools", false, e); http("POST", "/reset", next) }, null, {}) })
        })
        run("lo", "error", {}, function(r) { check("another error: not sent again", !!r.error && r.bodies.length === 1, r.error) })
    }

    function testLimit() {
        [["chat", {}], ["not streamed", { noStream: true }], ["tool loop", { tools: true }], ["tool loop, not streamed", { tools: true, noStream: true }]].forEach(function(c) {
            run("lo", "limit", c[1], function(r) {
                check("only thinking until the limit, " + c[0], L.isThinkingLimitError(r.error) && r.ends === 1 && r.text === "" && r.thinking === "on and on", r.error) })
        })
        run("lo", "limit-text", {}, function(r) { check("an answer cut at the limit is an answer", !r.error && r.text === "Half an ans", r.text) })
        run("oa", "limit", {}, function(r) { check("another type: as before", !r.error && r.text === "" && r.thinking === "on and on", r.error) })
    }

    Component.onCompleted: {
        testAlias(); testRules()
        L.addProviderAlias("lo", "L", "local", base, "", "", "", 0)
        L.addProviderAlias("oa", "O", "openai", base + "/v1", "k", "", "", 10000)
        testRequests(); testRefused(); testLimit()
        next()
    }
}
