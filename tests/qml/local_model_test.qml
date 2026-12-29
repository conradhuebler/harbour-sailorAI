// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Claude Generated (Dec 29, 2026): the on-device provider type "local" (docs/LOCAL_MODEL.md) against
// mock_local_server.py: status rule, alias defaults and edits, availability, context window, time
// limits, compact tools, the stable start of economy-mode requests, sticky summaries, unit errors,
// and the real LocalServerStatus.qml. ChatPage itself, the dialogs and D-Bus are not covered.
import QtQuick
import "../../qml/js/LLMApi.js" as L
import "../../qml/js/DateUtils.js" as DateUtils
import "../../qml/components"

Item {
    id: root
    property int fails: 0
    property int port: { var a = Qt.application.arguments; var i = a.indexOf("--port"); return i >= 0 ? parseInt(a[i + 1]) : 18766 }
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
    function http(method, path, body, cb) {
        var x = new XMLHttpRequest()
        x.onreadystatechange = function() { if (x.readyState === XMLHttpRequest.DONE) cb(x.responseText) }
        x.open(method, base + path); x.send(body)
    }
    Timer { interval: 40000; running: true; onTriggered: { console.log("FAIL overall timeout"); Qt.exit(1) } }

    LocalServerStatus { id: status; aliasId: "dev"; answerTimeoutMs: 500 }

    // Every source and switch on: the largest tool set the assistant can have
    function allTools() {
        var f = function() {}
        return { folders: [{ id: "1", name: "Docs", type: "nextcloud", server: "s", user: "u", password: "p", root: "r", enabled: true, writeAllowed: true }], localList: f,
                 calendar: { enabled: true, writeAllowed: true, ask: true, writeNotebook: "n", notebooks: function() { return [{ uid: "n", name: "N" }] }, list: f, create: f, modifyAllowed: true, update: f, remove: f, propose: f },
                 mail: { enabled: true, accounts: function() { return [] }, list: f, search: f, read: f, pendingDrafts: f, propose: f },
                 memory: { enabled: true, items: function() { return [] }, propose: f, pendingTexts: f, pendingChangeIds: f },
                 chats: { enabled: true, list: f, search: f, read: f },
                 todos: { enabled: true, list: f, get: f, add: f, markDone: f, reopen: f } }
    }

    function testStatusRule() {
        var c = L.classifyLocalHealth
        check("health ok -> running", c(200, '{"status":"ok"}') === "running")
        check("no connection -> off", c(0, "") === "off")
        check("503 -> loading", c(503, '{"error":{"message":"Loading model"}}') === "loading" && c(500, "") === "loading")
        check("JSON status other than ok -> loading", c(200, '{"status":"loading model"}') === "loading")
        check("a server without /health -> running", c(404, "not found") === "running" && c(200, "fine") === "running")
    }

    function testAlias() {
        check("type offered, text only, streaming, no key", !!L.getProviderTypes().local && L.getProviderTypes().local.features.supportsImages === false
              && L.getProviderTypes().local.features.supportsStreaming === true && L.isKeylessType("local"))
        check("create", L.addProviderAlias("def", "Phone", "local", "", "", "", "", L.defaultTimeoutForType("local"), "", false))
        var a = L.getProviderAlias("def")
        check("defaults: URL, timeout, window", a.url === "http://127.0.0.1:8765/v1" && a.timeout === 600000 && a.contextWindow === 16384, JSON.stringify(a))
        check("defaults: economy on, compact tools, unit", a.economyMode === true && a.economyTools === "compact" && a.serverUnit === "bmoe-server.service")
        check("timeout default without a value", L.addProviderAlias("def2", "P", "local", "", "", "", "") && L.getProviderAlias("def2").timeout === 600000)
        check("ready without a key; openai is not", L.aliasIsReady(a) && L.addProviderAlias("oa", "O", "openai", "https://x/v1", "", "", "", 10000) && !L.aliasIsReady(L.getProviderAlias("oa")))
        check("URL forms", L.normalizeLocalUrl("127.0.0.1:9000/") === "http://127.0.0.1:9000/v1" && L.localServerRoot("http://127.0.0.1:9000/v1/") === "http://127.0.0.1:9000")
        L.updateProviderAlias("def", "Phone 2", "http://127.0.0.1:9000", "secret", "", undefined, "", false, 8192)
        check("edit keeps the timeout, takes the window, never a key", a.name === "Phone 2" && a.timeout === 600000 && a.contextWindow === 8192 && a.api_key === "" && a.url === "http://127.0.0.1:9000/v1")
        L.setLocalOptions("def", { economyMode: false, serverUnit: "my-llm" })
        L.loadProviderAliases(L.saveProviderAliases())
        var o = L.getLocalOptions("def")
        check("options survive save and load", o.local && !o.economy && o.tools === "full" && o.unit === "my-llm.service" && L.getProviderAlias("def").timeout === 600000, JSON.stringify(o))
        L.setLocalOptions("def", { economyMode: true, economyTools: "none" })
        check("tools none only in economy mode", L.getLocalOptions("def").tools === "none")
        check("bad unit name -> default", L.normalizeUnitName("a b; rm") === "bmoe-server.service" && L.normalizeUnitName("") === "bmoe-server.service")
        L.addProviderAlias("sw", "Switch", "openai", "http://127.0.0.1:8765/v1", "k", "", "", 10000)
        L.setAliasType("sw", "local")
        check("type change to local: long timeout, no key", L.getProviderAlias("sw").type === "local" && L.getProviderAlias("sw").timeout === 600000 && L.getProviderAlias("sw").api_key === "")
        L.setAliasType("sw", "openai")
        check("type change back: 10 s", L.getProviderAlias("sw").timeout === 10000)
        L.addProviderAlias("cust", "C", "openai", "https://x/v1", "k", "", "", 45000)
        L.setAliasType("cust", "openai")
        L.updateProviderAlias("cust", "C", "https://x/v1", "k", "", undefined, "", false)
        check("edit keeps another provider's timeout", L.getProviderAlias("cust").timeout === 45000)
        check("text only: no vision", !L.isModelVisionCapable("def", "m") && L.isModelVisionCapable("oa", "m"))
    }

    function testLimits() {
        check("generation limit 30 min", L.localGenerationMs(600000) === 1800000)
        check("before the first text: the generation limit", L.localWatchdogMs(600000, false, false) === 1800000)
        check("stalled stream: 5 min", L.localWatchdogMs(600000, true, false) === 300000)
        check("round with tools (not streamed): generation limit", L.localWatchdogMs(600000, true, true) === 1800000)
        check("summary/audit/rating requests: long for local only", L.requestTimeoutMs("def2", 60000) === 1800000 && L.requestTimeoutMs("def2", 15000) === 1800000
              && L.requestTimeoutMs("oa", 60000) === 60000 && L.requestTimeoutMs("gone", 15000) === 15000)
    }

    function testTools() {
        var full = L.requestToolDefinitions(allTools(), false, null, false)
        var compact = L.requestToolDefinitions(allTools(), false, null, true)
        var a = JSON.stringify(full), b = JSON.stringify(compact)
        console.log("MEASURE all sources: " + full.length + " tools, full " + a.length + " chars (~" + Math.ceil(a.length / 4) + " tokens), compact "
                    + b.length + " chars (~" + Math.ceil(b.length / 4) + " tokens)")
        var mailCfg = allTools(); mailCfg.folders = []; mailCfg.calendar.enabled = false; mailCfg.chats.enabled = false
        var mf = JSON.stringify(L.requestToolDefinitions(mailCfg, false, null, false)), mc = JSON.stringify(L.requestToolDefinitions(mailCfg, false, null, true))
        console.log("MEASURE mail + to-dos + notes: full ~" + Math.ceil(mf.length / 4) + " tokens, compact ~" + Math.ceil(mc.length / 4) + " tokens")
        check("same tools in the same order", full.map(function(t) { return t.function.name }).join() === compact.map(function(t) { return t.function.name }).join() && full.length > 20)
        check("compact is less than 60 % of the full form", b.length < 0.6 * a.length, b.length + " of " + a.length)
        var bad = []
        var valid = function(t) {
            var s = t.function.parameters
            return t.type === "function" && !!t.function.name && !!t.function.description && s.type === "object" && Array.isArray(s.required)
                   && s.required.every(function(r) { return s.properties.hasOwnProperty(r) })
                   && Object.keys(s.properties).every(function(p) { return !!s.properties[p].type })
        }
        JSON.parse(b).forEach(function(c, i) {
            var f = JSON.parse(a)[i]
            var fp = f.function.parameters, cp = c.function.parameters
            if (!valid(f) || !valid(c)) bad.push(c.function.name + ": schema")
            if (Object.keys(fp.properties).join() !== Object.keys(cp.properties).join()) bad.push(c.function.name + ": parameters")
            if (JSON.stringify(fp.required) !== JSON.stringify(cp.required)) bad.push(c.function.name + ": required")
            for (var p in fp.properties) {
                if (fp.properties[p].type !== cp.properties[p].type || JSON.stringify(fp.properties[p].enum) !== JSON.stringify(cp.properties[p].enum)
                        || JSON.stringify(fp.properties[p].items) !== JSON.stringify(cp.properties[p].items)) bad.push(c.function.name + "." + p + ": type")
            }
            if (c.function.description.length > f.function.description.length) bad.push(c.function.name + ": longer")
        })
        check("every parameter, type, enum and required field kept", bad.length === 0, bad.join("; "))
        check("folder names stay visible", b.indexOf("Available folders: Docs (Nextcloud)") > 0)
        check("own-text rule of a reply stays", b.indexOf("ONLY your own text") > 0)
        check("sentence split leaves abbreviations and brackets alone", L.localSentences('Use e.g. Docs (a. B) or "x. Y" here. Next one.').length === 2)
        check("byte-identical when built again", JSON.stringify(L.requestToolDefinitions(allTools(), false, null, true)) === b)
        check("only enabled sources", mc.indexOf("calendar_") < 0 && mc.indexOf("folder_") < 0 && mc.indexOf("mail_draft") > 0)
        check("no tools without sources", L.requestToolDefinitions(null, false, null, true).length === 0)
    }

    property var notes: [{ id: "n1", text: "Likes tea", pinned: true }, { id: "n2", text: "Anna is the boss", pinned: false }, { id: "n3", text: "Briefing at 7", pinned: true }]
    function sys(summary) {
        return L.localSystemPrompt({ language: "Always answer in Deutsch.", assistant: true, tools: true, stamps: true,
                                     notes: L.localPinnedNotes(notes, 2000), summary: L.compactSummarySection(summary) })
    }
    // Messages and tools of a request, through the functions ChatPage and ApiAbstraction use
    function request(prompt, plan) {
        var tools = L.requestToolDefinitions(allTools(), false, null, true)
        var msgs = plan.history.map(function(h) { return { role: h.role, content: h.message } }).concat([{ role: "user", content: prompt }])
        var r = L._api._buildToolLoopRequest("openai", "m", L.filterRoleAlternation(msgs), tools, { systemPrompt: sys(plan.mode === "summary" ? plan.oldSummary : "") })
        return { messages: JSON.stringify(r.messages), tools: JSON.stringify(r.tools), count: r.messages.length }
    }
    function plan(rows, prompt, st, threshold) {
        var history = L.localHistory(L.apiHistoryBefore(rows, -1))
        return L.localPlan(sys(""), history, prompt, { thresholdTokens: threshold, summary: st.summary, summaryUpto: st.upto, toolChars: 0 })
    }
    function isPrefix(a, b) { return b.indexOf(a.substring(0, a.length - 1)) === 0 }

    function testPrefix() {
        var s = sys("")
        console.log("MEASURE economy system prompt, assistant with 2 pinned notes: " + s.length + " chars; assistant without notes: "
                    + L.localSystemPrompt({ language: "Always answer in Deutsch.", assistant: true, tools: true, stamps: true }).length)
        check("pinned notes only, stored order", s.indexOf("Likes tea") > 0 && s.indexOf("Briefing at 7") > s.indexOf("Likes tea") && s.indexOf("Anna") < 0)
        check("normal chat: the language rule only", L.localSystemPrompt({ language: "X." }) === "X.")
        var t0 = 1798000000000
        var rows = []
        var prev = null, ok = true, sameTools = true
        for (var i = 0; i < 6; i++) {
            var text = DateUtils.stampMessage("Question " + i, t0 + i * 3600000)
            rows.push({ role: "user", id: 2 * i + 1, message: text })
            var r = request(text, plan(rows, text, { summary: "", upto: 0 }, 14745))
            if (prev) { ok = ok && isPrefix(prev.messages, r.messages); sameTools = sameTools && prev.tools === r.tools }
            prev = r
            rows.push({ role: "bot", id: 2 * i + 2, message: "🔧 Mail: newest messages\nAnswer " + i })
        }
        check("each request starts with the whole previous one", ok && prev.count === 12, prev.count)
        check("tool definitions identical in every round", sameTools)

        var h = L.localHistory([{ role: "user", id: 1, message: "lost" }, { role: "user", id: 2, message: "a" }, { role: "bot", id: 3, message: "b" }, { role: "user", id: 4, message: "lost too" }])
        check("unanswered messages are left out (the new one must not be dropped)", h.map(function(x) { return x.id }).join() === "2,3")
    }

    // A full window: one summary, then a stable start again until the window is full the next time
    function testSticky() {
        var rows = [], st = { summary: "", upto: 0 }, summaries = [], prev = null, breaks = 0, tooLong = 0
        for (var i = 0; i < 40; i++) {
            var text = "Question " + i + " " + new Array(120).join("word ")
            rows.push({ role: "user", id: 2 * i + 1, message: text })
            var p = plan(rows, text, st, 3000)
            var summarised = p.mode === "summary" && !p.summaryFresh
            if (summarised) {
                summaries.push(i)
                st = { summary: "Summary up to " + p.uptoId, upto: p.uptoId }
                p.oldSummary = st.summary
            }
            var r = request(text, p)
            if (prev && !summarised && !isPrefix(prev.messages, r.messages)) breaks++
            if (L.compactEstimateRequest(sys(st.summary), p.history, text, 0) > 3000) tooLong++
            prev = r
            rows.push({ role: "bot", id: 2 * i + 2, message: "Answer " + i + " " + new Array(60).join("text ") })
        }
        check("the start changes only when a summary is made", breaks === 0, breaks)
        check("no request above the threshold", tooLong === 0, tooLong)
        check("summaries are rare", summaries.length >= 2 && summaries.length <= 8 && summaries.every(function(n, k) { return k === 0 || n - summaries[k - 1] >= 3 }), summaries.join())
        var hist = L.localHistory(L.apiHistoryBefore(rows.concat([{ role: "user", id: 99, message: "x" }]), -1))
        var forced = L.localPlan("", hist, "x", { thresholdTokens: 0, force: true, summary: "", summaryUpto: 0 })
        check("forced after a context error, window unknown", forced.mode === "summary" && forced.history.length <= 5 && forced.history[0].role === "user" && forced.uptoId > 0)
        check("without a threshold nothing is compacted", L.localPlan("", hist, "x", {}).mode === "off")
    }

    function testUnitErrors() {
        var e = L.localUnitError
        check("missing unit", e("org.freedesktop.systemd1.NoSuchUnit", "Unit bmoe-server.service not found.") === "no-unit")
        check("denied by the sandbox", e("org.freedesktop.DBus.Error.AccessDenied", "") === "denied" && e("org.freedesktop.DBus.Error.ServiceUnknown", "org.freedesktop.systemd1") === "denied")
        check("anything else", e("org.freedesktop.DBus.Error.NoReply", "timeout") === "error" && e(undefined, undefined) === "error")
    }

    Component.onCompleted: {
        testStatusRule(); testAlias(); testLimits(); testTools(); testPrefix(); testSticky(); testUnitErrors()
        L.addProviderAlias("dev", "Device", "local", base, "", "", "", 0, "", false)
        status.url = base + "/v1"
        steps = [
            function() { L.checkAliasAvailability("dev", function(ok, s) {
                check("availability without a key: running", ok && s === "running" && L.getAliasAvailability("dev") === "available", s); next() }) },
            function() { status.check(function(s) { check("LocalServerStatus: running", s === "running"); next() }) },
            function() { L.fetchContextWindow("dev", "m", function(t) {
                check("window from /props, the smaller one counts", t === 8192 && L.compactEffectiveWindow(t, L.aliasContextWindow("dev", "m")) === 8192, t); next() }) },
            function() { L.fetchModelsForAlias("dev", function(m) { check("model list", m.length === 1 && m[0] === "Bienenelfe-Mini-Q6_K.gguf"); next() }, function(e) { check("model list", false, e); next() }) },
            function() { check("LocalServerStatus: model name", status.modelName === "Bienenelfe-Mini-Q6_K.gguf", status.modelName); next() },
            function() { L.generateContent("dev", "m", "hi", [], function(r) { check("chat without tools or key", r === "Hello", r); next() }, function(e) { check("chat", false, e); next() }, null, { systemPrompt: "S" }) },
            function() { L.generateContent("dev", "m", "hi", [], function() { next() }, function(e) { check("chat with tools", false, e); next() }, null,
                                           { systemPrompt: "S", assistant: allTools(), compactTools: true }) },
            function() { http("GET", "/requests", null, function(t) {
                var r = JSON.parse(t)
                check("no Authorization header", r.length === 2 && r[0].auth === null && r[1].auth === null)
                check("compact tools are what is sent", JSON.stringify(JSON.parse(r[1].body).tools) === JSON.stringify(L.requestToolDefinitions(allTools(), false, null, true)))
                next() }) },
            function() { http("POST", "/mode", "503", function() { L.checkAliasAvailability("dev", function(ok, s) {
                check("availability: loading", !ok && s === "loading" && L.getAliasAvailability("dev") === "loading", s); next() }) }) },
            function() { http("POST", "/mode", "silent", function() { status.check(function(s) {
                check("no answer in time: loading, marked", s === "loading" && status.noAnswer); next() }) }) },
            function() {
                L.updateProviderAlias("dev", "Device", "http://127.0.0.1:1/v1", "", "", undefined, "", false)
                status.url = "http://127.0.0.1:1/v1"
                status.check(function(s) { check("LocalServerStatus: off", s === "off" && status.modelName === "" && !status.noAnswer, s); next() }) },
            function() { L.checkAliasAvailability("dev", function(ok, s) {
                check("availability: off, not no_key", !ok && s === "off" && L.getAliasAvailability("dev") === "off", s); next() }) },
            function() { L.fetchModelsForAlias("dev", function() { check("server off: error, list kept", false); next() },
                                               function() { check("server off: error, list kept", L.getAliasModels("dev").length === 1); next() }) }
        ]
        next()
    }
}
