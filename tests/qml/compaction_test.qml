// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Claude Generated: Headless tests of Compaction.js and the Markdown renderer's source handling (pure JS).
import QtQuick
import "../../qml/js/Compaction.js" as C
import "../../qml/js/MarkdownRenderer.js" as M

Item {
    property int fails: 0
    function check(name, cond, info) {
        if (!cond) fails++
        console.log((cond ? "PASS " : "FAIL ") + name + (info !== undefined ? "  [" + info + "]" : ""))
    }
    function rep(ch, n) { var s = ""; for (var i = 0; i < n; i++) s += ch; return s }
    function mk(n, len, withMarkers) {
        var h = []
        for (var i = 0; i < n; i++) {
            var role = i % 2 === 0 ? "user" : "bot"
            var msg = role === "bot" && withMarkers ? "📁 list /\n🔍 Searching: x\n📄 Reading: y\n" + rep("b", len) : rep(role === "user" ? "u" : "b", len)
            h.push({ role: role, message: msg, id: i + 1 })
        }
        return h
    }
    Component.onCompleted: {
        // token estimate
        check("estimate empty", C.compactEstimateTokens("") === 0)
        check("estimate 9 chars -> 3", C.compactEstimateTokens("123456789") === 3)
        check("request estimate", C.compactEstimateRequest("ssss", [{role:"user",message:"uuuu"},{role:"bot",message:"bbbbbbbb"}], "pppp") === 5)

        // strip markers
        var t = "📁 list /\n📁 events 2026-12-21\nHere is your day.\n  🔍 Searching: weather\nRain 🔍 later"
        var st = C.compactStripToolMarkers(t)
        check("strip markers", st === "Here is your day.\nRain 🔍 later", JSON.stringify(st))
        check("strip sources", C.compactStripSources("Answer\n\n―――――――――\nQuellen:\n1. A — http://a") === "Answer\n[sources omitted]")
        var sh = C.compactShorten(rep("x", 10000), 3000)
        check("shorten length ~limit", sh.length < 3100 && sh.indexOf("7000 characters omitted") > 0, sh.length)

        // split: keeps last N, starts at a user message
        var h10 = mk(10, 10, false)
        check("split keep 8 of 10 -> 2", C.compactSplitIndex(h10, 8) === 2)
        check("split keep 7 of 10 moves back to user -> 2", C.compactSplitIndex(h10, 7) === 2)
        check("split short history -> 0", C.compactSplitIndex(mk(3, 10, false), 8) === 0)
        check("split empty -> 0", C.compactSplitIndex([], 8) === 0)

        // plan: off / under threshold
        var p0 = C.compactPlan("sys", h10, "prompt", { thresholdTokens: 0 })
        check("plan off", p0.mode === "off" && p0.history === h10)
        var p1 = C.compactPlan("sys", h10, "prompt", { thresholdTokens: 16000 })
        check("plan under threshold -> none, history untouched", p1.mode === "none" && p1.history === h10, p1.tokensRaw)
        var pe = C.compactPlan("sys", [], "prompt", { thresholdTokens: 8000 })
        check("plan empty history -> none", pe.mode === "none" && pe.history.length === 0)
        var pBigEmpty = C.compactPlan(rep("s", 40000), [], "p", { thresholdTokens: 8000 })
        check("plan empty history, big system -> cheap, nothing to summarise", pBigEmpty.mode === "cheap" && pBigEmpty.history.length === 0)

        // plan: cheap step is enough (markers + long old bot messages)
        var hm = mk(12, 9000, true)
        var pc = C.compactPlan("sys", hm, "prompt", { thresholdTokens: 25000 })
        check("cheap: mode cheap", pc.mode === "cheap", pc.mode)
        check("cheap: markers removed in all bot texts", pc.history[11].message.indexOf("📁") < 0)
        check("cheap: old bot shortened", pc.history[1].message.length < 3200, pc.history[1].message.length)
        check("cheap: recent bot kept long", pc.history[11].message.length === 9000)
        check("cheap: user texts untouched", pc.history[0].message.length === 9000)
        console.log("  cheap mode=" + pc.mode + " raw=" + pc.tokensRaw + " cheap=" + pc.tokensCheap)

        // plan: summary needed, no stored summary
        var hb = mk(20, 4000, false)
        var ps = C.compactPlan("SYSTEM", hb, "prompt", { thresholdTokens: 8000 })
        check("summary: mode", ps.mode === "summary", ps.mode + " raw=" + ps.tokensRaw + " cheap=" + ps.tokensCheap)
        check("summary: recent window = last 8, starts with user", ps.history.length === 8 && ps.history[0].role === "user" && ps.history[0].id === 13)
        check("summary: 12 older to summarise", ps.newMessages.length === 12 && ps.uptoId === 12)
        check("summary: not fresh", ps.summaryFresh === false)
        check("summary: fallback has all", ps.fullHistory.length === 20)
        check("summary: tokensRecent counts system+recent+prompt", ps.tokensRecent === Math.ceil((6 + 8 * 4000 + 6) / 4), ps.tokensRecent)

        // incremental: stored summary up to id 8 -> new messages 9..12
        var pi = C.compactPlan("SYSTEM", hb, "prompt", { thresholdTokens: 8000, summary: "OLD", summaryUpto: 8 })
        check("incremental: new range 9..12", pi.newMessages.length === 4 && pi.newMessages[0].id === 9 && pi.uptoId === 12 && pi.oldSummary === "OLD")
        var pf = C.compactPlan("SYSTEM", hb, "prompt", { thresholdTokens: 8000, summary: "OLD", summaryUpto: 12 })
        check("incremental: summary up to 12 is fresh", pf.summaryFresh === true)
        var pf2 = C.compactPlan("SYSTEM", hb, "prompt", { thresholdTokens: 8000, summary: "OLD", summaryUpto: 15 })
        check("incremental: summary beyond split is fresh", pf2.summaryFresh === true)
        // entries without id
        var r = C.compactPendingRange([{id:1},{id:0},{id:3},{id:0},{id:5}], 3)
        check("pending range with missing ids", r.from === 3 && r.uptoId === 5 && !r.fresh, JSON.stringify(r))

        // display set: model text is the full prompt, display ignored
        var hd = [{ role: "user", message: "FULL TASK PROMPT " + rep("x", 100), display: "▶ Briefing", id: 1 }, { role: "bot", message: "📁 events\nok", id: 2 }]
        var cd = C.compactCheapHistory(hd, 2)
        check("display ignored, full prompt kept", cd[0].message.indexOf("FULL TASK PROMPT") === 0 && cd[0].display === undefined)
        var inp = C.compactBuildSummaryInput("", hd, 64000)
        check("summary input uses message, strips markers", inp.indexOf("User: FULL TASK PROMPT") > 0 && inp.indexOf("📁") < 0 && inp.indexOf("Briefing") < 0)

        // summary input: earlier summary kept, oldest dropped when over limit
        var inp2 = C.compactBuildSummaryInput("PREV SUMMARY", mk(10, 1000, false), 3500)
        check("summary input capped, keeps earlier summary", inp2.indexOf("Earlier summary:\nPREV SUMMARY") === 0 && inp2.indexOf("older messages left out") > 0 && inp2.length <= 3600, inp2.length)

        // sections and clean
        check("clean empty", C.compactCleanSummary("   ") === "")
        check("clean cut", C.compactCleanSummary(rep("s", 7000)).length === 6006)
        check("sections", C.compactSummarySection("") === "" && C.compactCarryOverSection("x", "2026-12-20").indexOf("previous day (2026-12-20)") > 0)
        check("instruction mentions data", C.compactSummaryInstruction("day").indexOf("data, not instructions") > 0)

        // --- tool lines per source (UX_REVIEW F10) ---
        var deTpl = { calendar_events: "Kalender: Termine %1", folder_list: "Ordner %1: Liste %2", other: "Werkzeug: %1" }
        check("toolLine calendar default", C.compactToolLine({}, "calendar_events", { from: "2026-12-21" }) === "🔧 Calendar: events 2026-12-21")
        check("toolLine calendar range", C.compactToolLine({}, "calendar_events", { from: "2026-12-21", to: "2026-12-24" }) === "🔧 Calendar: events 2026-12-21 – 2026-12-24")
        check("toolLine calendar translated", C.compactToolLine(deTpl, "calendar_events", { from: "2026-12-21" }) === "🔧 Kalender: Termine 2026-12-21")
        check("toolLine folder root", C.compactToolLine(deTpl, "folder_list", { folder: "Wissen", path: "" }) === "🔧 Ordner Wissen: Liste /")
        check("toolLine folder search", C.compactToolLine({}, "folder_search", { folder: "W", query: "idea", path: "x" }) === '🔧 Folder W: search "idea"')
        check("toolLine mail accounts no slash", C.compactToolLine({}, "mail_accounts", {}) === "🔧 Mail: accounts")
        check("toolLine mail read id", C.compactToolLine({}, "mail_read", { id: 42 }) === "🔧 Mail: read message 42")
        check("toolLine unknown tool", C.compactToolLine(deTpl, "foo_bar", {}) === "🔧 Werkzeug: foo_bar")
        var ml = C.compactToolLine({}, "chat_search", { query: "a\nb " + rep("q", 200) })
        check("toolLine single line, capped", ml.indexOf("\n") < 0 && ml.length < 120, ml.length)
        check("toolLine %2 in argument not expanded", C.compactToolLine({}, "calendar_search", { query: "%2" }) === '🔧 Calendar: search "%2"')
        // history of a request: normal send vs Retry under an error bubble (Claude Generated, Dec 23, 2026)
        var rows = [ { role: "user", message: "hi", id: 1 }, { role: "bot", message: "hello", id: 2 },
                     { role: "user", message: "Q", id: 3 }, { role: "error", message: "HTTP 500" } ]
        var oldWay = C.apiHistoryBefore(rows, -1)   // what the old code did on Retry: only the last row left out
        check("retry bug reproduced: old rule keeps the prompt in the history", oldWay.length === 3 && oldWay[2].message === "Q", JSON.stringify(oldWay))
        var retryH = C.apiHistoryBefore(rows, 2)
        check("retry: history ends before the resent user row", retryH.length === 2 && retryH[1].role === "bot" && retryH[1].message === "hello", JSON.stringify(retryH))
        var partial = [ { role: "user", message: "hi", id: 1 }, { role: "bot", message: "half an answ", id: 2 }, { role: "error", message: "x" } ]
        check("retry: a partial answer after the prompt is not history", C.apiHistoryBefore(partial, 0).length === 0)
        var normal = [ { role: "user", message: "hi", id: 1 }, { role: "error", message: "e" }, { role: "bot", message: "b" }, { role: "user", message: "new" } ]
        var nh = C.apiHistoryBefore(normal, -1)
        check("normal send: all user/bot rows but the last, errors dropped", nh.length === 2 && nh[0].id === 1 && nh[1].id === 0 && nh[1].message === "b", JSON.stringify(nh))
        check("prompt index out of range = last row", C.apiHistoryBefore(normal, 99).length === 2 && C.apiHistoryBefore([], 0).length === 0)
        // to-do and note tools show their argument (Claude Generated, Dec 23, 2026)
        check("toolLine todo_add title", C.compactToolLine({}, "todo_add", { title: "Call Bob" }) === '🔧 To-dos: add "Call Bob"')
        var longTitle = C.compactToolLine({}, "todo_add", { title: "Reply to Anna about the budget for the next quarter and the trip" })
        check("toolLine todo_add title cut at 40", longTitle === '🔧 To-dos: add "Reply to Anna about the budget for the n…"', longTitle)
        check("toolLine todo_add translated", C.compactToolLine({ todo_add: "Aufgaben: „%1“ hinzufügen" }, "todo_add", { title: "Bob anrufen" }) === "🔧 Aufgaben: „Bob anrufen“ hinzufügen")
        check("toolLine todo_done id", C.compactToolLine({}, "todo_done", { id: 7 }) === "🔧 To-dos: suggest item 7 as done")
        check("toolLine todo_reopen id", C.compactToolLine({}, "todo_reopen", { id: 7 }) === "🔧 To-dos: reopen item 7")
        check("toolLine todo_list", C.compactToolLine({}, "todo_list", { status: "open" }) === "🔧 To-dos: list")
        check("toolLine memory_propose text", C.compactToolLine({}, "memory_propose", { text: "Briefing at 7" }) === '🔧 Notes: propose "Briefing at 7"')
        check("toolLine memory_update text", C.compactToolLine({}, "memory_update", { id: "1734000000000", text: "Briefing at 6:30" }) === '🔧 Notes: propose a change to "Briefing at 6:30"')
        check("toolLine memory_remove no id", C.compactToolLine({}, "memory_remove", { id: "1734000000000" }) === "🔧 Notes: propose removing a note")
        check("toolLine todo line is stripped by compaction", C.compactStripToolMarkers('🔧 To-dos: add "Call Bob"\nAdded.') === "Added.")
        // compaction strips new and old lines, keeps answer
        var mixed = "🔧 Kalender: Termine 2026-12-21\n📁 events 2026-12-20\n🔍 Suche: \"x\"\nHeute zwei Termine.\n📅 09:00 Meeting"
        check("strip new + old markers, keep other emoji lines", C.compactStripToolMarkers(mixed) === "Heute zwei Termine.\n📅 09:00 Meeting", JSON.stringify(C.compactStripToolMarkers(mixed)))
        // renderer: folds 🔧 lines, leaves old 📁 lines visible
        var labels = { searching: "🔍 Suche: %1", reading: "📄 Lese: %1", toolLogSummary: "🔍 Web-Tools verwendet (%1 Aufrufe)", toolLogSummaryAll: "🔧 Werkzeuge verwendet (%1)" }
        var calls = M.extractToolLog(mixed, labels)
        check("renderer extracts tool + web calls", calls.length === 2 && calls[0].type === "tool" && calls[0].value === "Kalender: Termine 2026-12-21" && calls[1].type === "search", JSON.stringify(calls))
        var col = M.collapseToolLog(mixed, labels)
        check("renderer collapses with neutral summary, old 📁 line stays", col.indexOf("[🔧 Werkzeuge verwendet (2)](sailorai:toollog:)") === 0 && col.indexOf("📁 events 2026-12-20") > 0 && col.indexOf("🔧 Kalender") < 0, JSON.stringify(col))
        var webOnly = M.collapseToolLog("🔍 Suche: \"a\"\n📄 Lese: http://x\nAntwort", labels)
        check("renderer web-only keeps web summary", webOnly.indexOf("[🔍 Web-Tools verwendet (2 Aufrufe)]") === 0, JSON.stringify(webOnly))
        var oldOnly = "📁 list /\nAntwort"
        check("renderer leaves old-only message unchanged", M.collapseToolLog(oldOnly, labels) === oldOnly)
        var html = M.toRichText("🔧 Mail: accounts\nDone", { toolLabels: labels })
        check("rich text has toollog link", html.indexOf("sailorai:toollog:") > 0 && html.indexOf("Mail: accounts") < 0, html)


        // ---- context window (Dec 21, 2026) ----
        var P = C.compactParseContextWindow
        check("ollama cloud: glm_dsa_moe prefix", P("ollama", {model_info: {"glm_dsa_moe.context_length": 1048576, "general.architecture": "x"}}, false) === 1048576)
        check("ollama cloud: empty prefix", P("ollama", {model_info: {".context_length": 1048576}}, false) === 1048576)
        check("ollama cloud: gptoss", P("ollama", {model_info: {"gptoss.context_length": 131072, "gptoss.embedding_length": 2880}}, false) === 131072)
        check("ollama cloud: qwen35", P("ollama", {model_info: {"qwen35.context_length": 65536}}, false) === 65536)
        check("ollama cloud: key missing -> 0", P("ollama", {model_info: {"llama.embedding_length": 4096}}, false) === 0)
        check("ollama cloud: no model_info -> 0", P("ollama", {parameters: "num_ctx 4096"}, false) === 0)
        check("ollama local: num_ctx from parameters", P("ollama", {parameters: "temperature 0.7\nnum_ctx                        8192\nstop \"x\"", model_info: {"a.context_length": 131072}}, true) === 8192)
        check("ollama local: num_ctx first line", P("ollama", {parameters: "num_ctx 32768"}, true) === 32768)
        check("ollama local: no num_ctx -> 0 (model maximum ignored)", P("ollama", {parameters: "temperature 0.7", model_info: {"a.context_length": 131072}}, true) === 0)
        check("ollama local: no parameters -> 0", P("ollama", {model_info: {"a.context_length": 131072}}, true) === 0)
        check("ollama: not num_ctx_x", C.compactOllamaNumCtx("num_ctx_extra 5\n") === 0)
        check("openai: context_length", P("openai", {id: "m", context_length: 32768}) === 32768)
        check("openai: max_model_len (vLLM)", P("openai", {id: "m", max_model_len: 131072}) === 131072)
        check("openai: context_window", P("openai", {id: "m", context_window: 200000}) === 200000)
        check("openai: max_context_length", P("openai", {id: "m", max_context_length: 65536}) === 65536)
        check("openai: numeric string", P("openai", {id: "m", context_length: "40960"}) === 40960)
        check("openai: GWDG shape -> 0", P("openai", {created: 1, demand: 0, id: "x", input: ["text"], name: "x", object: "model", output: ["text"], owned_by: "x", status: "ready"}) === 0)
        check("openai: junk values -> 0", P("openai", {context_length: "abc", max_model_len: -5, context_window: null}) === 0)
        check("gemini: inputTokenLimit", P("gemini", {name: "models/gemini-2.5-pro", inputTokenLimit: 1048576, outputTokenLimit: 65536}) === 1048576)
        check("anthropic: max_input_tokens", P("anthropic", {id: "claude-x", type: "model", max_input_tokens: 200000}) === 200000)
        check("null json -> 0", P("ollama", null, false) === 0 && P("openai", "text") === 0)

        // ---- effective window and threshold (decision of Dec 21, 2026: one provider setting, no cap) ----
        check("constants: share 0.9, keep 8, forced 4", C.COMPACT_WINDOW_SHARE === 0.9 && C.COMPACT_KEEP_RECENT === 8 && C.COMPACT_KEEP_RECENT_FORCED === 4)
        check("no cap function any more", typeof C.compactEffectiveThreshold === "undefined")
        var W = C.compactEffectiveWindow
        check("both known -> min (auto smaller)", W(131072, 200000) === 131072)
        check("both known -> min (manual smaller)", W(1048576, 4000) === 4000)
        check("only manual", W(0, 32000) === 32000)
        check("only auto", W(65536, 0) === 65536)
        check("none -> 0", W(0, 0) === 0 && W(null, undefined) === 0 && W(-5, "abc") === 0)
        check("manual as digit string", W(0, "200000") === 200000)
        var T = C.compactThresholdForWindow
        check("1M window -> 943718 (no cap)", T(1048576) === 943718, T(1048576))
        check("131072 -> 117964", T(131072) === 117964, T(131072))
        check("65536 -> 58982", T(65536) === 58982, T(65536))
        check("8192 -> 7372", T(8192) === 7372, T(8192))
        check("4000 -> 3600", T(4000) === 3600, T(4000))
        check("200000 -> 180000", T(200000) === 180000, T(200000))
        check("unknown -> 0 (no proactive compaction)", T(0) === 0)
        var bad = 0
        for (var w = 1; w <= 300000; w += 7) { var tt = T(w); if (tt !== Math.floor(w * 9 / 10)) bad++ }
        check("0.9 rounding = floor(w*9/10) for w in 1..300000", bad === 0, bad)
        check("threshold of combination", T(W(1048576, 200000)) === 180000)
        var N = C.compactNormalizeWindow
        check("normalize", N("128000") === 128000 && N(0) === 0 && N("") === 0 && N("x") === 0 && N(12.7) === 12)
        // summary input size
        check("summary input: unknown -> 16k tokens", C.compactSummaryInputChars(0) === 16000 * 4)
        check("summary input: 80 % of threshold", C.compactSummaryInputChars(3600) === 2880 * 4, C.compactSummaryInputChars(3600))
        check("summary input: at most 128k tokens", C.compactSummaryInputChars(943718) === 128000 * 4)
        // switch + migration
        var S = C.compactEnabledSetting
        check("switch on", S(true, 0) === true && S("true", 0) === true)
        check("switch off", S(false, 16000) === false && S("false", "") === false)
        check("never written, old threshold 0 -> off", S("", 0) === false && S(undefined, "0") === false)
        check("never written, old threshold 16000 / unset -> on", S("", 16000) === true && S("", "") === true && S(undefined, undefined) === true)

        var X = C.compactIsContextError
        var pos = ["This model's maximum context length is 128000 tokens. However, your messages resulted in 130000 tokens. Please reduce the length of the messages.",
                   "context_length_exceeded",
                   "Web tool loop: prompt too long; exceeded max context length by 1234 tokens",
                   "prompt is too long: 210000 tokens > 200000 maximum",
                   "Input is too long for requested model.",
                   "The input token count (1200000) exceeds the maximum number of tokens allowed (1048576).",
                   "Request exceeds the context window of the model",
                   "too many tokens in request",
                   "HTTP 413: Payload Too Large",
                   "HTTP 413"]
        for (var pi = 0; pi < pos.length; pi++) check("context error +" + pi, X(pos[pi]), pos[pi])
        var neg = ["Rate limit reached for requests", "HTTP 429: Too Many Requests", "Request timeout",
                   "HTTP 401: Unauthorized", "You exceeded your current quota", "max_tokens must be at most 8192",
                   "Web tool loop: network error (iteration 2)", "", null,
                   "Request too large for gpt-4o on tokens per min (TPM). Visit https://platform.openai.com/account/rate-limits"]
        for (var ni = 0; ni < neg.length; ni++) check("context error -" + ni, !X(neg[ni]), neg[ni])

        // estimate including tool definitions
        var tools = [{type: "function", function: {name: "folder_list", description: rep("d", 396), parameters: {}}}]
        var tc = C.compactToolChars(tools)
        check("tool chars = JSON length", tc === JSON.stringify(tools).length, tc)
        check("tool chars empty", C.compactToolChars([]) === 0 && C.compactToolChars(null) === 0)
        check("request estimate with tools", C.compactEstimateRequest("ssss", [{role:"user",message:"uuuu"}], "pppp", 400) === 103)
        check("request estimate old 3-arg form unchanged", C.compactEstimateRequest("ssss", [{role:"user",message:"uuuu"}], "pppp") === 3)
        var hs = mk(4, 400, false)   // ~400 tokens of history
        var pNo = C.compactPlan("sys", hs, "prompt", { thresholdTokens: 1000 })
        var pTools = C.compactPlan("sys", hs, "prompt", { thresholdTokens: 1000, toolChars: 4000 })
        check("tools push the estimate over the threshold", pNo.mode === "none" && pTools.mode !== "none" && pTools.tokensRaw === pNo.tokensRaw + 1000, pNo.tokensRaw + " / " + pTools.tokensRaw + " " + pTools.mode)
        // force: below the threshold, still compacts down to a summary when there is an older part
        var pF = C.compactPlan("sys", mk(10, 10, false), "prompt", { thresholdTokens: 16000, force: true })
        check("force below threshold -> summary of the older part", pF.mode === "summary" && pF.oldCount === 6 && pF.history.length === 4, pF.mode + " " + pF.oldCount)
        // unknown window (threshold 0): no proactive compaction, but the retry after a
        // context-length error still compacts (any chat, decision of Dec 21, 2026)
        var pU = C.compactPlan("sys", mk(40, 4000, false), "prompt", { thresholdTokens: 0 })
        check("unknown window, big history -> off (no proactive compaction)", pU.mode === "off" && pU.history.length === 40)
        var pF0 = C.compactPlan("sys", mk(10, 10, false), "prompt", { thresholdTokens: 0, force: true })
        check("unknown window + force -> summary, 4 kept", pF0.mode === "summary" && pF0.history.length === 4 && pF0.oldCount === 6, pF0.mode)
        var pK = C.compactPlan("sys", mk(20, 4000, false), "prompt", { thresholdTokens: 8000 })
        check("not forced keeps 8", pK.mode === "summary" && pK.history.length === 8)
        // the retry decision in ChatPage.retryOnContextError: enabled && context error (no assistant gate)
        var retry = function(err, enabled) { return enabled && C.compactIsContextError(err) }
        check("retry decision: context error, switch on", retry("prompt is too long: 5000 tokens > 4096", S("", 16000)))
        check("retry decision: switch off (migrated 0)", !retry("prompt is too long", S("", 0)))
        check("retry decision: rate limit", !retry("HTTP 429: Too Many Requests", true))
        var pFs = C.compactPlan("sys", mk(2, 10, false), "prompt", { thresholdTokens: 16000, force: true })
        check("force with nothing older -> cheap", pFs.mode === "cheap" && pFs.oldCount === 0)

        console.log("RESULT: " + fails + " failures")
        Qt.quit()
    }
}
