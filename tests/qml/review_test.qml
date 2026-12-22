// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Headless test of the action dashboard's logic (docs/ASSISTANT.md "To review: the action
// dashboard"): js/ReviewLogic.js (order, section counts, bulk ids, origin, "Done today") and the
// queries behind it on the REAL components/SimpleDatabase.qml (run-tests.sh sets XDG_DATA_HOME to
// a temp dir): the origin columns of the todos table (also on an old table), conversationInfo,
// loadDecidedProposals, loadTodosDoneAcceptedSince, and that a decision made through the shared
// accessors moves a row from "pending" to "Done today" with one signal. The page itself
// (ReviewPage.qml, Silica) and app.pendingActions() (harbour-sailorAI.qml, Silica/Nemo) cannot
// run here; pending() below builds the rows the same way. Claude Generated
import QtQuick
import QtQuick.LocalStorage
import "../../qml/components"
import "../../qml/js/LLMApi.js" as L
import "../../qml/js/ReviewLogic.js" as R

Item {
    id: root
    property int fails: 0
    property int todoSignals: 0
    property int proposalSignals: 0
    function check(name, cond, info) {
        if (!cond) fails++
        console.log((cond ? "PASS " : "FAIL ") + name + (info !== undefined ? "  [" + info + "]" : ""))
    }
    function keys(rows) { return rows.map(function(r) { return r.kind + ":" + r.id }).join(",") }

    Component { id: dbC; SimpleDatabase {} }

    // As app.pendingActions() (harbour-sailorAI.qml), without the due tasks' scheduler state
    function pending(db, dueTasks) {
        var out = []
        db.loadTodos("proposed", -1).forEach(function(t) {
            out.push({ kind: "todo-proposed", id: t.id, title: t.title, detail: t.source || "", due: t.due || "", item: t }) })
        db.loadTodos("suggestedDone", -1).forEach(function(t) {
            out.push({ kind: "todo-done", id: t.id, title: t.title, detail: t.due || "", due: t.due || "", item: t }) })
        out = out.concat(L.proposalReviewRows(db.loadProposals("open")))
        ;(dueTasks || []).forEach(function(t) { out.push({ kind: "task-due", id: t.id, title: t.name, detail: t.schedule || "", item: t }) })
        return R.orderRows(out.map(R.withOrigin))
    }
    function ev(title, start) {
        return { title: title, start: start, end: start, allDay: start.length === 10, location: "", notes: "", calendarUid: "nb", calendarName: "Work" }
    }

    Component.onCompleted: {
        // ---------------------------------------------------------------- pure logic
        var rows = [
            { kind: "task-due", id: 1, title: "briefing", detail: "07:00" },
            { kind: "todo-done", id: 5, title: "d" },
            { kind: "todo-proposed", id: 9, title: "p2" },
            { kind: "proposal-event", id: 3, due: "2027-01-12 09:00", when: 50 },
            { kind: "todo-proposed", id: 4, title: "p1" },
            { kind: "proposal-event", id: 2, due: "", when: 10 },
            { kind: "proposal-event", id: 7, due: "2027-01-10 18:00", when: 90 },
            { kind: "proposal-event", id: 8, due: "2027-01-12", when: 95 },
            { kind: "proposal-event", id: 6, due: "2027-01-12 09:00", when: 40 },
            { kind: "mail-draft", id: 1 }
        ]
        var ordered = R.orderRows(rows)
        check("order: events by start (all-day first, no start last, then proposal time), to-dos, tasks, unknown last",
              keys(ordered) === "proposal-event:7,proposal-event:8,proposal-event:6,proposal-event:3,proposal-event:2,"
              + "todo-proposed:9,todo-proposed:4,todo-done:5,task-due:1,mail-draft:1", keys(ordered))
        check("order: input untouched", rows[0].kind === "task-due" && ordered.length === rows.length)
        check("order: empty and null", R.orderRows([]).length === 0 && R.orderRows(null).length === 0)
        var same = R.orderRows([{ kind: "proposal-event", id: 2, due: "2027-01-01", when: 5 }, { kind: "proposal-event", id: 1, due: "2027-01-01", when: 5 }])
        check("order: same start and time by id", keys(same) === "proposal-event:1,proposal-event:2")
        var c = R.sectionCounts(rows)
        check("section counts", c["proposal-event"] === 5 && c["todo-proposed"] === 2 && c["todo-done"] === 1 && c["task-due"] === 1
              && c["nothing"] === undefined, JSON.stringify(c))
        check("bulk: only suggested to-dos and event proposals", R.canBulkDismiss("todo-proposed") && R.canBulkDismiss("proposal-event")
              && !R.canBulkDismiss("todo-done") && !R.canBulkDismiss("task-due") && !R.canBulkDismiss("done-today"))
        check("bulk ids of a kind", R.bulkDismissIds(rows, "todo-proposed").join(",") === "9,4"
              && R.bulkDismissIds(rows, "proposal-event").length === 5)
        check("bulk ids: none for the other kinds", R.bulkDismissIds(rows, "todo-done").length === 0
              && R.bulkDismissIds(rows, "task-due").length === 0 && R.bulkDismissIds(null, "todo-proposed").length === 0)
        check("row keys", R.rowKeys(rows.slice(0, 2)) === "task-due:1,todo-done:5" && R.rowKeys(null) === "")

        var w = R.withOrigin({ kind: "proposal-event", id: 3, item: { conversation_id: 12, message_id: 77, created_at: 1000 } })
        check("origin fields of a proposal", w.conversationId === 12 && w.messageId === 77 && w.when === 1000 && w.id === 3)
        w = R.withOrigin({ kind: "proposal-event", id: 3, item: { conversation_id: 0, message_id: 0, created_at: 1000 } })
        check("unlinked proposal: no chat", w.conversationId === 0 && w.messageId === 0)
        w = R.withOrigin({ kind: "todo-proposed", id: 4, item: { conversation_id: 5, done_conversation_id: 6, created_at: 20, updated_at: 30 } })
        check("suggested to-do: the chat that added it", w.conversationId === 5 && w.when === 20 && w.messageId === 0)
        w = R.withOrigin({ kind: "todo-done", id: 4, item: { conversation_id: 5, done_conversation_id: 6, created_at: 20, updated_at: 30 } })
        check("done suggestion: the chat that suggested it", w.conversationId === 6 && w.when === 30)
        w = R.withOrigin({ kind: "task-due", id: 1, item: { id: 1 } })
        check("due task: no chat", w.conversationId === 0 && w.when === 0)
        w = R.withOrigin({ kind: "todo-proposed", id: 4 })
        check("row without item", w.conversationId === 0 && w.when === 0)

        var o = R.originOf({ kind: "proposal-event", conversationId: 12, messageId: 77 }, { id: 12, name: "Assistent Di. 22.12.2026", kind: "assistant", day: "2026-12-22" })
        check("origin: assistant day", o.type === "assistant" && o.name === "Assistent Di. 22.12.2026" && o.day === "2026-12-22"
              && o.conversationId === 12 && o.messageId === 77, JSON.stringify(o))
        o = R.originOf({ kind: "todo-proposed", conversationId: 3 }, { id: 3, name: "Briefing — 22.12.2026 07:00", kind: "task", task_name: "Briefing" })
        check("origin: task run by the task's name", o.type === "task" && o.name === "Briefing" && o.messageId === 0)
        o = R.originOf({ kind: "todo-proposed", conversationId: 3 }, { id: 3, name: "Run 5", kind: "task", task_name: "" })
        check("origin: run of a deleted task by the run's name", o.type === "task" && o.name === "Run 5")
        o = R.originOf({ kind: "proposal-event", conversationId: 8 }, { id: 8, name: "Trip", kind: "" })
        check("origin: normal chat", o.type === "chat" && o.name === "Trip" && o.conversationId === 8)
        o = R.originOf({ kind: "proposal-event", conversationId: 8 }, null)
        check("origin: deleted chat", o.type === "none" && o.conversationId === 0)
        o = R.originOf({ kind: "proposal-event", conversationId: 0, messageId: 9 }, { id: 8, name: "Trip", kind: "" })
        check("origin: no chat id", o.type === "none" && o.conversationId === 0 && o.messageId === 0)
        o = R.originOf({ kind: "proposal-event", conversationId: 8 }, { id: 9, name: "Other", kind: "" })
        check("origin: info of another chat is not used", o.type === "none")
        o = R.originOf({ kind: "task-due", conversationId: 0 }, null)
        check("origin: due task", o.type === "schedule" && o.conversationId === 0)
        check("origin: no row", R.originOf(null, null).type === "none")

        var noon = new Date(2026, 11, 22, 12, 30, 0)
        var start = R.dayStart(noon)
        check("day start is local midnight", new Date(start).getHours() === 0 && new Date(start).getDate() === 22
              && R.dayStart(noon.getTime()) === start && R.dayStart(new Date(2026, 11, 22, 0, 0, 0)) === start)
        var props = [
            { id: 1, kind: "event", status: "accepted", result: "Work", decided_at: start + 100, conversation_id: 4, message_id: 40, payload: { title: "Dentist" } },
            { id: 2, kind: "event", status: "dismissed", result: "", decided_at: start + 300, conversation_id: 0, message_id: 0, payload: { title: "Party" } },
            { id: 3, kind: "event", status: "failed", result: "read-only", decided_at: start + 400, payload: { title: "Failed" } },
            { id: 4, kind: "event", status: "pending", result: "", decided_at: 0, payload: { title: "Pending" } },
            { id: 5, kind: "event", status: "accepted", result: "", decided_at: start + 500, payload: { title: "Still adding" } },
            { id: 6, kind: "event_update", status: "accepted", result: "unconfirmed:Work", decided_at: start + 600, payload: { before: { title: "Old name" }, after: { title: "New name" } } },
            { id: 7, kind: "event_delete", status: "accepted", result: "Work", decided_at: start + 200, payload: { snapshot: { title: "Gone" } } },
            { id: 8, kind: "event", status: "accepted", result: "Work", decided_at: start - 1, payload: { title: "Yesterday" } },
            { id: 9, kind: "event", status: "dismissed", result: "", decided_at: start, payload: {} }
        ]
        var todos = [
            { id: 1, title: "call back", status: "done", done_by: "assistant", done_at: start + 250, done_conversation_id: 4 },
            { id: 2, title: "ticked by hand", status: "done", done_by: "user", done_at: start + 700 },
            { id: 3, title: "open", status: "open", done_by: "", done_at: 0 },
            { id: 4, title: "yesterday", status: "done", done_by: "assistant", done_at: start - 5 }
        ]
        var done = R.doneToday(props, todos, start, 10)
        check("done today: accepted + dismissed proposals and accepted done suggestions of today, newest first",
              done.map(function(d) { return d.source + d.id }).join(",") === "proposal6,proposal2,todo1,proposal7,proposal1,proposal9",
              done.map(function(d) { return d.source + d.id }).join(","))
        check("done today: outcome, title and origin of a row", done[0].outcome === "unconfirmed" && done[0].title === "Old name"
              && done[0].proposalKind === "event_update" && done[1].outcome === "dismissed" && done[1].conversationId === 0
              && done[2].outcome === "accepted" && done[2].title === "call back" && done[2].conversationId === 4 && done[2].messageId === 0
              && done[3].title === "Gone" && done[4].conversationId === 4 && done[4].messageId === 40 && done[5].title === "")
        check("done today: default limit 5", R.doneToday(props, todos, start).length === 5 && R.DONE_TODAY_LIMIT === 5)
        check("done today: limit 2 keeps the newest", R.doneToday(props, todos, start, 2).map(function(d) { return d.id }).join(",") === "6,2")
        check("done today: nothing", R.doneToday([], [], start).length === 0 && R.doneToday(null, null, start).length === 0)

        // ---------------------------------------------------------------- real database
        // an "old" database: todos without the origin columns, one suggested row in it
        var raw = LocalStorage.openDatabaseSync("SailorAI", "1.0", "SailorAI Database", 1000000)
        raw.transaction(function(tx) {
            tx.executeSql('CREATE TABLE IF NOT EXISTS todos (id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT, notes TEXT, due TEXT, '
                          + 'status TEXT, origin TEXT, done_by TEXT, done_proposed INTEGER, created_at INTEGER, '
                          + 'updated_at INTEGER, done_at INTEGER, source TEXT)')
            tx.executeSql("INSERT INTO todos (title, status, origin, done_proposed, created_at, updated_at) VALUES ('old suggestion', 'proposed', 'assistant', 0, 1, 1)")
        })
        var db = dbC.createObject(root)
        db.todoDataChanged.connect(function() { root.todoSignals++ })
        db.proposalDataChanged.connect(function() { root.proposalSignals++ })
        var cols = []
        raw.transaction(function(tx) {
            var rs = tx.executeSql("PRAGMA table_info(todos)")
            for (var i = 0; i < rs.rows.length; i++) cols.push(rs.rows.item(i).name)
        })
        check("migration adds conversation_id, done_conversation_id", cols.indexOf("conversation_id") >= 0 && cols.indexOf("done_conversation_id") >= 0, cols.join(","))
        var old = db.loadTodos("proposed", -1)
        check("old row kept, origin unknown", old.length === 1 && old[0].conversation_id === 0 && old[0].done_conversation_id === 0)
        check("bootstrap twice ok", dbC.createObject(root).loadTodos("proposed", -1).length === 1)

        var chat = parseInt(db.createConversation("Trip"), 10)
        var day = parseInt(db.findOrCreateAssistantDay("2026-12-22", "Assistent Di. 22.12.2026"), 10)
        var taskId = parseInt(db.createTask("Briefing", "p", "alias", "model", -1, -1, 1, "07:00", "own", 1), 10)
        var run = parseInt(db.createTaskConversation("Briefing — 22.12.2026 07:00", taskId), 10)
        check("fixtures created", chat > 0 && day > 0 && taskId > 0 && run > 0, [chat, day, taskId, run].join(","))
        var ci = db.conversationInfo(chat)
        check("conversationInfo: chat", ci && ci.id === chat && ci.name === "Trip" && ci.kind === "" && ci.task_name === "", JSON.stringify(ci))
        ci = db.conversationInfo(day)
        check("conversationInfo: assistant day", ci && ci.kind === "assistant" && ci.day === "2026-12-22", JSON.stringify(ci))
        ci = db.conversationInfo(run)
        check("conversationInfo: task run with the task's name", ci && ci.kind === "task" && ci.task_id === taskId && ci.task_name === "Briefing", JSON.stringify(ci))
        check("conversationInfo: unknown and invalid ids", db.conversationInfo(99999) === null && db.conversationInfo(0) === null && db.conversationInfo(-1) === null)

        // to-dos: the chat is stored with the suggestion
        var s0 = todoSignals
        var t1 = db.createTodo("buy tickets", "", "2026-12-24", "assistant", "proposed", "mail 12", "", run)
        var t2 = db.createTodo("by hand", "", "", "user", "open", "")
        var t3 = db.createTodo("string id", "", "", "assistant", "proposed", "", "", String(day))
        check("createTodo stores the chat (number or string), none when not given", db.getTodo(t1).conversation_id === run
              && db.getTodo(t2).conversation_id === 0 && db.getTodo(t3).conversation_id === day)
        check("one signal per create", todoSignals - s0 === 3, todoSignals - s0)
        check("setTodoDoneProposed stores the suggesting chat", db.setTodoDoneProposed(t2, true, day) && db.getTodo(t2).done_conversation_id === day
              && db.getTodo(t2).conversation_id === 0)
        db.setTodoDoneProposed(t2, false)
        db.setTodoDoneProposed(t2, true)
        check("a new suggestion without a chat does not keep the old one", db.getTodo(t2).done_conversation_id === 0 && db.getTodo(t2).done_proposed === 1)
        db.setTodoDoneProposed(t2, true, chat)
        check("refused on a suggested item, nothing stored", !db.setTodoDoneProposed(t1, true, chat) && db.getTodo(t1).done_conversation_id === 0)

        // proposals: two linked to chats, one unlinked
        var p1 = db.createProposal("event", ev("Dentist", "2027-01-12T09:00"), day, 0)
        var msg = parseInt(db.saveMessage(day, "bot", "I propose…", "a", "m"), 10)
        check("message saved", msg > 0, msg)
        db.linkProposals([p1], day, msg)
        var p2 = db.createProposal("event", ev("Holiday", "2027-01-05"), chat, 0)
        var p3 = db.createProposal("event", ev("Unlinked", "2027-03-01T10:00"), 0, 0)

        var rowsNow = pending(db, [{ id: taskId, name: "Briefing", schedule: "07:00" }])
        check("pending rows in dashboard order", keys(rowsNow) === "proposal-event:" + p2 + ",proposal-event:" + p1 + ",proposal-event:" + p3
              + ",todo-proposed:1,todo-proposed:" + t1 + ",todo-proposed:" + t3 + ",todo-done:" + t2 + ",task-due:" + taskId, keys(rowsNow))
        var byKey = {}
        rowsNow.forEach(function(r) { byKey[r.kind + ":" + r.id] = R.originOf(r, db.conversationInfo(r.conversationId)) })
        check("origin of a card: assistant day and its message", byKey["proposal-event:" + p1].type === "assistant"
              && byKey["proposal-event:" + p1].conversationId === day && byKey["proposal-event:" + p1].messageId === msg)
        check("origin of a card in a chat (message not linked yet)", byKey["proposal-event:" + p2].type === "chat"
              && byKey["proposal-event:" + p2].name === "Trip" && byKey["proposal-event:" + p2].messageId === 0)
        check("unlinked card: no chat", byKey["proposal-event:" + p3].type === "none")
        check("suggested to-do of a task run", byKey["todo-proposed:" + t1].type === "task" && byKey["todo-proposed:" + t1].name === "Briefing")
        check("old suggested to-do: no chat", byKey["todo-proposed:1"].type === "none")
        check("done suggestion: the chat that suggested it", byKey["todo-done:" + t2].type === "chat" && byKey["todo-done:" + t2].conversationId === chat)
        check("due task: schedule", byKey["task-due:" + taskId].type === "schedule")
        var counts = R.sectionCounts(rowsNow)
        check("counts of the real rows", counts["proposal-event"] === 3 && counts["todo-proposed"] === 3 && counts["todo-done"] === 1 && counts["task-due"] === 1)

        // nothing decided yet
        var since = R.dayStart(new Date())
        check("nothing decided yet", db.loadDecidedProposals(since, 10).length === 0 && db.loadTodosDoneAcceptedSince(since, 10).length === 0)

        // decisions through the shared accessors (as the chat card, the To-dos tab and the
        // dashboard make them): each leaves "pending" at once and is in "Done today"
        var ps = proposalSignals
        check("dismiss a card", L.dismissProposal(db, p2) === true && proposalSignals - ps === 1)
        check("second dismiss (the other place) changes nothing, no signal", L.dismissProposal(db, p2) === false && proposalSignals - ps === 1)
        check("claim a card as accepted", db.setProposalStatus(p1, "accepted", "Work", ["pending", "failed"]) === true)
        check("a failed card stays open", db.setProposalStatus(p3, "failed", "The calendar is read-only.", ["pending", "failed"]) === true)
        var ts = todoSignals
        check("accept the done suggestion", db.acceptTodoDoneProposal(t2) === true && todoSignals - ts === 1)
        check("second accept changes nothing, no signal", db.acceptTodoDoneProposal(t2) === false && todoSignals - ts === 1)
        check("accept a suggested to-do", db.acceptProposedTodo(t1) === true && db.getTodo(t1).status === "open" && db.getTodo(t1).conversation_id === run)
        check("dismiss a suggested to-do deletes it, only while suggested", db.dismissProposedTodo(t3) === true && db.getTodo(t3) === null
              && db.dismissProposedTodo(t1) === false && db.getTodo(t1) !== null)
        check("tick another one off by hand", db.setTodoDone(t1, true) === true)

        rowsNow = pending(db, [])
        check("pending after the decisions", keys(rowsNow) === "proposal-event:" + p3 + ",todo-proposed:1", keys(rowsNow))
        var dp = db.loadDecidedProposals(since, 10)
        check("decided proposals: accepted and dismissed, not the failed one", dp.length === 2
              && dp.map(function(p) { return p.id }).sort().join(",") === [p1, p2].sort().join(",") && dp[0].decided_at >= dp[1].decided_at,
              dp.map(function(p) { return p.id + ":" + p.status }).join(","))
        check("decided proposals: limit and a later start", db.loadDecidedProposals(since, 1).length === 1
              && db.loadDecidedProposals(Date.now() + 60000, 10).length === 0)
        var dt = db.loadTodosDoneAcceptedSince(since, 10)
        check("done suggestions accepted today: not the one ticked by hand", dt.length === 1 && dt[0].id === t2 && dt[0].done_conversation_id === chat,
              dt.map(function(t) { return t.id }).join(","))
        check("done suggestions: a later start", db.loadTodosDoneAcceptedSince(Date.now() + 60000, 10).length === 0)
        var today = R.doneToday(dp, dt, since)
        check("Done today from the tables", today.length === 3 && today.map(function(d) { return d.source + ":" + d.id + ":" + d.outcome }).sort().join(",")
              === ["proposal:" + p1 + ":accepted", "proposal:" + p2 + ":dismissed", "todo:" + t2 + ":accepted"].sort().join(","),
              today.map(function(d) { return d.source + ":" + d.id + ":" + d.outcome }).join(","))
        var od = null
        today.forEach(function(d) { if (d.source === "proposal" && d.id === p1) od = R.originOf({ kind: "done-today", conversationId: d.conversationId, messageId: d.messageId }, db.conversationInfo(d.conversationId)) })
        check("a done row keeps its origin", od && od.type === "assistant" && od.conversationId === day && od.messageId === msg)

        // "Change" on the failed card makes it pending again: still open, not in "Done today"
        check("changed card is pending again", db.updateProposalPayload(p3, ev("Unlinked", "2027-03-02T10:00")) === true
              && db.getProposal(p3).status === "pending" && db.loadDecidedProposals(since, 10).length === 2)

        // deleting the chat takes its cards along (pending and decided); to-dos stay, origin gone
        db.deleteConversation(day)
        check("deleted chat: its decided card leaves Done today", db.loadDecidedProposals(since, 10).map(function(p) { return p.id }).join(",") === String(p2))
        check("deleted chat: conversationInfo null", db.conversationInfo(day) === null)

        console.log("RESULT: " + fails + " failures")
        Qt.exit(fails > 0 ? 1 : 0)
    }
}
