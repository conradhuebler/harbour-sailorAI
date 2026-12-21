// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Headless tests of js/TodoReminders.js (which to-dos get a reminder at their due time, the
// timer arming) and of the due_time argument of todo_add / the todo_list line in TodoTools.js.
// Run from a tree where ../../qml is the app's qml dir (see run.sh). Claude Generated
import QtQuick
import "../../qml/js/TodoReminders.js" as R
import "../../qml/js/TodoTools.js" as T

Item {
    property int fails: 0
    function check(name, cond, info) {
        if (!cond) fails++
        console.log((cond ? "PASS " : "FAIL ") + name + (info !== undefined ? "  [" + info + "]" : ""))
    }
    function ids(list) { return list.map(function(t) { return t.id }).join(",") }
    function todo(id, due, time, extra) {
        var t = { id: id, title: "t" + id, status: "open", due: due, due_time: time, reminded_at: 0, done_proposed: 0 }
        for (var k in extra) t[k] = extra[k]
        return t
    }
    // In-memory provider as in tests/qml/todo_test.qml, keeping due_time
    function mkProvider(unattended, remindersOn) {
        var rows = []
        var p = {
            enabled: true, unattended: unattended, today: "2026-12-21", rows: rows, remindersOn: remindersOn,
            list: function(which, limit) { return rows.filter(function(t) { return t.status === which }) },
            get: function(id) { return null },
            add: function(item) {
                rows.push({ id: rows.length + 1, title: item.title, due: item.due, due_time: item.due_time,
                            status: item.status, origin: "assistant", done_proposed: 0, source: "" })
                p.lastAdd = item
                return rows.length
            }
        }
        return p
    }
    function run(p, name, args) {
        var out = null
        T.executeTodoTool(p, name, args, function(text, isError) { out = { text: text, err: isError } })
        return out
    }

    Component.onCompleted: {
        // --- validTime / dueAt
        check("validTime 18:00", R.validTime("18:00") === "18:00")
        check("validTime pads 9:05", R.validTime(" 9:05 ") === "09:05")
        check("validTime 00:00 / 23:59", R.validTime("00:00") === "00:00" && R.validTime("23:59") === "23:59")
        check("validTime rejects 24:00, 12:60, 1800, 6pm, 18:0, 18:00:00, empty",
              R.validTime("24:00") === null && R.validTime("12:60") === null && R.validTime("1800") === null
              && R.validTime("6pm") === null && R.validTime("18:0") === null && R.validTime("18:00:00") === null
              && R.validTime("") === null && R.validTime(null) === null)
        var at = R.dueAt("2026-12-21", "18:30")
        check("dueAt local time", at === new Date(2026, 11, 21, 18, 30, 0, 0).getTime(), at)
        check("dueAt needs date and time", R.dueAt("2026-12-21", "") === 0 && R.dueAt("", "18:30") === 0)
        check("dueAt invalid date", R.dueAt("2026-02-30", "10:00") === 0)

        // --- dueReminders boundaries (due 2026-12-21 18:30 local)
        var T0 = at
        var base = [todo(1, "2026-12-21", "18:30")]
        check("exactly at due time -> due", ids(R.dueReminders(base, T0)) === "1")
        check("1 s before -> not due", ids(R.dueReminders(base, T0 - 1000)) === "")
        check("1 s after -> due", ids(R.dueReminders(base, T0 + 1000)) === "1")
        check("exactly 24 h old -> still due", ids(R.dueReminders(base, T0 + 24 * 3600000)) === "1")
        check("24 h + 1 ms old -> skipped", ids(R.dueReminders(base, T0 + 24 * 3600000 + 1)) === "")
        check("25 h old -> skipped", ids(R.dueReminders(base, T0 + 25 * 3600000)) === "")
        check("already reminded -> skipped", ids(R.dueReminders([todo(1, "2026-12-21", "18:30", { reminded_at: T0 })], T0 + 1000)) === "")
        check("no time -> never", ids(R.dueReminders([todo(1, "2026-12-21", "")], T0 + 3600000)) === "")
        check("no date (time left over) -> never", ids(R.dueReminders([todo(1, "", "18:30")], T0 + 1000)) === "")
        check("proposed excluded", ids(R.dueReminders([todo(1, "2026-12-21", "18:30", { status: "proposed" })], T0 + 1000)) === "")
        check("done excluded", ids(R.dueReminders([todo(1, "2026-12-21", "18:30", { status: "done" })], T0 + 1000)) === "")
        check("done suggested (still open) included",
              ids(R.dueReminders([todo(1, "2026-12-21", "18:30", { done_proposed: 1 })], T0 + 1000)) === "1")
        check("bad input -> []", R.dueReminders(null, T0).length === 0 && R.dueReminders([null, {}], T0).length === 0)
        var mixed = [todo(5, "2026-12-21", "18:30"), todo(3, "2026-12-21", "08:00"), todo(4, "2026-12-21", "18:30"),
                     todo(6, "2026-12-21", "19:00"), todo(7, "2026-12-20", "17:00")]
        check("several due: sorted by due time, then id; future and >24 h left out",
              ids(R.dueReminders(mixed, T0)) === "3,4,5", ids(R.dueReminders(mixed, T0)))

        // --- nextReminderAt / timerInterval
        check("next: none -> 0", R.nextReminderAt([], T0) === 0 && R.nextReminderAt([todo(1, "2026-12-21", "")], T0) === 0)
        check("next: future -> its time", R.nextReminderAt([todo(1, "2026-12-21", "19:00"), todo(2, "2026-12-22", "07:00")], T0)
              === R.dueAt("2026-12-21", "19:00"))
        check("next: one due now -> now", R.nextReminderAt([todo(1, "2026-12-21", "19:00"), todo(2, "2026-12-21", "18:00")], T0) === T0)
        check("next: only >24 h old -> 0", R.nextReminderAt([todo(1, "2026-12-19", "18:00")], T0) === 0)
        check("next: reminded ignored", R.nextReminderAt([todo(1, "2026-12-21", "19:00", { reminded_at: 5 })], T0) === 0)
        check("interval: none -> 0", R.timerInterval(0, T0, 1000, 600000) === 0)
        check("interval: due now -> min", R.timerInterval(T0, T0, 1000, 600000) === 1000)
        check("interval: in 90 s -> 90 s", R.timerInterval(T0 + 90000, T0, 1000, 600000) === 90000)
        check("interval: in 5 h -> cap", R.timerInterval(T0 + 5 * 3600000, T0, 1000, 600000) === 600000)

        // --- TodoTools: due_time
        check("todo_add offers due_time", JSON.stringify(T.todoToolDefinitions({ enabled: true })[1].function.parameters.properties.due_time) !== undefined
              && T.todoToolDefinitions({ enabled: true })[1].function.parameters.properties.due_time.type === "string")
        check("todoValidTime same rule", T.todoValidTime("9:05") === "09:05" && T.todoValidTime("25:00") === null)
        var p = mkProvider(false, true)
        var r = run(p, "todo_add", { title: "Call Bob", due: "2026-12-21", due_time: "18:00" })
        check("add with time ok", !r.err && p.lastAdd.due_time === "18:00" && r.text.indexOf("(due 2026-12-21 at 18:00)") > 0, r.text)
        check("add with time: says it notifies", r.text.indexOf("notifies the user at that time") > 0, r.text)
        r = run(p, "todo_add", { title: "Pad", due: "2026-12-21", due_time: " 7:15 " })
        check("time normalised", !r.err && p.lastAdd.due_time === "07:15", r.text)
        r = run(p, "todo_add", { title: "No date", due_time: "18:00" })
        check("time without date -> error", r.err && r.text.indexOf("needs a due date") >= 0 && p.rows.length === 2, r.text)
        var bad = ["24:00", "18:60", "6pm", "18.00", "1800", "tomorrow"]
        for (var i = 0; i < bad.length; i++) {
            r = run(p, "todo_add", { title: "Bad " + i, due: "2026-12-21", due_time: bad[i] })
            check("bad time '" + bad[i] + "' -> error", r.err && r.text.indexOf("HH:MM") >= 0, r.text)
        }
        check("nothing saved for bad times", p.rows.length === 2)
        r = run(p, "todo_add", { title: "Empty time", due: "2026-12-21", due_time: "" })
        check("empty time = no time", !r.err && p.lastAdd.due_time === "" && r.text.indexOf("notifies") < 0, r.text)
        r = run(p, "todo_add", { title: "No time at all", due: "2026-12-21" })
        check("no time: text as before", !r.err && /^Added to-do #\d+ "No time at all" \(due 2026-12-21\)\.$/.test(r.text), r.text)
        var off = mkProvider(false, false)
        r = run(off, "todo_add", { title: "Off", due: "2026-12-21", due_time: "18:00" })
        check("notifications off: result says no notification", !r.err && r.text.indexOf("No notification will come") > 0, r.text)
        var unk = mkProvider(false, undefined)
        r = run(unk, "todo_add", { title: "Unknown", due: "2026-12-21", due_time: "18:00" })
        check("switch unknown: no claim either way", !r.err && r.text.indexOf("notif") < 0, r.text)
        var u = mkProvider(true, true)
        r = run(u, "todo_add", { title: "Unattended", due: "2026-12-22", due_time: "08:00" })
        check("unattended -> proposed, keeps time, says no reminder before accept",
              !r.err && u.rows[0].status === "proposed" && u.rows[0].due_time === "08:00"
              && r.text.indexOf("no reminder unless the user accepts") > 0, r.text)
        // list line
        var line = T.todoFormatLine({ id: 4, status: "open", due: "2026-12-21", due_time: "18:00", title: "Call", origin: "user", done_proposed: 0, source: "" }, "2026-12-21")
        check("list line with time", line === "#4  due 2026-12-21 18:00 (today)  Call", line)
        line = T.todoFormatLine({ id: 4, status: "open", due: "2026-12-21", due_time: "", title: "Call", origin: "user", done_proposed: 0, source: "" }, "2026-12-21")
        check("list line without time unchanged", line === "#4  due 2026-12-21 (today)  Call", line)

        console.log("RESULT: " + fails + " failures")
        Qt.quit()
    }
}
