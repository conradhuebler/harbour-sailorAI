// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Headless end-to-end check of LLMApi.fetchContextWindow against mock_provider_server.py. Claude Generated
import QtQuick
import "../../qml/js/LLMApi.js" as L
Item {
    property int fails: 0
    // Port of mock_provider_server.py, passed by scripts/run-tests.sh as "-- --port N"
    property int port: { var a = Qt.application.arguments; var i = a.indexOf("--port"); return i >= 0 ? parseInt(a[i + 1]) : 18765 }
    property var steps: []
    property var laterFn: null
    Timer { id: later; repeat: false; onTriggered: laterFn() }
    function check(name, cond, info) {
        if (!cond) fails++
        console.log((cond ? "PASS " : "FAIL ") + name + (info !== undefined ? "  [" + info + "]" : ""))
    }
    function next() {
        if (steps.length === 0) { console.log("RESULT: " + fails + " failures"); Qt.quit(); return }
        var s = steps.shift(); s()
    }
    Timer { interval: 30000; running: true; onTriggered: { console.log("FAIL overall timeout"); Qt.quit() } }
    Component.onCompleted: {
        var base = "http://127.0.0.1:" + port
        L.addProviderAlias("loc", "Local", "ollama", base, "", "", "", 10000, "", false)
        L.addProviderAlias("cloudkey", "Local with key", "ollama", base, "secret-key", "", "", 10000, "", false)
        L.addProviderAlias("oai", "OAI", "openai", base + "/v1", "dummy", "", "", 10000, "", false)
        L.addProviderAlias("gm", "Gem", "gemini", base + "/gm/models", "gkey", "", "", 10000, "", false)
        L.addProviderAlias("an", "Ant", "anthropic", base + "/an/v1", "akey", "", "", 10000, "", false)
        // ---- provider "Context window" setting (decision of Dec 21, 2026) ----
        check("new alias without window -> Automatic (0)", L.getAliasContextWindow("loc") === 0 && L.aliasContextWindow("loc") === 0)
        L.addProviderAlias("man", "Manual", "openai", base + "/v1", "k", "", "", 10000, "", false, 200000)
        check("create with window: stored and resolved", L.getProviderAlias("man").contextWindow === 200000 && L.aliasContextWindow("man") === 200000)
        L.updateProviderAlias("man", "Manual", base + "/v1", "k", "", 10000, "", false, 4000)
        check("update to 4000", L.aliasContextWindow("man") === 4000)
        L.updateProviderAlias("man", "Manual", base + "/v1", "k", "", 10000, "", false)
        check("update without the argument keeps it", L.aliasContextWindow("man") === 4000)
        var saved = L.saveProviderAliases()
        check("saved JSON carries contextWindow", JSON.parse(saved).man.contextWindow === 4000)
        L.updateProviderAlias("man", "Manual", base + "/v1", "k", "", 10000, "", false, 0)
        check("update to 0 -> Automatic", L.aliasContextWindow("man") === 0)
        L.loadProviderAliases(saved)
        check("load restores 4000", L.aliasContextWindow("man") === 4000)
        L.loadProviderAliases(JSON.stringify({ old: { name: "Old", type: "openai", url: base + "/v1", api_key: "k" } }))
        check("old saved alias without the field -> 0", L.getProviderAlias("old").contextWindow === 0 && L.aliasContextWindow("old") === 0)
        L.setAliasContextWindow("old", "1,048,576")
        check("setter accepts thousands separators", L.aliasContextWindow("old") === 1048576)
        check("unknown alias -> 0", L.aliasContextWindow("nope") === 0)
        check("effective: manual 4000 with unknown report", L.compactThresholdForWindow(L.compactEffectiveWindow(L.cachedContextWindow("man", "m").tokens, L.aliasContextWindow("man"))) === 3600)
        // ---- per-model override (decision of Dec 21, 2026: provider value = default) ----
        L.addProviderAlias("pm", "PerModel", "openai", base + "/v1", "k", "", "", 10000, "", false, 100000)
        check("new alias has an empty override map", JSON.stringify(L.getProviderAlias("pm").modelContextWindows) === "{}")
        check("no override: model gets provider default", L.getModelContextWindow("pm", "a") === 100000 && L.aliasContextWindow("pm", "a") === 100000)
        check("no override: override getter 0", L.getModelContextWindowOverride("pm", "a") === 0)
        check("set override", L.setModelContextWindow("pm", "a", 4000) === true)
        check("override wins over default", L.getModelContextWindow("pm", "a") === 4000 && L.aliasContextWindow("pm", "a") === 4000)
        check("override getter", L.getModelContextWindowOverride("pm", "a") === 4000)
        check("other model keeps default", L.aliasContextWindow("pm", "b") === 100000)
        check("no model -> provider default", L.aliasContextWindow("pm") === 100000 && L.aliasContextWindow("pm", "") === 100000)
        check("effective: override 4000, unknown report -> threshold 3600", L.compactThresholdForWindow(L.compactEffectiveWindow(0, L.aliasContextWindow("pm", "a"))) === 3600)
        check("effective: override 4000, report 1048576 -> 4000", L.compactEffectiveWindow(1048576, L.aliasContextWindow("pm", "a")) === 4000)
        check("effective: default 100000, report 32768 -> 32768", L.compactEffectiveWindow(32768, L.aliasContextWindow("pm", "b")) === 32768)
        L.updateProviderAlias("pm", "PerModel2", base + "/v1", "k", "", 10000, "", false, 0)
        check("updateAlias keeps the map; default now Automatic", L.aliasContextWindow("pm", "a") === 4000 && L.aliasContextWindow("pm", "b") === 0)
        check("effective: none known -> 0", L.compactEffectiveWindow(0, L.aliasContextWindow("pm", "b")) === 0)
        check("effective: auto only -> auto", L.compactEffectiveWindow(131072, L.aliasContextWindow("pm", "b")) === 131072)
        L.updateProviderAlias("pm", "PerModel2", base + "/v1", "k", "", 10000, "", false, 100000)
        L.setModelContextWindow("pm", "big", "1,048,576")
        var savedPm = L.saveProviderAliases()
        var pj = JSON.parse(savedPm).pm
        check("saved JSON carries the map", pj.modelContextWindows.a === 4000 && pj.modelContextWindows.big === 1048576 && pj.contextWindow === 100000, JSON.stringify(pj.modelContextWindows))
        check("set 0 removes", L.setModelContextWindow("pm", "a", 0) && L.getModelContextWindowOverride("pm", "a") === 0 && !L.getProviderAlias("pm").modelContextWindows.hasOwnProperty("a") && L.aliasContextWindow("pm", "a") === 100000)
        L.setModelContextWindow("pm", "big", "")
        check("set empty removes", !L.getProviderAlias("pm").modelContextWindows.hasOwnProperty("big"))
        L.loadProviderAliases(savedPm)
        check("JSON round trip restores overrides", L.aliasContextWindow("pm", "a") === 4000 && L.aliasContextWindow("pm", "big") === 1048576 && L.aliasContextWindow("pm", "c") === 100000)
        L.loadProviderAliases(JSON.stringify({ old2: { name: "Old2", type: "openai", url: base + "/v1", api_key: "k", contextWindow: 8000 } }))
        check("old alias without map loads: default applies, map empty", L.aliasContextWindow("old2", "x") === 8000 && JSON.stringify(L.getProviderAlias("old2").modelContextWindows) === "{}")
        L.loadProviderAliases(JSON.stringify({ bad: { name: "Bad", type: "openai", url: base + "/v1", api_key: "k", modelContextWindows: { m1: "x", m2: -5, m3: 2000 } } }))
        check("invalid map entries dropped on load", JSON.stringify(L.getProviderAlias("bad").modelContextWindows) === JSON.stringify({ m3: 2000 }))
        check("unknown alias / no model: setter false, getters 0", !L.setModelContextWindow("nope", "m", 5) && !L.setModelContextWindow("pm", "", 5) && L.getModelContextWindow("nope", "m") === 0 && L.getModelContextWindowOverride("nope", "m") === 0)
        check("model named like an Object property is no override", L.getModelContextWindowOverride("pm", "toString") === 0 && L.aliasContextWindow("pm", "toString") === 100000)
        check("cloud host detection ollama.com", L._isOllamaCloudUrl("https://ollama.com") && L._isOllamaCloudUrl("https://api.ollama.com/x"))
        check("cloud host detection local", !L._isOllamaCloudUrl(base) && !L._isOllamaCloudUrl("http://myollama.com.example:11434") && !L._isOllamaCloudUrl("http://notollama.com"))
        steps = [
            function() { L.fetchContextWindow("loc", "local-numctx", function(t, src) {
                check("local ollama: num_ctx from parameters, not model_info", t === 8192, t + " " + src); next() }) },
            function() { L.fetchContextWindow("loc", "local-numctx", function(t, src) {
                check("cached result, synchronous", t === 8192 && src.indexOf("cached") >= 0, src); next() }) },
            function() { L.fetchContextWindow("loc", "local-nonumctx", function(t, src) {
                check("local ollama without num_ctx -> unknown", t === 0, src); next() }) },
            function() { L.fetchContextWindow("loc", "err500", function(t, src) {
                check("HTTP 500 -> unknown", t === 0 && src.indexOf("HTTP 500") >= 0, src); next() }) },
            function() { L.fetchContextWindow("loc", "missing", function(t, src) {
                check("HTTP 404 -> unknown", t === 0, src); next() }) },
            function() { var c = L.cachedContextWindow("loc", "err500");
                check("failure cached as unknown (known, 0)", c.known && c.tokens === 0); next() },
            function() {
                // no answer: xhr.timeout is not honoured by qml6, so the stale guard ends it on the next call
                var t0 = Date.now()
                var firstDone = false
                L._api.fetchContextWindow("loc", "slow", function(t, src) {
                    firstDone = true
                    check("hung request -> unknown for the waiting caller", t === 0 && src.indexOf("no answer") >= 0, src + " after " + (Date.now() - t0) + " ms")
                }, { timeout: 500 })
                laterFn = function() {
                    L.fetchContextWindow("loc", "slow", function(t, src) {
                        check("second caller after stale: unknown, cached", firstDone && t === 0 && src.indexOf("cached") >= 0, src)
                        laterFn = function() { next() }   // let the late server answer arrive: it must not call back again
                        later.interval = 2500; later.start()
                    })
                }
                later.interval = 1200; later.start()
            },
            function() { L.fetchContextWindow("cloudkey", "local-numctx", function(t, src) {
                check("alias with key: num_ctx too (host not ollama.com)", t === 8192, src); next() }) },
            function() {
                // two callers while the request is in flight: one request, both called back
                var n = 0
                var both = function(t) { n++; if (n === 2) { check("in-flight queue: both callers get 8192", t === 8192); next() } }
                L.fetchContextWindow("cloudkey", "slowq", both)
                check("pending visible", L.cachedContextWindow("cloudkey", "slowq").pending)
                L.fetchContextWindow("cloudkey", "slowq", both)
            },
            function() { L.fetchModelsForAlias("oai", function(models) {
                check("openai model list fetched", models.length === 2, JSON.stringify(models))
                var lc = L.cachedContextWindow("oai", "with-ctx")
                check("cache read sees the model-list window before any lookup (dialog)", lc.known && lc.tokens === 32768, JSON.stringify(lc))
                L.fetchContextWindow("oai", "with-ctx", function(t, src) {
                    check("openai-compatible: window from the model list entry", t === 32768, src)
                    L.fetchContextWindow("oai", "gwdg-like", function(t2, src2) {
                        check("openai-compatible without field (GWDG shape) -> unknown, no request", t2 === 0, src2); next() })
                }) }, function(e) { check("openai model list", false, e); next() }) },
            function() { L.fetchContextWindow("gm", "gemini-x", function(t, src) {
                check("gemini models/{model} inputTokenLimit (mock shape)", t === 1048576, src); next() }) },
            function() { L.fetchContextWindow("an", "claude-x", function(t, src) {
                check("anthropic /models/{id} max_input_tokens (mock shape)", t === 200000, src); next() }) }
        ]
        next()
    }
}
