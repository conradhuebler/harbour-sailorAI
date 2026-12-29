// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Headless test of the real components/MailDraftWriter.qml against a STUB Nemo.Email module
// (tests/mail/imports): the draft goes only into the Drafts folder of the account its sender
// address selects; an account without a Drafts folder, an unknown account, a sender address that
// does not select the account and a store failure save nothing; a reply carries the original's id
// and responseType Reply; send() is never called. Then the whole path on the real
// SimpleDatabase.qml: a mail_draft proposal accepted through LLMApi.acceptProposalAny with this
// writer, a second tap writes nothing. That the real plugin behaves like the stub is NOT shown.
// Run: QML_IMPORT_PATH=tests/mail/imports qml6 -platform offscreen tests/mail/mail_draft_writer_test.qml
// Claude Generated
import QtQuick
import Nemo.Email 0.1
import "../../qml/components"
import "../../qml/js/LLMApi.js" as L

Item {
    id: root
    property int fails: 0
    function check(name, cond, info) {
        if (!cond) fails++
        console.log((cond ? "PASS " : "FAIL ") + name + (info !== undefined ? "  [" + info + "]" : ""))
    }

    MailDraftWriter { id: writer }
    Component { id: dbC; SimpleDatabase {} }

    function save(d) {
        var out = null
        writer.saveDraft(d, function(ok, msg) { out = { ok: ok, msg: msg } })
        return out
    }
    function base(extra) {
        var d = { accountId: 3, from: "me@work.example", to: ["anna@example.org"], cc: ["bob@example.org"], subject: "Hello", body: "Hi Anna", originalMessageId: 0 }
        for (var k in (extra || {})) d[k] = extra[k]
        return d
    }

    Component.onCompleted: {
        var accs = writer.accountList()
        check("accountList", accs.length === 2 && accs[0].id === 3 && accs[0].name === "Work" && accs[0].address === "me@work.example", JSON.stringify(accs))

        MailStore.reset()
        var r = save(base())
        var s = MailStore.saved
        check("new mail: saved once into the Drafts folder of the account", r.ok && s.length === 1 && s[0].accountId === 3 && s[0].folderId === 31, JSON.stringify(s))
        check("new mail: fields", s.length === 1 && s[0].from === "me@work.example" && s[0].to.join() === "anna@example.org" && s[0].cc.join() === "bob@example.org"
              && s[0].subject === "Hello" && s[0].body === "Hi Anna" && s[0].originalMessageId === 0 && s[0].responseType === 0)
        r = save(base({ originalMessageId: 77 }))
        s = MailStore.saved
        check("reply: original id and responseType Reply (1)", r.ok && s.length === 2 && s[1].originalMessageId === 77 && s[1].responseType === 1)

        MailStore.reset()
        r = save(base({ accountId: 5, from: "me@home.example" }))
        check("account without Drafts folder: refused, nothing saved (no local-storage draft)", !r.ok && r.msg.indexOf("no Drafts folder") >= 0 && MailStore.saved.length === 0, r.msg)
        r = save(base({ accountId: 9 }))
        check("unknown account: refused, nothing saved", !r.ok && r.msg.indexOf("no longer exists") >= 0 && MailStore.saved.length === 0, r.msg)
        r = save(base({ from: "someone@else.example" }))
        check("sender address that does not select the account: refused, nothing saved", !r.ok && r.msg.indexOf("does not select") >= 0 && MailStore.saved.length === 0, r.msg)
        r = save(base({ from: "me@home.example" }))
        check("address of another account: refused", !r.ok && MailStore.saved.length === 0, r.msg)
        MailStore.failStore = true
        r = save(base())
        check("store failure: refused", !r.ok && r.msg.indexOf("did not save") >= 0 && MailStore.saved.length === 0, r.msg)
        MailStore.failStore = false

        // whole path: proposal on the real database, accepted with this writer
        MailStore.reset()
        var db = dbC.createObject(root)
        var conv = parseInt(db.createConversation("Assistant day"), 10)
        var c = L.mailDraftCheck({ to: "anna@example.org", subject: "Re: Meeting", body: "Friday works." })
        var id = db.createProposal("mail_draft", L.mailDraftPayload({ id: 3, name: "Work", address: "me@work.example" }, c.draft,
                                                                     { id: 41, from: "Anna", subject: "Meeting", date: 0 }, ""), conv, 0)
        var mailer = { enabled: true, accounts: writer.accountList, saveDraft: writer.saveDraft }
        var out = null
        L.acceptProposalAny(db, {}, id, function(ok, text, status) { out = { ok: ok, text: text } }, {}, mailer)
        check("accept through the app path: saved, accepted", out && out.ok && db.getProposal(id).status === "accepted" && db.getProposal(id).result === "Work"
              && MailStore.saved.length === 1 && MailStore.saved[0].originalMessageId === 41, JSON.stringify(out))
        L.acceptProposalAny(db, {}, id, function(ok, text, status) { out = { ok: ok, text: text } }, {}, mailer)
        check("second tap: nothing saved", !out.ok && MailStore.saved.length === 1)
        var id2 = db.createProposal("mail_draft", L.mailDraftPayload({ id: 5, name: "Home", address: "me@home.example" }, c.draft, null, ""), conv, 0)
        L.acceptProposalAny(db, {}, id2, function(ok, text, status) { out = { ok: ok, text: text } }, {}, mailer)
        check("account without Drafts: card failed with the reason, nothing saved", !out.ok && db.getProposal(id2).status === "failed"
              && db.getProposal(id2).result.indexOf("no Drafts folder") >= 0 && MailStore.saved.length === 1, db.getProposal(id2).result)

        check("send() never called", MailStore.sendCalls === 0)
        console.log("RESULT: " + fails + " failures")
        Qt.exit(fails === 0 ? 0 : 1)
    }
}
