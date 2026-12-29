// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Claude Generated (Dec 30, 2026): messages and chats (docs/CHAT_MODEL.md) on the REAL
// SimpleDatabase.qml (run-tests.sh gives it an own XDG_DATA_HOME): the conversion of an old
// database, a conversion that fails for one chat, messages an older version wrote since, saving,
// branches that share rows, deleting with sharing, variants, the chat_* tools, the summary by
// position and answers that were being written when the app ended. The page logic is in
// chat_branch_test.qml; the bubbles and menus need Silica: device only.
import QtQuick
import QtQuick.LocalStorage
import "../../qml/components"
import "../../qml/js/LLMApi.js" as L
import "../../qml/js/ExportFunctions.js" as Export

Item {
    id: root
    property int fails: 0
    property var raw
    function check(name, cond, info) {
        if (!cond) fails++
        console.log((cond ? "PASS " : "FAIL ") + name + (info !== undefined ? "  [" + info + "]" : ""))
    }
    Component { id: dbC; SimpleDatabase {} }

    function exec(sql, args) {
        var out = null
        raw.transaction(function(tx) { out = tx.executeSql(sql, args || []) })
        return out
    }
    function num(sql, args) { return exec("SELECT COUNT(*) AS n FROM " + sql, args).rows.item(0).n }
    function links(cid) {
        var rs = exec("SELECT position, message_id, active FROM chat_messages WHERE conversation_id = ? ORDER BY position, message_id", [cid])
        var out = []
        for (var i = 0; i < rs.rows.length; i++) { var r = rs.rows.item(i); out.push(r.position + ":" + r.message_id + (r.active ? "" : "-")) }
        return out.join(" ")
    }
    function texts(db, cid) { return db.loadMessages(cid).map(function(m) { return m.message }).join("|") }
    // What an older version of the app reads and writes
    function oldLoad(cid) {
        var rs = exec("SELECT * FROM messages WHERE conversation_id = ? ORDER BY timestamp", [cid]), out = []
        for (var i = 0; i < rs.rows.length; i++) out.push(rs.rows.item(i).message)
        return out.join("|")
    }
    function oldWrite(cid, role, text, time) {
        return parseInt(exec("INSERT INTO messages (conversation_id, role, message, timestamp) VALUES (?, ?, ?, ?)", [cid, role, text, time]).insertId, 10)
    }

    function testMigration() {
        raw = LocalStorage.openDatabaseSync("SailorAI", "1.0", "SailorAI Database", 1000000)
        raw.transaction(function(tx) {   // chats 1..3, their messages written in turns; chat 4 is empty
            tx.executeSql('CREATE TABLE conversations (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT, kind TEXT, day TEXT)')
            tx.executeSql('CREATE TABLE messages (id INTEGER PRIMARY KEY AUTOINCREMENT, conversation_id INTEGER, role TEXT, message TEXT, timestamp INTEGER, provider_alias TEXT, model_name TEXT, image_paths TEXT, display TEXT, thinking TEXT)')
            for (var c = 1; c <= 4; c++) tx.executeSql("INSERT INTO conversations (name) VALUES (?)", ["chat " + c])
            for (var i = 0; i < 12; i++) {
                tx.executeSql("INSERT INTO messages (conversation_id, role, message, timestamp, provider_alias, model_name, image_paths, thinking) VALUES (?, ?, ?, ?, 'al', 'm', ?, ?)",
                              [i % 3 + 1, i % 6 < 3 ? "user" : "bot", "text " + (i + 1), 1000 + i, i === 0 ? '["/a.jpg"]' : null, i === 3 ? "hm" : null])
            }
            tx.executeSql("INSERT INTO messages (conversation_id, role, message, timestamp) VALUES (77777, 'user', 'of a chat that does not exist', 5)")
            // The link table of an update that was cut off, refusing one message of chat 2
            tx.executeSql('CREATE TABLE chat_messages (conversation_id INTEGER, position INTEGER, message_id INTEGER, active INTEGER DEFAULT 1, PRIMARY KEY (conversation_id, position, message_id))')
            tx.executeSql("CREATE TRIGGER refuse BEFORE INSERT ON chat_messages WHEN NEW.message_id = 8 BEGIN SELECT RAISE(ABORT, 'refused'); END")
        })
        var before = [1, 2, 3].map(oldLoad)
        var db = dbC.createObject(root)
        check("conversion fails for one chat: none of its messages is linked", links(2) === "", links(2))
        check("... the others are converted", links(1) === "1:1 2:4 3:7 4:10" && links(3) === "1:3 2:6 3:9 4:12", links(1) + " / " + links(3))
        check("... it still opens completely", texts(db, 2) === before[1], texts(db, 2))
        var kept = db.saveMessage(2, "user", "typed meanwhile")
        check("... and a new message in it is stored", kept > 0 && texts(db, 2) === before[1] + "|typed meanwhile", texts(db, 2))
        exec("DROP TRIGGER refuse")
        db = dbC.createObject(root)
        check("next start converts it", links(2) === "1:2 2:5 3:8 4:11 5:" + kept, links(2))
        exec("DELETE FROM chat_messages WHERE conversation_id = 2 AND message_id IN (5, " + kept + ")")
        db = dbC.createObject(root)
        check("a chat with only some links is completed in the order of writing", links(2) === "1:2 2:5 3:8 4:11 5:" + kept, links(2))
        check("every chat loads as before", texts(db, 1) === before[0] && texts(db, 3) === before[2] && texts(db, 4) === "")
        var m = db.loadMessages(1)
        check("all fields kept", m[0].images_json === '["/a.jpg"]' && m[1].thinking === "hm" && m[1].model_name === "m" && m[1].timestamp === 1003
              && m[0].partial === 0 && m[2].position === 3 && m[2].variant_count === 1 && m[2].variant_index === 1, JSON.stringify(m[1]))
        check("no message is lost, also not one without a chat", num("messages") === 14)
        var all = links(1) + links(2) + links(3)
        dbC.createObject(root)
        check("another start changes nothing", links(1) + links(2) + links(3) === all && num("chat_messages") === 13)
        // An older version ran in between: a new chat, a message in an old one, one deleted
        exec("INSERT INTO conversations (name) VALUES ('by the old version')")
        oldWrite(5, "user", "new one", 2000)
        var later = oldWrite(1, "bot", "old version", 2001)
        exec("DELETE FROM messages WHERE id = 7")
        db = dbC.createObject(root)
        check("what an older version wrote is taken over", texts(db, 5) === "new one" && links(1) === "1:1 2:4 3:10 4:" + later, links(1))
        check("an older version reads its chats", oldLoad(1) === texts(db, 1))
    }

    function testChats() {
        var db = dbC.createObject(root)
        var a = db.createConversation("Trip")
        var u1 = db.saveMessage(a, "user", "u1"), b1 = db.saveMessage(a, "bot", "b1 needle", "al", "old-model")
        var u2 = db.saveMessage(a, "user", "u2"), b2 = db.saveMessage(a, "bot", "b2", "al", "new-model")
        check("saveMessage returns a number and links at the end", typeof b2 === "number" && links(a) === "1:" + u1 + " 2:" + b1 + " 3:" + u2 + " 4:" + b2, links(a))
        var row = function(id) { return db.loadConversations().filter(function(c) { return c.id == id })[0] }
        check("list: count, model of the last answer", row(a).message_count === 4 && row(a).last_model === "new-model" && row(a).last_activity > 0)

        // --- variants
        var before = num("messages")
        var v2 = db.saveMessage(a, "bot", "b2 again", "al", "third", null, "", "", { position: 4 })
        check("variant: the new one is shown, the old one kept", links(a) === "1:" + u1 + " 2:" + b1 + " 3:" + u2 + " 4:" + b2 + "- 4:" + v2, links(a))
        var last = db.loadMessages(a)[3]
        check("variant: place and own model", last.message === "b2 again" && last.variant_count === 2 && last.variant_index === 2 && last.model_name === "third")
        check("variant: the chat still has 4 messages", row(a).message_count === 4 && row(a).last_model === "third" && db.loadMessages(a).length === 4
              && db.chatsForTool(50, true).filter(function(c) { return c.id == a })[0].message_count === 4)
        check("variant: switch", db.setActiveVariant(a, b2) && texts(db, a) === "u1|b1 needle|u2|b2" && db.loadMessages(a)[3].variant_index === 1
              && num("chat_messages WHERE active = 1 AND conversation_id = ? AND position = 4", [a]) === 1)
        check("variant: hidden ones are not searched or read", db.searchMessagesForTool("b2 again", 9).length === 0 && JSON.stringify(db.messagesForTool(a)).indexOf("again") < 0)
        check("variant: export has the shown one", Export.formatMessages(db.loadMessages(a), "text").indexOf("again") < 0)
        check("variant: refused before the end", db.saveMessage(a, "bot", "x", "", "", null, "", "", { position: 2 }) === -1 && num("messages") === before + 1)
        var u3 = db.saveMessage(a, "user", "u3")
        check("variant: no switch once the chat goes on", !db.setActiveVariant(a, v2) && db.loadMessages(a)[3].id === b2 && db.variantsOf(a, b2).join() === b2 + "," + v2)
        db.deleteMessage(u3, a)
        check("... again after that message is deleted", db.setActiveVariant(a, v2) && db.setActiveVariant(a, b2))

        // --- branches
        var rows = num("messages")
        db.saveCompactionSummary(a, "covers u1 b1", b1)
        var f = db.forkConversation(a, u2, "Trip (branch)")
        check("branch: same rows, no copies", num("messages") === rows && links(f) === "1:" + u1 + " 2:" + b1 + " 3:" + u2, links(f))
        var info = db.conversationInfo(f)
        check("branch: a normal chat that knows its origin", info.kind === "" && info.name === "Trip (branch)" && db.forkOrigin(f).id == a
              && db.forkOrigin(f).messageId === u2 && db.forkOrigin(f).name === "Trip" && db.forkOrigin(a) === null)
        check("branch: the origin is unchanged", texts(db, a) === "u1|b1 needle|u2|b2")
        check("branch: the summary goes along", db.compactionState(f).summary === "covers u1 b1" && db.compactionState(f).summary_upto === b1)
        var early = db.forkConversation(a, u1, "short")
        check("branch before the end of the summary: without it", db.compactionState(early).summary === "" && db.compactionState(early).summary_upto === 0)
        var g = db.forkConversation(a, b2, "at an answer")
        check("branch: only the variant shown", links(g).split(" ").length === 4 && db.loadMessages(g)[3].variant_count === 1 && db.loadMessages(g)[3].id === b2)
        check("branch: at a message that is not in the chat", db.forkConversation(f, b2, "no") === 0)
        var fb = db.saveMessage(f, "bot", "b2 in the branch", "al", "m")
        check("branch goes on by itself", texts(db, f) === "u1|b1 needle|u2|b2 in the branch" && texts(db, a) === "u1|b1 needle|u2|b2")
        check("an older version still reads the origin", oldLoad(a).indexOf("u1|b1 needle|u2|b2") === 0, oldLoad(a))

        // --- chat tools
        var hits = db.searchMessagesForTool("needle", 10)
        check("search: a shared message is one hit, with its chats", hits.length === 1 && hits[0].conversation_id == a && hits[0].other_chats.join() === [f, g].map(Number).join(), JSON.stringify(hits))
        var said = ""
        L.executeAssistantTool({ folders: [], chats: { enabled: true, search: db.searchMessagesForTool, list: db.chatsForTool, read: db.messagesForTool } },
                               "chat_search", { query: "needle" }, function(text) { said = text })
        check("chat_search names them", said.split("\n").length === 1 && said.indexOf("#" + a + " (also in #" + f + ", #" + g + ")") === 0, said)
        check("chat_read of a branch is complete", db.messagesForTool(f).map(function(m) { return m.message }).join("|") === texts(db, f))

        // --- deleting
        var p1 = db.createProposal("event", { title: "shared" }, a, b1), p2 = db.createProposal("event", { title: "own" }, a, v2), p3 = db.createProposal("event", { title: "loose" }, a, 0)
        check("cards of a shared message show in the branch", db.loadConversationProposals(f).map(function(p) { return p.id }).join() === String(p1))
        check("delete in one chat only", db.deleteMessage(b1, f) && texts(db, f) === "u1|u2|b2 in the branch" && texts(db, a) === "u1|b1 needle|u2|b2" && num("messages WHERE id = ?", [b1]) === 1)
        check("... search keeps the other chats", db.searchMessagesForTool("needle", 10)[0].other_chats.join() === String(g))
        check("positions keep their order after a delete", db.saveMessage(f, "user", "more") > 0 && texts(db, f) === "u1|u2|b2 in the branch|more")
        db.deleteConversation(a)
        check("delete the origin: the branches keep their messages", texts(db, f) === "u1|u2|b2 in the branch|more" && texts(db, g) === "u1|b1 needle|u2|b2")
        check("... what only the origin had is gone", num("messages WHERE id = ?", [v2]) === 0 && num("chat_messages WHERE conversation_id = ?", [a]) === 0)
        check("... no origin to show any more", db.forkOrigin(f) === null && db.conversationInfo(a) === null)
        check("... a card goes with its message or stays with it", db.getProposal(p1).conversation_id === Number(g) && db.getProposal(p2) === null && db.getProposal(p3) === null)
        check("... a start does not bring anything back", !!dbC.createObject(root) && texts(db, g) === "u1|b1 needle|u2|b2" && links(a) === "")
        db.deleteConversation(g)
        check("a message goes with the last chat that has it", num("messages WHERE id IN (?, ?)", [b1, b2]) === 0 && num("messages WHERE id IN (?, ?)", [u1, u2]) === 2
              && db.getProposal(p1) === null)
        db.deleteConversation(f); db.deleteConversation(early)
        check("nothing left over", num("messages WHERE id >= ?", [u1]) === 0 && num("chat_messages l WHERE NOT EXISTS (SELECT 1 FROM messages m WHERE m.id = l.message_id)") === 0)

        // A branch first, then its origin's deleted message
        var o = db.createConversation("o"), x = db.saveMessage(o, "user", "x"), y = db.saveMessage(o, "bot", "y"), z = db.saveMessage(o, "bot", "y2", "", "", null, "", "", { position: 2 })
        var h = db.forkConversation(o, z, "h")
        db.deleteMessage(z, o)
        check("deleting an answer deletes all its variants here", texts(db, o) === "x" && num("messages WHERE id = ?", [y]) === 0 && texts(db, h) === "x|y2")
        dbC.createObject(root)
        check("... and it does not come back at the next start", texts(db, o) === "x" && links(o) === "1:" + x)
        db.deleteConversation(h)
        check("deleting the branch leaves the origin", texts(db, o) === "x" && num("messages WHERE id = ?", [z]) === 0)

        // --- assistant days, task runs
        var day = db.findOrCreateAssistantDay("2026-12-29", "Tue")
        var d1 = db.saveMessage(day, "user", "plan"), dv = db.saveMessage(day, "bot", "p1")
        db.saveMessage(day, "bot", "p2", "", "", null, "", "", { position: 2 })
        check("assistant day: counted by what is shown", db.loadAssistantDays()[0].message_count === 2 && db.previousAssistantDay("2026-12-30").id == day)
        var n = db.loadConversations().length
        var db2 = db.forkConversation(day, d1, "from the day")
        check("branch of a day is a normal chat", db.loadConversations().length === n + 1 && db.conversationInfo(db2).kind === "" && db.conversationInfo(db2).day === ""
              && db.loadAssistantDays().length === 1)
        var task = db.createTask("T", "p"), run = db.createTaskConversation("run", task)
        db.saveMessage(run, "user", "p"); var ra = db.saveMessage(run, "bot", "r", "al", "tm")
        check("task runs: count, model; a branch is no run", db.loadTaskRuns(task)[0].message_count === 2 && db.loadTaskRuns(task)[0].last_model === "tm"
              && db.forkConversation(run, ra, "b") > 0 && db.loadTaskRuns(task).length === 1)
        return db
    }

    // summary_upto is a message id, compared by its position in the chat
    function testPositions(db) {
        var c = db.createConversation("long"), ids = []
        for (var i = 0; i < 20; i++) ids.push(db.saveMessage(c, i % 2 ? "bot" : "user", "message " + i + new Array(400).join(" long")))
        check("positionOf", db.positionOf(c, ids[4]) === 5 && db.positionOf(c, 0) === 0 && db.positionOf(c, ids[0] - 1) === 0)
        db.deleteMessage(ids[4], c)
        check("positionOf a deleted message: the one before it", db.positionOf(c, ids[4]) === 4)
        // The order of the ids does not matter: message 6 is moved in front (as after a merge)
        exec("UPDATE chat_messages SET position = 0 WHERE conversation_id = ? AND message_id = ?", [c, ids[6]])
        exec("UPDATE chat_messages SET position = position + 1 WHERE conversation_id = ?", [c])
        var h = L.apiHistoryBefore(db.loadMessages(c), -1)
        var place = db.positionOf(c, ids[3])
        var plan = L.compactPlan("S", h, "next", { thresholdTokens: 3000, summary: "OLD", summaryUpto: ids[3], summaryUptoPosition: place })
        check("summary: new are only the messages behind its position", plan.mode === "summary" && plan.newMessages[0].id === ids[5]
              && plan.newMessages.every(function(m) { return m.position > place }), plan.newMessages.map(function(m) { return ids.indexOf(m.id) }).join())
        check("summary: stored is the id of the last one it covers", plan.uptoId === plan.newMessages[plan.newMessages.length - 1].id, ids.indexOf(plan.uptoId))
        plan = L.compactPlan("S", h, "next", { thresholdTokens: 3000, summary: "OLD", summaryUpto: plan.uptoId, summaryUptoPosition: db.positionOf(c, plan.uptoId) })
        check("summary: then it is current", plan.summaryFresh && plan.newMessages.length === 0)
        plan = L.compactPlan("S", h, "next", { thresholdTokens: 3000, summary: "", summaryUpto: 0, summaryUptoPosition: 0 })
        check("summary: the first one starts at the beginning", plan.newMessages[0].id === ids[6] && !plan.summaryFresh)
        plan = L.localPlan("S", h, "next", { thresholdTokens: 30000, summary: "OLD", summaryUpto: ids[3], summaryUptoPosition: place })
        check("economy mode: the same rule", plan.history[0].id === ids[5] && plan.summaryFresh)
    }

    function testPartial(db) {
        var c = db.createConversation("p")
        var u = db.saveMessage(c, "user", "question xyzzy")
        var b = db.saveMessage(c, "bot", "beg xyzzy", "al", "m", null, "", "", { partial: 1 })
        check("partial: linked, marked", db.loadMessages(c)[1].partial === 1 && db.loadMessages(c).length === 2)
        check("partial: not in the chat tools", db.messagesForTool(c).length === 1 && db.searchMessagesForTool("xyzzy", 5).length === 1
              && db.chatsForTool(50, true).filter(function(x) { return x.id == c })[0].message_count === 1)
        check("partial: no branch at it", db.forkConversation(c, b, "no") === 0)
        check("partial: update", db.updateMessage(b, "beginning", "hm", 1) && db.loadMessages(c)[1].message === "beginning" && db.loadMessages(c)[1].thinking === "hm")
        check("partial: complete, the same row", db.updateMessage(b, "all of it", "hm", 0) && db.loadMessages(c, b)[0].partial === 0 && db.loadMessages(c).length === 2)
        check("update of a message that is gone", !db.updateMessage(999999, "x", "", 0))
        db.updateMessage(b, "cut o", "", 1)
        var other = db.createConversation("q"), ob = db.saveMessage(other, "bot", "running", "", "", null, "", "", { partial: 1 })
        check("interrupted: marked for one chat", db.markInterrupted(c) === 1 && db.loadMessages(c)[1].partial === 2 && db.loadMessages(other)[0].partial === 1)
        db = dbC.createObject(root)
        check("interrupted: all at the next start", db.loadMessages(other)[0].partial === 2 && db.loadMessages(other)[0].message === "running")
        check("interrupted: a normal message from now on", db.messagesForTool(c).length === 2 && L.apiHistoryBefore(db.loadMessages(c).concat([{ role: "user", message: "?" }]), -1)[1].message === "cut o")
        // An answer taken back
        var p = db.createProposal("event", {}, c, ob)
        db.dropVariant(other, ob, 0)
        check("taken back: row and link gone, its card stays open", db.loadMessages(other).length === 0 && num("messages WHERE id = ?", [ob]) === 0 && db.getProposal(p).message_id === 0)
        var v = db.saveMessage(c, "bot", "v2", "", "", null, "", "", { position: 2 }), w = db.saveMessage(c, "bot", "v3", "", "", null, "", "", { position: 2, partial: 1 })
        db.dropVariant(c, w, b)
        check("taken back: the variant before it is shown again", db.loadMessages(c)[1].id === b && db.variantsOf(c, b).join() === b + "," + v)
    }

    // The time a long history costs; no limit is checked, the numbers are for the log
    function testSize() {
        raw.transaction(function(tx) {
            for (var c = 1; c <= 200; c++) {
                var id = parseInt(tx.executeSql("INSERT INTO conversations (name) VALUES ('big')").insertId, 10)
                for (var i = 0; i < 50; i++) tx.executeSql("INSERT INTO messages (conversation_id, role, message, timestamp) VALUES (?, ?, ?, ?)", [id, i % 2 ? "bot" : "user", "some text " + i, 5000 + i])
            }
        })
        var n = num("chat_messages"), t = Date.now()
        var db = dbC.createObject(root), t1 = Date.now()
        check("10000 messages in 200 chats converted", num("chat_messages") === n + 10000, (t1 - t) + " ms, " + (num("chat_messages") - n) + " links")
        t = Date.now(); dbC.createObject(root); t1 = Date.now()
        var list = db.loadConversations(), t2 = Date.now()
        check("list with them", list.filter(function(c) { return c.message_count === 50 }).length === 200, "next start " + (t1 - t) + " ms, list " + (t2 - t1) + " ms")
    }

    Component.onCompleted: {
        testMigration()
        var db = testChats()
        testPositions(db)
        testPartial(db)
        testSize()
        console.log("RESULT: " + fails + " failures")
        Qt.exit(fails === 0 ? 0 : 1)
    }
}
