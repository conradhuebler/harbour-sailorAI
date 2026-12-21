// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// End to end: executeTodoTool (TodoTools.js) over the REAL SimpleDatabase.qml with the same adapter object
// ChatPage builds for the assistant (list/get/add/markDone/reopen). Catches glue bugs between the tool and the
// database (a to-do the assistant "added" that never reached the list). Needs XDG_DATA_HOME (run-tests.sh). Claude Generated
import QtQuick
import "../../qml/components"
import "../../qml/js/TodoTools.js" as T

Item {
    id: root
    property int fails: 0
    function check(name, cond, info) {
        if (!cond) fails++
        console.log((cond ? "PASS " : "FAIL ") + name + (info !== undefined ? "  [" + info + "]" : ""))
    }
    Component { id: dbC; SimpleDatabase {} }

    Component.onCompleted: {
        var db = dbC.createObject(root)
        // the adapter exactly as ChatPage.assistantOptions() builds it
        var todos = {
            enabled: true, unattended: false,
            list: function(which, limit) { return db.loadTodos(which, limit); },
            get: function(id) { return db.getTodo(id); },
            add: function(item) { return db.createTodo(item.title, item.notes, item.due, "assistant", item.status, item.source, item.due_time); },
            remindersOn: true,
            markDone: function(id) { return db.setTodoDoneProposed(id, true); },
            reopen: function(id) { return db.reopenTodo(id); }
        }
        function run(name, args) {
            var out = null
            T.executeTodoTool(todos, name, args, function(text, isError) { out = { text: text, err: isError } })
            return out
        }
        var before = db.loadTodos("open", -1).length
        var r1 = run("todo_add", { title: "Plan A", due: "2026-12-22", notes: "Priorität 1" })
        check("add with due+notes succeeds", r1 && !r1.err, r1 && r1.text)
        var r2 = run("todo_add", { title: "Plan B", due: "2026-12-25", due_time: "08:59", notes: "x" })
        check("add with due_time succeeds", r2 && !r2.err, r2 && r2.text)
        var r3 = run("todo_add", { title: "Plan C" })
        check("add without due succeeds", r3 && !r3.err, r3 && r3.text)
        var after = db.loadTodos("open", -1)
        check("three new open rows in the DB", after.length === before + 3, before + " -> " + after.length)
        check("list tool shows them", (run("todo_list", {}).text || "").indexOf("Plan B") >= 0)
        check("due_time stored", after.filter(function(t) { return t.title === "Plan B" && t.due_time === "08:59" }).length === 1)
        var dup = run("todo_add", { title: "plan a" })
        check("duplicate title refused politely", dup && /already exists/.test(dup.text), dup && dup.text)
        console.log("RESULT: " + fails + " failures")
        Qt.quit()
    }
}
