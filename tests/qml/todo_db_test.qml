// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Headless test of the REAL components/SimpleDatabase.qml (QtQuick.LocalStorage in qml6):
// migration of an old todos table (due_time, reminded_at added, rows kept), create/update with a
// due time, ordering, reminded_at reset on date/time change and on reopen, the reminder query and
// the todoDataChanged signal. run.sh sets XDG_DATA_HOME to a temp dir, so the database is a
// fresh file there (never the phone's or the desktop user's). Claude Generated
import QtQuick
import QtQuick.LocalStorage
import "../../qml/components"
import "../../qml/js/TodoReminders.js" as R

Item {
    id: root
    property int fails: 0
    property int signals: 0
    function check(name, cond, info) {
        if (!cond) fails++
        console.log((cond ? "PASS " : "FAIL ") + name + (info !== undefined ? "  [" + info + "]" : ""))
    }
    function titles(list) { return list.map(function(t) { return t.title }).join(",") }

    Component { id: dbC; SimpleDatabase {} }

    Component.onCompleted: {
        // An "old" database: todos table without the new columns, one row in it
        var raw = LocalStorage.openDatabaseSync("SailorAI", "1.0", "SailorAI Database", 1000000)
        raw.transaction(function(tx) {
            tx.executeSql('CREATE TABLE IF NOT EXISTS todos (id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT, notes TEXT, due TEXT, '
                          + 'status TEXT, origin TEXT, done_by TEXT, done_proposed INTEGER, created_at INTEGER, '
                          + 'updated_at INTEGER, done_at INTEGER, source TEXT)')
            tx.executeSql("INSERT INTO todos (title, due, status, origin, done_proposed, created_at, updated_at) VALUES ('old item', '2026-12-21', 'open', 'user', 0, 1, 1)")
        })
        var db = dbC.createObject(root)
        db.todoDataChanged.connect(function() { root.signals++ })
        var cols = []
        raw.transaction(function(tx) {   // PRAGMA is refused in a read-only transaction
            var rs = tx.executeSql("PRAGMA table_info(todos)")
            for (var i = 0; i < rs.rows.length; i++) cols.push(rs.rows.item(i).name)
        })
        check("migration adds due_time, reminded_at", cols.indexOf("due_time") >= 0 && cols.indexOf("reminded_at") >= 0, cols.join(","))
        var open0 = db.loadTodos("open", -1)
        check("old row kept, new fields empty", open0.length === 1 && open0[0].title === "old item"
              && open0[0].due_time === "" && open0[0].reminded_at === 0, JSON.stringify(open0[0]))
        // second bootstrap (next start) is harmless
        var db2 = dbC.createObject(root)
        check("bootstrap twice ok", db2.loadTodos("open", -1).length === 1)

        // create with and without time
        var s0 = signals
        var a = db.createTodo("evening", "", "2026-12-21", "user", "open", "", "18:00")
        var b = db.createTodo("morning", "", "2026-12-21", "user", "open", "", "8:05")
        var c = db.createTodo("no time", "", "2026-12-21", "user", "open", "")
        var d = db.createTodo("time but no date", "", "", "user", "open", "", "09:00")
        var e = db.createTodo("bad time", "", "2026-12-22", "user", "open", "", "25:00")
        var f = db.createTodo("tomorrow", "", "2026-12-22", "user", "open", "", "07:00")
        var p = db.createTodo("proposed timed", "", "2026-12-21", "assistant", "proposed", "", "06:00")
        check("signal on every create", signals - s0 === 7, signals - s0)
        check("time stored 24 h padded", db.getTodo(b).due_time === "08:05" && db.getTodo(a).due_time === "18:00")
        check("time without date dropped", db.getTodo(d).due_time === "" && db.getTodo(d).due === "")
        check("invalid time dropped", db.getTodo(e).due_time === "")
        check("reminded_at starts empty", db.getTodo(a).reminded_at === 0)

        // order: per day timed by time, then untimed (then age); no date last
        var order = titles(db.loadTodos("open", -1))
        check("open order", order === "morning,evening,old item,no time,tomorrow,bad time,time but no date", order)

        // reminder candidates: open, date + time, not reminded
        var cand = titles(db.loadTodoReminderCandidates())
        check("candidates", cand === "morning,evening,tomorrow", cand)
        var now = R.dueAt("2026-12-21", "18:00")
        check("due at 18:00 (with TodoReminders)", titles(R.dueReminders(db.loadTodoReminderCandidates(), now)) === "morning,evening")

        // mark reminded
        s0 = signals
        check("markTodoReminded", db.markTodoReminded(a, now) === true && db.getTodo(a).reminded_at === now)
        check("mark twice: no change", db.markTodoReminded(a, now + 5) === false && db.getTodo(a).reminded_at === now)
        check("signal on mark", signals - s0 === 1)
        check("reminded not a candidate", titles(db.loadTodoReminderCandidates()).indexOf("evening") < 0)
        check("mark a proposed item: no change", db.markTodoReminded(p, now) === false)

        // edit without changing date/time keeps reminded_at
        db.updateTodo(a, "evening (renamed)", "note", "2026-12-21", "18:00")
        check("edit title only keeps reminded_at", db.getTodo(a).reminded_at === now && db.getTodo(a).title === "evening (renamed)")
        db.updateTodo(a, "evening (renamed)", "note", "2026-12-21", "19:00")
        check("time change resets reminded_at", db.getTodo(a).reminded_at === 0 && db.getTodo(a).due_time === "19:00")
        db.markTodoReminded(a, now)
        db.updateTodo(a, "evening (renamed)", "note", "2026-12-23", "19:00")
        check("date change resets reminded_at", db.getTodo(a).reminded_at === 0)
        db.markTodoReminded(a, now)
        db.updateTodo(a, "evening (renamed)", "note", "2026-12-23", "")
        check("time removed resets and clears", db.getTodo(a).reminded_at === 0 && db.getTodo(a).due_time === "")
        db.updateTodo(a, "evening (renamed)", "note", "", "19:00")
        check("date cleared drops time", db.getTodo(a).due === "" && db.getTodo(a).due_time === "")

        // done / reopen
        db.markTodoReminded(b, now)
        db.setTodoDone(b, true)
        check("done keeps reminded_at", db.getTodo(b).reminded_at === now)
        db.setTodoDone(b, false)
        check("user untick resets reminded_at", db.getTodo(b).status === "open" && db.getTodo(b).reminded_at === 0)
        db.markTodoReminded(b, now)
        db.setTodoDone(b, true)
        db.reopenTodo(b)
        check("assistant reopen resets reminded_at", db.getTodo(b).status === "open" && db.getTodo(b).reminded_at === 0)

        // proposed: accept makes it a candidate
        check("proposed not a candidate", titles(db.loadTodoReminderCandidates()).indexOf("proposed timed") < 0)
        db.acceptProposedTodo(p)
        check("accepted proposed becomes a candidate", titles(db.loadTodoReminderCandidates()).indexOf("proposed timed") >= 0)

        // counts unchanged in meaning
        var cnt = db.todoCounts("2026-12-22")
        check("counts: overdue by date only", cnt.overdue === 4 && cnt.today === 2, JSON.stringify(cnt))

        console.log("RESULT: " + fails + " failures")
        Qt.quit()
    }
}
