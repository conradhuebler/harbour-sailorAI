// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Headless tests of TodoTools.js (pure JS) and its hook in FolderTools.js via LLMApi.js. Claude Generated
import QtQuick
import "../../qml/js/TodoTools.js" as T
import "../../qml/js/LLMApi.js" as L

Item {
    property int fails: 0
    function check(name, cond, info) {
        if (!cond) fails++
        console.log((cond ? "PASS " : "FAIL ") + name + (info !== undefined ? "  [" + info + "]" : ""))
    }

    // In-memory provider with the same state rules as the SQL in SimpleDatabase.qml
    function mkProvider(unattended) {
        var rows = []
        var next = 1
        var p = {
            enabled: true, unattended: unattended, today: "2026-12-21", rows: rows,
            list: function(which, limit) {
                var r = rows.filter(function(t) {
                    if (which === "open") return t.status === "open"
                    if (which === "proposed") return t.status === "proposed"
                    if (which === "suggestedDone") return t.status === "open" && t.done_proposed === 1
                    return t.status === "done"
                })
                if (which === "done") r.sort(function(a, b) { return b.done_at - a.done_at })
                else r.sort(function(a, b) {
                    var an = a.due ? 0 : 1, bn = b.due ? 0 : 1
                    if (an !== bn) return an - bn
                    if (a.due !== b.due) return a.due < b.due ? -1 : 1
                    return a.created_at - b.created_at
                })
                return limit > 0 ? r.slice(0, limit) : r
            },
            get: function(id) { for (var i = 0; i < rows.length; i++) if (rows[i].id === id) return rows[i]; return null },
            add: function(item) {
                var t = { id: next++, title: item.title, notes: item.notes, due: item.due, source: item.source,
                          status: item.status === "proposed" ? "proposed" : "open", origin: "assistant", done_by: "",
                          done_proposed: 0, created_at: next, done_at: 0 }
                rows.push(t); p.lastAdd = item; return t.id
            },
            markDone: function(id) { var t = p.get(id); if (!t || t.status !== "open") return false; t.done_proposed = 1; return true },
            reopen: function(id) { var t = p.get(id); if (!t || t.status !== "done") return false; t.status = "open"; t.done_by = ""; t.done_at = 0; return true }
        }
        return p
    }
    function run(p, name, args) {
        var out = null
        T.executeTodoTool(p, name, args, function(text, isError) { out = { text: text, err: isError } })
        return out
    }

    Component.onCompleted: {
        // definitions
        check("defs off when disabled", T.todoToolDefinitions({ enabled: false }).length === 0)
        check("defs off when null", T.todoToolDefinitions(null).length === 0)
        var names = T.todoToolDefinitions({ enabled: true, unattended: false }).map(function(d) { return d.function.name })
        check("attended: 4 tools", names.join(",") === "todo_list,todo_add,todo_done,todo_reopen", names.join(","))
        var namesU = T.todoToolDefinitions({ enabled: true, unattended: true }).map(function(d) { return d.function.name })
        check("unattended: no reopen", namesU.join(",") === "todo_list,todo_add,todo_done", namesU.join(","))
        check("no edit/delete tool", names.indexOf("todo_delete") < 0 && names.indexOf("todo_edit") < 0)
        check("isTodoTool", T.isTodoTool("todo_add") && !T.isTodoTool("todos") && !T.isTodoTool("chat_list"))

        // dates
        check("valid date", T.todoValidDate("2026-12-24") === "2026-12-24")
        check("valid date trimmed", T.todoValidDate(" 2026-12-24 ") === "2026-12-24")
        check("invalid Feb 30", T.todoValidDate("2026-02-30") === null)
        check("invalid format", T.todoValidDate("24.12.2026") === null && T.todoValidDate("2026-12-24T10:00") === null)
        check("leap day", T.todoValidDate("2028-02-29") === "2028-02-29" && T.todoValidDate("2027-02-29") === null)

        // add: attended -> open
        var p = mkProvider(false)
        var r = run(p, "todo_add", { title: "  Reply to   Anna ", due: "2026-12-20", source: "mail 42" })
        check("add attended ok", !r.err && /^Added to-do #1 "Reply to Anna" \(due 2026-12-20\)\.$/.test(r.text), r.text)
        check("add attended status open", p.rows[0].status === "open" && p.lastAdd.status === "open")
        check("add collapsed title", p.rows[0].title === "Reply to Anna")
        check("add keeps source", p.rows[0].source === "mail 42")
        // duplicate (case-insensitive)
        r = run(p, "todo_add", { title: "reply to anna" })
        check("duplicate refused", !r.err && r.text.indexOf("Not added") === 0 && p.rows.length === 1, r.text)
        // validation
        r = run(p, "todo_add", { title: "   " })
        check("empty title error", r.err)
        var long = ""; for (var i = 0; i < 201; i++) long += "x"
        r = run(p, "todo_add", { title: long })
        check("title > 200 error", r.err && r.text.indexOf("too long") >= 0, r.text)
        var t200 = long.substring(0, 200)
        r = run(p, "todo_add", { title: t200 })
        check("title = 200 ok", !r.err, r.text)
        var n2001 = ""; for (i = 0; i < 2001; i++) n2001 += "n"
        r = run(p, "todo_add", { title: "Notes too long", notes: n2001 })
        check("notes > 2000 error", r.err)
        r = run(p, "todo_add", { title: "Bad date", due: "2026-13-01" })
        check("bad due error", r.err && r.text.indexOf("YYYY-MM-DD") >= 0, r.text)
        r = run(p, "todo_add", { title: "Empty due ok", due: "" })
        check("empty due accepted", !r.err && p.lastAdd.due === "", r.text)

        // add: unattended -> proposed
        var u = mkProvider(true)
        r = run(u, "todo_add", { title: "Pay invoice", due: "2026-12-31" })
        check("add unattended -> proposed", !r.err && u.rows[0].status === "proposed" && r.text.indexOf("Suggested to-do #1") === 0, r.text)
        r = run(u, "todo_add", { title: "PAY INVOICE" })
        check("duplicate of a proposed item refused", r.text.indexOf("Not added") === 0)
        r = run(u, "todo_done", { id: 1 })
        check("done on proposed refused", r.err && u.rows[0].status === "proposed" && u.rows[0].done_proposed === 0, r.text)
        r = run(u, "todo_reopen", { id: 1 })
        check("reopen unavailable unattended", r.err)

        // done: only proposes
        r = run(p, "todo_done", { id: 1 })
        check("done -> proposal only", !r.err && p.rows[0].status === "open" && p.rows[0].done_proposed === 1, r.text)
        check("done text says user must confirm", r.text.indexOf("NOT marked done") >= 0 && r.text.indexOf("must confirm") >= 0)
        r = run(p, "todo_done", { id: 1 })
        check("done twice", !r.err && r.text.indexOf("already suggested") >= 0 && p.rows[0].status === "open", r.text)
        r = run(p, "todo_done", { id: 99 })
        check("done unknown id", r.err && r.text.indexOf("no to-do #99") >= 0, r.text)
        r = run(p, "todo_done", { id: "abc" })
        check("done non-numeric id", r.err)
        r = run(p, "todo_done", { id: "1" })
        check("done string id parsed", !r.err)
        var neverDone = p.rows.every(function(t) { return t.status !== "done" })
        check("tool never sets done", neverDone)

        // reopen
        p.rows[0].status = "done"; p.rows[0].done_at = 5; p.rows[0].done_by = "user"; p.rows[0].done_proposed = 0
        r = run(p, "todo_reopen", { id: 1 })
        check("reopen done -> open", !r.err && p.rows[0].status === "open", r.text)
        r = run(p, "todo_reopen", { id: 1 })
        check("reopen open -> no change", !r.err && r.text.indexOf("is not done") >= 0, r.text)
        r = run(p, "todo_reopen", { id: 77 })
        check("reopen unknown id", r.err)

        // list
        var q = mkProvider(false)
        run(q, "todo_add", { title: "No date" })
        run(q, "todo_add", { title: "Later", due: "2026-12-30" })
        run(q, "todo_add", { title: "Overdue one", due: "2026-12-01" })
        run(q, "todo_add", { title: "Today one", due: "2026-12-21" })
        r = run(q, "todo_list", {})
        var lines = r.text.split("\n")
        check("list header has today", lines[0] === "Today is 2026-12-21.", lines[0])
        check("list order due then no date", lines[1].indexOf("Overdue one") > 0 && lines[2].indexOf("Today one") > 0
              && lines[3].indexOf("Later") > 0 && lines[4].indexOf("No date") > 0, r.text)
        check("overdue mark", lines[1].indexOf("due 2026-12-01 (overdue)") > 0, lines[1])
        check("today mark", lines[2].indexOf("due 2026-12-21 (today)") > 0, lines[2])
        check("origin mark", lines[1].indexOf("added by assistant") > 0)
        check("id first", lines[1].indexOf("#3") === 0, lines[1])
        run(q, "todo_done", { id: 2 })
        r = run(q, "todo_list", { status: "open" })
        check("suggested-done mark", r.text.indexOf("you suggested done") > 0, r.text)
        r = run(q, "todo_list", { status: "done" })
        check("done empty", r.text === "No done to-dos.", r.text)
        r = run(q, "todo_list", { status: "bogus" })
        check("bad status error", r.err)
        r = run(q, "todo_list", { limit: 2 })
        check("limit + more note", r.text.split("\n").length === 4 && r.text.indexOf("more items not shown") > 0, r.text)
        var e = mkProvider(false)
        check("empty list", run(e, "todo_list", {}).text === "No open to-dos.")
        check("disabled -> error", run({ enabled: false }, "todo_list", {}).err)
        check("unknown tool", run(q, "todo_frob", {}).err)
        // format of a done row
        var line = T.todoFormatLine({ id: 9, status: "done", done_at: new Date(2026, 11, 20, 12).getTime(), due: "2026-12-01", title: "A\nB", origin: "user", done_proposed: 0, source: "" }, "2026-12-21")
        check("done line: no overdue, one line", line === "#9  [done 2026-12-20]  due 2026-12-01  A B", line)

        // hook through FolderTools via LLMApi scope
        var cfg = { folders: [], todos: mkProvider(false) }
        var defs = L.assistantToolDefinitions(cfg).map(function(d) { return d.function.name })
        check("assistantToolDefinitions includes todo tools", defs.indexOf("todo_add") >= 0 && defs.indexOf("todo_reopen") >= 0, defs.join(","))
        check("assistantToolDefinitions without todos cfg", L.assistantToolDefinitions({ folders: [] }).length === 0)
        check("isAssistantTool(todo_done)", L.isAssistantTool("todo_done"))
        var res = null
        L.executeAssistantTool(cfg, "todo_add", { title: "Via hook" }, function(t, err) { res = { t: t, err: err } })
        check("executeAssistantTool dispatches", res && !res.err && cfg.todos.rows.length === 1, res ? res.t : "")
        // the tool line template has no argument for to-do tools
        var tl = L.compactToolLine({ todo_add: "To-dos: add an item" }, "todo_add", { title: "x" })
        check("tool line", tl === "🔧 To-dos: add an item", tl)

        console.log("RESULT: " + fails + " failures")
        Qt.quit()
    }
}
