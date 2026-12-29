// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// The note audit as a background job (docs/ASSISTANT.md "Memory", "Note audit"). One instance in
// harbour-sailorAI.qml (app.noteAudit), so the audit goes on when the notes page is closed. Started
// only by the user (notes page, after a confirmation with the cost); never on a schedule.
//
// The notes are cut into chunks (js/MemoryAudit.js memoryAuditChunks, 60 notes each) and sent one
// after another through a serial queue (as ChatPage's summary jobs): one request per chunk to the
// given alias/model, not streamed, no tools, web tools off, a cancel token, a 60 s timeout. Each
// answer is parsed (memoryAuditParse) and every finding becomes a proposal row through
// MemoryTools.js memoryChangeProposal (validated against the notes as they are at that moment; a
// note already in an open change proposal gets no second one). Proposals have no chat
// (conversation 0) and payload.source "audit". Nothing is changed before the user's tap.
// stop() aborts the running request (like the Stop button for a summary request); proposals made
// from earlier chunks stay. A failed chunk ends the audit with its reason.
// QtQuick only (no Silica), so tests/qml/memory_audit_test.qml runs it headless with a fake
// generate(). Claude Generated (Dec 22, 2026).

import QtQuick 2.0
import "../js/LLMApi.js" as LLMApi
import "../js/DebugLogger.js" as DebugLogger

Item {
    id: job
    visible: false

    property bool running: false
    property int chunkIndex: 0          // 1-based while a request runs
    property int chunkCount: 0
    property int created: 0             // proposals made by the running (or last) audit
    // { ok, cancelled, created, findings, dropped, chunks, done (chunks answered), error, at (ms) } or null
    property var lastResult: null
    property int chunkTimeoutMs: LLMApi.MEMORY_AUDIT_TIMEOUT_MS
    property int chunkSize: LLMApi.MEMORY_AUDIT_CHUNK
    // Optional (tests): generate(aliasId, model, instruction, input, token, onText(text), onError(message));
    // null = the real provider call
    property var generate: null

    signal finished(var result)

    property var _queue: []
    property var _settle: null
    property var _token: null
    property var _run: null             // { aliasId, model, items(), db, today, findings, dropped, done, started }

    Timer {
        id: chunkTimer
        repeat: false
        onTriggered: if (job._settle) job._settle("", "timeout after " + Math.ceil(job.chunkTimeoutMs / 1000) + " s")
    }

    // Claude Generated: start an audit. opts: { aliasId, model, items: function() -> notes now,
    // db: { createProposal(kind, payload, conversationId, messageId), loadProposals("open") },
    // today: "YYYY-MM-DD" }. Returns { ok, error ("running" | "model" | "notes" | "db") }.
    function start(opts) {
        if (running) return { ok: false, error: "running" }
        opts = opts || {}
        if (!opts.aliasId || !opts.model) return { ok: false, error: "model" }
        if (!opts.db || typeof opts.items !== "function") return { ok: false, error: "db" }
        var chunks = LLMApi.memoryAuditChunks(opts.items(), chunkSize)
        if (chunks.length === 0) return { ok: false, error: "notes" }
        _run = { aliasId: opts.aliasId, model: opts.model, items: opts.items, db: opts.db,
                 today: String(opts.today || ""), findings: 0, dropped: 0, done: 0, started: Date.now() }
        created = 0
        chunkCount = chunks.length
        chunkIndex = 0
        running = true
        DebugLogger.logInfo("NoteAudit", "Audit started: " + chunks.reduce(function(n, c) { return n + c.length }, 0) + " notes in "
                            + chunks.length + " request(s) to " + opts.aliasId + " / " + opts.model)
        _queue = chunks.map(function(c, i) {
            return function(next) { job._runChunk(c, i + 1, chunks.length, next) }
        })
        _next()
        return { ok: true, error: "" }
    }

    // Claude Generated: Stop. Aborts the running request; no further chunk; proposals made so far stay
    function stop() {
        if (!running) return
        DebugLogger.logNormal("NoteAudit", "Audit stopped by the user")
        _queue = []
        if (_settle) _settle("", "stopped")
        else _finish(false, true, "")
    }

    function _next() {
        if (!running) return
        if (_queue.length === 0) { _finish(true, false, ""); return }
        var step = _queue.shift()
        var called = false
        try {
            step(function() {
                if (called) return
                called = true
                job._next()
            })
        } catch (e) {
            DebugLogger.logError("NoteAudit", "Chunk failed: " + e)
            if (!called) { called = true; _finish(false, false, "exception: " + e) }
        }
    }

    function _runChunk(chunk, index, count, next) {
        var run = _run
        chunkIndex = index
        var req = LLMApi.memoryAuditRequest(chunk, run.today, { index: index, count: count })
        var started = Date.now()
        var settled = false
        var token = LLMApi.newCancelToken()
        _token = token
        var settle = function(text, reason) {
            if (settled) return
            settled = true
            chunkTimer.stop()
            job._settle = null
            if (reason !== "ok" && job._token) { try { LLMApi.cancelGeneration(job._token) } catch (e) { } }
            job._token = null
            if (!job.running || job._run !== run) return
            if (reason === "stopped") { job._finish(false, true, ""); return }
            if (reason !== "ok") {
                job._finish(false, false, reason)
                return
            }
            var parsed = LLMApi.memoryAuditParse(text, chunk)
            if (!parsed.ok) {
                DebugLogger.logNormal("NoteAudit", "Part " + index + "/" + count + ": unreadable answer: " + String(text || "").substring(0, 120))
                job._finish(false, false, "unreadable answer")
                return
            }
            var made = job._propose(parsed.findings)
            run.findings += parsed.findings.length
            run.dropped += parsed.dropped.length + (parsed.findings.length - made)
            run.done++
            DebugLogger.logInfo("NoteAudit", "Part " + index + "/" + count + ": " + parsed.findings.length + " finding(s), " + made
                                + " proposal(s), dropped " + parsed.dropped.length
                                + (parsed.dropped.length ? " (" + LLMApi.memoryAuditDroppedSummary(parsed.dropped) + ")" : "")
                                + ", " + (Date.now() - started) + " ms")
            next()
        }
        _settle = settle
        // Longer for the on-device server. Claude Generated
        chunkTimer.interval = LLMApi.requestTimeoutMs(run.aliasId, chunkTimeoutMs > 0 ? chunkTimeoutMs : LLMApi.MEMORY_AUDIT_TIMEOUT_MS)
        chunkTimer.restart()
        DebugLogger.logInfo("NoteAudit", "Part " + index + "/" + count + ": " + chunk.length + " notes, "
                            + (req.instruction.length + req.input.length) + " characters")
        try {
            if (typeof generate === "function") {
                generate(run.aliasId, run.model, req.instruction, req.input, token,
                         function(t) { settle(t, "ok") }, function(err) { settle("", "error: " + String(err).substring(0, 160)) })
            } else {
                LLMApi.withTemporaryWebToolOverride(run.aliasId, false, false, function() {
                    LLMApi.generateContent(run.aliasId, run.model, req.input, [],
                        function(response) { settle(response, "ok") },
                        function(error) { settle("", "error: " + String(error).substring(0, 160)) },
                        null,
                        { systemPrompt: req.instruction, cancelToken: token })
                })
            }
        } catch (e) {
            settle("", "exception: " + e)
        }
    }

    // Claude Generated: findings -> proposal rows; validated against the notes NOW. Returns how many were made.
    function _propose(findings) {
        var run = _run
        var items = run.items()
        var pending = LLMApi.memoryPendingChangeIds(run.db.loadProposals("open"))
        var made = 0
        for (var i = 0; i < findings.length; i++) {
            var r = LLMApi.memoryChangeProposal(items, findings[i], pending, "audit")
            if (!r.ok) {
                DebugLogger.logInfo("NoteAudit", "Finding " + findings[i].type + " " + findings[i].ids.join(",") + " not proposed: " + r.code)
                continue
            }
            var id = run.db.createProposal(r.kind, r.payload, 0, 0)
            if (!(id > 0)) {
                DebugLogger.logError("NoteAudit", "Proposal could not be stored")
                continue
            }
            findings[i].ids.forEach(function(x) { pending[String(x)] = true })
            made++
            created++
        }
        return made
    }

    function _finish(ok, cancelled, error) {
        var run = _run
        var result = { ok: ok, cancelled: cancelled, created: created, findings: run ? run.findings : 0,
                       dropped: run ? run.dropped : 0, chunks: chunkCount, done: run ? run.done : 0,
                       error: String(error || ""), at: Date.now() }
        running = false
        _queue = []
        _run = null
        chunkIndex = 0
        lastResult = result
        DebugLogger.logInfo("NoteAudit", "Audit " + (cancelled ? "stopped" : ok ? "finished" : "FAILED (" + error + ")") + ": "
                            + result.created + " proposal(s) from " + result.findings + " finding(s), " + result.done + " of "
                            + result.chunks + " part(s) answered" + (run ? ", " + Math.round((Date.now() - run.started) / 1000) + " s" : ""))
        finished(result)
    }
}
