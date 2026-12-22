// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Headless tests of js/TaskScheduling.js: what the scheduler does with a due assistant task
// (decision "A" of Dec 22, 2026: start in the background; the old rule Q4 in front), the
// "Start in the background" default for old rows (NULL = on) and the failure counter of the day.
// Also the `background` column on the REAL components/SimpleDatabase.qml (run-tests.sh sets
// XDG_DATA_HOME to a temp dir). The timers, the page stack and the wake are Silica/device only.
// Claude Generated
import QtQuick
import "../../qml/components"
import "../../qml/js/TaskScheduling.js" as S

Item {
    property int fails: 0
    function check(name, cond, info) {
        if (!cond) fails++
        console.log((cond ? "PASS " : "FAIL ") + name + (info !== undefined ? "  [" + info + "]" : ""))
    }
    function task(extra) {
        var t = { id: 1, name: "Morning briefing", assistant: 1, schedule: "07:30", dest: "day",
                  last_auto_day: "2026-12-21", background: null, provider_alias: "a", model_name: "m" }
        for (var k in extra) t[k] = extra[k]
        return t
    }
    function st(extra) {
        var s = { task: task(), day: "2026-12-22", front: "", appActive: false, providerOk: true, modelOk: true,
                  chatBusy: false, dayBusy: false, runBusy: false, failuresToday: 0 }
        for (var k in extra) s[k] = extra[k]
        return s
    }
    function is(name, state, action, reason) {
        var d = S.decide(state)
        check(name, d.action === action && (reason === undefined || d.reason === reason), d.action + "/" + d.reason)
    }

    Component { id: dbC; SimpleDatabase {} }
    property var db: null
    function row(taskId) {
        var all = db.loadTasks()
        for (var i = 0; i < all.length; i++) if (all[i].id === Number(taskId)) return all[i]   // insertId may be a string
        return null
    }

    Component.onCompleted: {
        // --- backgroundOn: NULL/absent = on for a scheduled assistant task, explicit 0 = off
        check("backgroundOn NULL (old row) = on", S.backgroundOn(task({ background: null })))
        check("backgroundOn absent = on", S.backgroundOn({ id: 1, assistant: 1, schedule: "07:30" }))
        check("backgroundOn 1 = on", S.backgroundOn(task({ background: 1 })))
        check("backgroundOn 0 = off", !S.backgroundOn(task({ background: 0 })))
        check("backgroundOn without schedule = off", !S.backgroundOn(task({ schedule: "" })))
        check("backgroundOn normal task = off", !S.backgroundOn(task({ assistant: 0 })))

        // --- in front: the old rule (Q4), whatever the switch says
        is("chat in front, free -> inChat", st({ front: "chat" }), "inChat", "chat-in-front")
        is("chat in front, busy -> wait", st({ front: "chat", chatBusy: true }), "wait", "chat-busy")
        is("chat in front, switch off -> inChat (old rule)", st({ front: "chat", task: task({ background: 0 }) }), "inChat")
        is("chat in front, own dest -> open", st({ front: "chat", task: task({ dest: "own" }) }), "open")
        is("tab in front -> open", st({ front: "tab" }), "open", "assistant-in-front")
        is("tab in front, no provider -> skip", st({ front: "tab", providerOk: false }), "skip", "no-provider")
        is("tab in front, no model -> open (old rule checks the alias only)", st({ front: "tab", modelOk: false }), "open")
        is("tab in front, runBusy -> open (old rule unchanged)", st({ front: "tab", runBusy: true }), "open")
        is("tab in front, failed twice -> open (old rule unchanged)", st({ front: "tab", failuresToday: 2 }), "open")

        // --- nothing of the assistant in front
        is("background on, app minimised -> background", st({}), "background", "background")
        is("background on, other page in front -> background", st({ appActive: true }), "background")
        is("background NULL (old briefing) -> background", st({ task: task({ background: null }) }), "background")
        is("background off -> wait (old rule)", st({ task: task({ background: 0 }) }), "wait", "not-in-front")
        is("background on, ran today -> skip", st({ task: task({ last_auto_day: "2026-12-22" }) }), "skip", "ran-today")
        is("ran today wins in front too", st({ front: "tab", task: task({ last_auto_day: "2026-12-22" }) }), "skip", "ran-today")
        is("failed once today -> still background", st({ failuresToday: 1 }), "background")
        is("failed twice today -> wait (old rule)", st({ failuresToday: 2 }), "wait", "failed-today")
        is("failed twice, switch off -> wait not-in-front", st({ failuresToday: 2, task: task({ background: 0 }) }), "wait", "not-in-front")
        is("another scheduled run going -> wait", st({ runBusy: true }), "wait", "run-busy")
        is("today's chat live (answering or open) -> wait", st({ dayBusy: true }), "wait", "day-busy")
        is("today's chat live, own dest -> background", st({ dayBusy: true, task: task({ dest: "own" }) }), "background")
        is("no provider -> skip", st({ providerOk: false }), "skip", "no-provider")
        is("no model -> skip", st({ modelOk: false }), "skip", "no-provider")
        is("no task -> skip", st({ task: null }), "skip", "no-task")

        // --- failure counter of the day
        check("failuresOn empty = 0", S.failuresOn("", "2026-12-22") === 0)
        check("failuresOn other day = 0", S.failuresOn("2026-12-21|5", "2026-12-22") === 0)
        check("failuresOn garbage = 0", S.failuresOn("x|y", "2026-12-22") === 0)
        var f = S.addFailure("", "2026-12-22")
        check("addFailure first", f === "2026-12-22|1" && S.failuresOn(f, "2026-12-22") === 1, f)
        f = S.addFailure(f, "2026-12-22")
        check("addFailure second reaches the limit", S.failuresOn(f, "2026-12-22") === S.MAX_FAILURES_PER_DAY, f)
        check("addFailure on a new day starts at 1", S.addFailure("2026-12-21|7", "2026-12-22") === "2026-12-22|1")

        // --- the background column on the real database
        db = dbC.createObject(null)
        var id1 = db.createTask("Briefing", "p", "a", "m", -1, -1, true, "23:59", "day")
        var id2 = db.createTask("Quiet", "p", "a", "m", -1, -1, true, "23:59", "day", false)
        var id3 = db.createTask("Loud", "p", "a", "m", -1, -1, true, "23:59", "own", true)
        check("db: created without the argument -> NULL -> on", row(id1).background === null && S.backgroundOn(row(id1)), String(row(id1).background))
        check("db: created off -> 0", row(id2).background === 0 && !S.backgroundOn(row(id2)))
        check("db: created on -> 1", row(id3).background === 1 && S.backgroundOn(row(id3)))
        db.updateTask(id3, "Loud", "p2", "a", "m", -1, -1, true, "23:59", "own")
        check("db: update without the argument keeps it", row(id3).background === 1 && row(id3).prompt === "p2")
        db.updateTask(id3, "Loud", "p2", "a", "m", -1, -1, true, "23:59", "own", false)
        check("db: update sets it off", row(id3).background === 0)
        db.updateTask(id2, "Quiet", "p", "a", "m", -1, -1, true, "23:59", "day", true)
        check("db: update sets it on", row(id2).background === 1)

        console.log("RESULT: " + fails + " failures")
        Qt.quit()
    }
}
