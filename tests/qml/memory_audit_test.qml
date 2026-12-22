// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Headless test of the note audit (docs/ASSISTANT.md "Memory", "Note audit"): js/MemoryAudit.js
// alone (chunks of 60, the request lines with ids, pinned flag and dates, the cost estimate, the
// defensive parser: code fences, prose, trailing commas, junk, unknown ids, wrong shapes, pinned
// notes without a reason, overlaps, more than 15 findings) and components/NoteAuditJob.qml with a
// FAKE model (generate property) on the REAL components/SimpleDatabase.qml: findings become
// proposals (source "audit", no chat), notes stay unchanged, several chunks in order, an open change
// blocks a second proposal, an unreadable answer, an error, the timeout, Stop. No real model, no
// network. Claude Generated (Dec 22, 2026)
import QtQuick
import "../../qml/components"
import "../../qml/js/MemoryAudit.js" as A
import "../../qml/js/LLMApi.js" as L

Item {
    id: root
    property int fails: 0
    function check(name, cond, info) {
        if (!cond) fails++
        console.log((cond ? "PASS " : "FAIL ") + name + (info !== undefined ? "  [" + info + "]" : ""))
    }

    Component { id: dbC; SimpleDatabase {} }
    Component { id: jobC; NoteAuditJob {} }

    property string memJson: ""
    function notes() { return L.parseMemory(memJson) }
    function mk(n) {
        var arr = []
        for (var i = 1; i <= n; i++) arr.push({ id: "n" + i, text: "Note number " + i, pinned: false, created: 1000, updated: 1000 })
        return arr
    }
    function ids(f) { return f.findings.map(function(x) { return x.type + ":" + x.ids.join("+") }).join(",") }

    // the fake model: answers[i] for the i-th request; a function(input) may decide; null = never answers
    property var answers: []
    property var requests: []
    property var pendingCb: null
    function fakeGenerate(aliasId, model, instruction, input, token, onText, onError) {
        var i = requests.length
        requests.push({ aliasId: aliasId, model: model, instruction: instruction, input: input, token: token })
        var a = answers[i]
        if (a === null || a === undefined) { pendingCb = { onText: onText, onError: onError }; return }
        if (typeof a === "object" && a.error) { onError(a.error); return }
        onText(typeof a === "function" ? a(input) : a)
    }

    property var results: []
    property int step: 0

    // asynchronous parts (timeout, Stop while waiting) run from this timer
    Timer {
        id: waitTimer
        interval: 400
        repeat: false
        onTriggered: root.later()
    }

    property var db: null
    property var job: null

    function startJob(extra) {
        var o = { aliasId: "alias", model: "m1", db: db, items: function() { return root.notes() }, today: "2026-12-22" }
        for (var k in (extra || {})) o[k] = extra[k]
        return job.start(o)
    }
    function auditRows() { return db.loadProposals("open").filter(function(p) { return p.payload && p.payload.source === "audit" }) }

    Component.onCompleted: {
        var chunks, req, est, r, chunk

        // ---- chunks, request, estimate
        chunks = A.memoryAuditChunks(mk(130))
        check("chunks: 130 notes -> 60, 60, 10 in stored order", chunks.length === 3 && chunks[0].length === 60 && chunks[2].length === 10
              && chunks[1][0].id === "n61", chunks.map(function(c) { return c.length }).join(","))
        check("chunks: empty notes left out, none -> no chunk", A.memoryAuditChunks([{ id: "a", text: "  " }, null]).length === 0 && A.memoryAuditChunks([]).length === 0)
        var day = new Date(2026, 11, 3, 10, 0).getTime()
        chunk = [{ id: "1766400000000", text: "Anna  is my sister", pinned: true, created: day, updated: day },
                 { id: "n2", text: "Briefing at 7", pinned: false, created: 0, updated: 0 }]
        req = A.memoryAuditRequest(chunk, "2026-12-22", { index: 2, count: 3 })
        check("request: line with id, pinned flag, dates, normalized text", req.input.indexOf("[1766400000000] pinned · created 2026-12-03 · updated 2026-12-03: Anna is my sister") >= 0, req.input)
        check("request: unknown dates, not pinned", req.input.indexOf("[n2] created unknown · updated unknown: Briefing at 7") >= 0)
        check("request: part line, ids", req.input.indexOf("part 2 of 3") > 0 && req.ids.join(",") === "1766400000000,n2")
        check("instruction: today, JSON array only, at most 15, pinned only with reason, [] when nothing",
              req.instruction.indexOf("Today is 2026-12-22") > 0 && req.instruction.indexOf("ONLY with a JSON array") > 0
              && req.instruction.indexOf("At most 15 findings") > 0 && req.instruction.indexOf("use the word \"pinned\"") > 0
              && req.instruction.indexOf("Answer [] when nothing needs to change") > 0)
        est = A.memoryAuditEstimate(mk(130), "2026-12-22")
        check("estimate: 3 requests, tokens = characters / 4", est.chunks === 3 && est.notes === 130 && est.tokens === Math.ceil(est.chars / 4) && est.chars > 130 * 20, JSON.stringify(est))
        check("constants", A.MEMORY_AUDIT_CHUNK === 60 && A.MEMORY_AUDIT_MAX_FINDINGS === 15 && A.MEMORY_AUDIT_TIMEOUT_MS === 60000)
        check("through LLMApi too", L.memoryAuditChunks(mk(61)).length === 2)

        // ---- parser
        var c5 = [{ id: "a", text: "Alpha" }, { id: "b", text: "Beta" }, { id: "c", text: "Gamma" }, { id: "p", text: "Pinned thing", pinned: true },
                  { id: "1766400000000", text: "Long id note" }]
        r = A.memoryAuditParse('[{"type":"merge","ids":["a","b"],"text":"Alpha and beta","reason":"same"},{"type":"remove","ids":["c"],"reason":"over"}]', c5)
        check("parse: plain array", r.ok && ids(r) === "merge:a+b,remove:c" && r.findings[0].text === "Alpha and beta" && r.findings[1].text === undefined, JSON.stringify(r))
        r = A.memoryAuditParse('Here are my findings [see below]:\n```json\n[\n {"type": "Update", "id": "c", "text": " Gamma  new ", "reason": "shorter"},\n]\n```\nDone.', c5)
        check("parse: prose, a bracket in prose, code fence, trailing comma, single id, type case", r.ok && ids(r) === "update:c" && r.findings[0].text === "Gamma new", JSON.stringify(r))
        r = A.memoryAuditParse('[{"type":"remove","ids":[1766400000000],"reason":"old"}]', c5)
        check("parse: numeric id equal to a stored id", ids(r) === "remove:1766400000000", JSON.stringify(r))
        r = A.memoryAuditParse('[]', c5)
        check("parse: [] = nothing to change", r.ok && r.findings.length === 0 && r.dropped.length === 0)
        r = A.memoryAuditParse('I could not find problems.', c5)
        check("parse: no array -> not ok", !r.ok && r.error !== "")
        r = A.memoryAuditParse('[{"type":"merge","ids":["a"', c5)
        check("parse: cut-off array -> not ok", !r.ok)
        check("parse: null -> not ok", !A.memoryAuditParse(null, c5).ok)
        r = A.memoryAuditParse(JSON.stringify([
            "junk", 5, [1, 2], { type: "rename", ids: ["a"], reason: "x" },
            { type: "remove", ids: ["zz"], reason: "x" },             // unknown id
            { type: "remove", ids: ["a", "b"], reason: "x" },         // remove with 2 ids
            { type: "merge", ids: ["a"], text: "t", reason: "x" },    // merge with 1 id
            { type: "merge", ids: ["a", "a"], text: "t", reason: "x" },
            { type: "update", ids: ["a"], reason: "x" },              // no text
            { type: "update", ids: ["a"], text: "Alpha", reason: "x" },   // unchanged
            { type: "update", ids: ["a"], text: new Array(502).join("l"), reason: "x" },
            { type: "remove", ids: ["b"] },                           // no reason
            { type: "remove", ids: ["p"], reason: "old" },            // pinned without saying why
            { type: "remove", ids: ["p"], reason: "the pinned note is outdated" },
            { type: "update", ids: ["p"], text: "x", reason: "pinned too" },   // overlap with the one before
            { type: "remove", ids: ["b"], reason: "ok" }
        ]), c5)
        var whys = r.dropped.map(function(d) { return d.why }).join(",")
        check("parse: junk and invalid shapes dropped with their reason",
              ids(r) === "remove:p,remove:b" && whys === "shape,shape,shape,type,unknown id,ids,ids,ids,text,unchanged,text,reason,pinned,overlap", whys + " | " + ids(r))
        check("parse: dropped summary for the log", A.memoryAuditDroppedSummary(r.dropped).indexOf("3 shape") === 0)
        var many = []
        for (var i = 1; i <= 20; i++) many.push({ type: "remove", ids: ["n" + i], reason: "r" + i })
        r = A.memoryAuditParse(JSON.stringify(many), mk(20))
        check("parse: more than 15 findings -> 15 kept, 5 dropped 'too many'", r.findings.length === 15 && r.dropped.length === 5
              && r.dropped.every(function(d) { return d.why === "too many" }) && r.findings[14].ids[0] === "n15")
        r = A.memoryAuditParse('[{"type":"remove","ids":["a"],"reason":"' + new Array(400).join("r") + '"}]', c5)
        check("parse: long reason cut to 300", r.findings[0].reason.length === 300)
        r = A.memoryAuditParse('[{"type":"remove","ids":["n61"],"reason":"x"}]', A.memoryAuditChunks(mk(70))[0])
        check("parse: an id of another chunk is unknown here", r.findings.length === 0 && r.dropped[0].why === "unknown id")

        // ---- the job with a fake model on the real database
        db = dbC.createObject(root)
        job = jobC.createObject(root, { generate: root.fakeGenerate, chunkTimeoutMs: 300 })
        job.finished.connect(function(res) { root.results.push(res) })
        check("job: refuses without a model / without notes", job.start({ db: db, items: function() { return [] } }).error === "model"
              && job.start({ aliasId: "a", model: "m", db: db, items: function() { return [] } }).error === "notes")

        memJson = JSON.stringify(mk(70).concat([{ id: "dup", text: "Note number 1 again" }]))
        answers = [
            '```json\n[{"type":"merge","ids":["n1","n2"],"text":"Notes one and two","reason":"duplicates"},{"type":"remove","ids":["n3"],"reason":"outdated"},{"type":"remove","ids":["n99"],"reason":"x"}]\n```',
            '[{"type":"update","ids":["n61"],"text":"Note sixty-one, shorter","reason":"too long"},{"type":"merge","ids":["n62","dup"],"text":"Note number 1 again","reason":"same"}]'
        ]
        var before = memJson
        r = startJob()
        check("job: started, 2 requests for 71 notes", r.ok && job.chunkCount === 2)
        var res = results[results.length - 1]
        var rows = auditRows()
        check("job: both requests sent in order to the given model, notes of each chunk", requests.length === 2 && requests[0].aliasId === "alias"
              && requests[0].model === "m1" && requests[0].input.indexOf("[n60]") > 0 && requests[0].input.indexOf("[n61]") < 0
              && requests[1].input.indexOf("[n61]") > 0 && requests[1].input.indexOf("[dup]") > 0 && requests[0].instruction.indexOf("2026-12-22") > 0)
        check("job: finished ok, 4 proposals (unknown id dropped)", !job.running && res && res.ok && !res.cancelled && res.created === 4
              && res.done === 2 && res.dropped === 1, JSON.stringify(res))
        check("job: proposals of the three kinds, source audit, no chat", rows.length === 4
              && rows.map(function(p) { return p.kind }).sort().join(",") === "note_merge,note_merge,note_remove,note_update"
              && rows.every(function(p) { return p.conversation_id === 0 && p.payload.source === "audit" && p.payload.reason !== "" }), JSON.stringify(rows))
        check("job: no note changed", memJson === before)
        check("job: review rows 'Note changes' from the audit", L.proposalReviewRows(db.loadProposals("open")).filter(function(x) {
            return x.kind === "proposal-note-change" }).length === 4)

        // second run: the same findings are not proposed again (open changes), the rest is
        requests = []
        answers = ['[{"type":"remove","ids":["n1"],"reason":"again"},{"type":"remove","ids":["n4"],"reason":"old"}]',
                   '[{"type":"update","ids":["n63"],"text":"Note number 1","reason":"x"}]']
        startJob()
        res = results[results.length - 1]
        check("job: a note with an open change gets no second proposal; a text of another note is refused", res.ok && res.created === 1
              && res.findings === 3 && auditRows().length === 5, JSON.stringify(res))

        // unreadable answer and an error: the audit ends with the reason; earlier proposals stay
        requests = []
        answers = ['[{"type":"remove","ids":["n5"],"reason":"old"}]', "Sorry, I cannot help with that."]
        startJob()
        res = results[results.length - 1]
        check("job: unreadable answer -> failed with the reason, proposal of part 1 kept", !res.ok && res.error === "unreadable answer"
              && res.created === 1 && res.done === 1 && auditRows().length === 6, JSON.stringify(res))
        requests = []
        answers = [{ error: "HTTP 401 Unauthorized" }]
        startJob()
        res = results[results.length - 1]
        check("job: provider error -> failed, no second request", !res.ok && res.error.indexOf("401") > 0 && requests.length === 1)

        // timeout (no answer within chunkTimeoutMs), then Stop: asynchronous
        requests = []
        answers = [null]
        startJob()
        check("job: running while waiting for the answer", job.running && job.chunkIndex === 1)
        step = 1
        waitTimer.start()
    }

    function later() {
        var res = results[results.length - 1]
        if (step === 1) {
            check("job: timeout -> failed 'timeout after …'", !job.running && res && !res.ok && res.error.indexOf("timeout") === 0, JSON.stringify(res))
            // a late answer after the timeout changes nothing
            var n0 = auditRows().length
            if (pendingCb) pendingCb.onText('[{"type":"remove","ids":["n9"],"reason":"late"}]')
            check("job: a late answer after the timeout is ignored", auditRows().length === n0 && results.length === 5)
            // Stop while waiting
            requests = []
            answers = [null, '[]']
            pendingCb = null
            job.chunkTimeoutMs = 5000
            startJob()
            job.stop()
            res = results[results.length - 1]
            check("job: Stop -> cancelled, not running, no further request", res.cancelled === true && !job.running && requests.length === 1)
            if (pendingCb) pendingCb.onText('[{"type":"remove","ids":["n9"],"reason":"late"}]')
            check("job: an answer after Stop is ignored", auditRows().filter(function(p) { return p.payload.noteId === "n9" }).length === 0)
            check("job: lastResult is the last run", job.lastResult === res || JSON.stringify(job.lastResult) === JSON.stringify(res))
            console.log("RESULT: " + fails + " failures")
            Qt.quit()
        }
    }
}
