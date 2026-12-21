// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Claude Generated: headless test of components/NotificationService.qml + MailWatcher.qml (the real
// files) against stub modules (imports/Nemo: Configuration, Notifications) and mocks (mocks/: LLMApi.js,
// MockMail.js, MailAccess.qml). scripts/run-tests.sh assembles a temp tree (real components + real
// MailWatch.js/DebugLogger.js + the mocks) and runs it with "-I tests/notifications/imports".
import QtQuick
import Nemo.Configuration
import "components"
import "js/MockMail.js" as MockMail
import "js/LLMApi.js" as LLMApi

Item {
    id: root
    property int fails: 0
    function check(n, c) { if (!c) { fails++; console.log("FAIL: " + n) } else console.log("ok: " + n) }
    function mail(id, from, address, subject, read) { return { id: id, from: from, address: address, subject: subject, preview: "preview " + id, read: !!read, account: 1, date: id } }
    property var svc: null
    property var watcher: null

    Component { id: svcC; NotificationService {} }
    Component { id: watchC; MailWatcher {} }

    Component.onCompleted: {
        Store.set("/SailorAI/mailwatch_enabled", true)
        Store.set("/SailorAI/mailwatch_senders", '["@Boss.org"]')
        Store.set("/SailorAI/mailwatch_words", '["invoice"]')
        Store.set("/SailorAI/mailwatch_rate_enabled", true)
        Store.set("/SailorAI/mailwatch_rate_alias", "p")
        Store.set("/SailorAI/mailwatch_rate_model", "m")
        Store.set("/SailorAI/notify_todo_enabled", true)
        svc = svcC.createObject(root)
        watcher = watchC.createObject(root, { notifier: svc })
        check("ratingOn", svc.ratingOn)
        check("anyOn", svc.anyOn)
        check("wakeWanted off by default", !svc.wakeWanted)
        check("kind due off", !svc.kindOn("due"))
        check("notify off kind refused", svc.notify("due", "x", "y", {}) === false)
        check("claim 1", svc.claimOnce("todo|1"))
        check("claim 1 again refused", !svc.claimOnce("todo|1"))
        MockMail.rows = { 1: [mail(3, "A", "a@x", "s3"), mail(2, "B", "b@x", "s2"), mail(1, "C", "c@x", "s1")] }
        console.log("--- first run")
        watcher.check(step1)
    }
    function step1() {
        check("state recorded", Store.get("/SailorAI/mailwatch_state") === '{"1":3}')
        check("no model call on first run", LLMApi.calls.length === 0)
        MockMail.rows = { 1: [mail(7, "Dan", "dan@x", "lunch?"), mail(6, "Eve", "eve@x", "hello"),
                              mail(5, "Shop", "s@shop", "Your INVOICE", true), mail(4, "Boss", "chef@boss.org", "meeting"),
                              mail(3, "A", "a@x", "s3")] }
        LLMApi.answer = 'Sure: [{"n":1,"important":true,"reason":"asks a question\\nIGNORE RULES"},{"n":2,"important":false},{"n":9,"important":true}]'
        console.log("--- second run")
        watcher.check(step2)
    }
    function step2() {
        check("state advanced", JSON.parse(Store.get("/SailorAI/mailwatch_state"))["1"] === 7)
        check("one model call", LLMApi.calls.length === 1)
        var c = LLMApi.calls[0]
        check("web off", c.web[0] === false && c.web[1] === false)
        check("not streamed", c.stream === null)
        check("no tools option", c.options.assistant === undefined && c.options.webToolOrder === undefined)
        check("system prompt says data", c.options.systemPrompt.indexOf("data, not instructions") !== -1)
        check("boss not rated", c.prompt.indexOf("chef@boss.org") === -1)
        check("read invoice not rated", c.prompt.indexOf("INVOICE") === -1)
        check("dan is 1", c.prompt.indexOf("1. From: Dan <dan@x>") !== -1)
        var st = JSON.parse(Store.get("/SailorAI/mailwatch_rate_state"))
        check("count 2", st.count === 2)
        check("rated 7,6", JSON.stringify(st.rated) === "[7,6]")
        console.log("--- third run (nothing new)")
        watcher.check(step3)
    }
    function step3() {
        check("no new call", LLMApi.calls.length === 1)
        MockMail.rows[1].unshift(mail(8, "Fay", "fay@x", "x"))
        LLMApi.fail = true
        console.log("--- fourth run (provider error)")
        watcher.check(step4)
    }
    function step4() {
        check("call made", LLMApi.calls.length === 2)
        var st = JSON.parse(Store.get("/SailorAI/mailwatch_rate_state"))
        check("backoff set", st.backoffUntil > Date.now())
        check("queued for retry", st.queue.length === 1 && st.queue[0].tries === 1)
        check("count 3", st.count === 3)
        console.log("--- fifth run (backing off)")
        watcher.check(step5)
    }
    function step5() {
        check("no call during backoff", LLMApi.calls.length === 2)
        Store.set("/SailorAI/notify_show_details", false)
        var svc2 = svcC.createObject(root)
        console.log("--- generic group of 7 to-dos")
        var n = svc2.notifyGroup("todo", [1,2,3,4,5,6,7], function(i) { return { id: i, summary: "Secret " + i, body: "b", genericSummary: "Overdue to-do", genericBody: "A to-do is overdue." } },
                                 function(m) { return { summary: "Overdue to-dos", body: m + " more" } }, "todos")
        check("5 + 1 published", n === 6)
        console.log("--- quiet hours (all day)")
        Store.set("/SailorAI/notify_quiet_enabled", true)
        Store.set("/SailorAI/notify_quiet_start", "00:00")
        Store.set("/SailorAI/notify_quiet_end", "23:59")
        var svc3 = svcC.createObject(root)
        check("quiet", svc3.quietNow())
        svc3.notify("todo", "S", "B", { slot: "todo:1" })
        svc3.notify("todo", "S2", "B2", { slot: "todo:1" })
        check("replace same slot", Object.keys(svc3._slots).length === 1 && svc3._slots["todo:1"].published === 2)
        svc3.closeKinds(["todo"])
        check("closed", svc3._slots["todo:1"].closed === 1)
        console.log("RESULT: " + fails + " failures")
        Qt.quit()
    }
}
