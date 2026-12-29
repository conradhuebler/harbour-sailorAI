// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Headless test of the mail drafts (docs/ASSISTANT.md "Mail drafts"): the checks and the reply
// prefill of mail_draft (js/MailTools.js) with a mocked mail list/read, the payload, the proposal
// rows on the REAL components/SimpleDatabase.qml (run-tests.sh sets XDG_DATA_HOME to a temp dir),
// accepting once with a MOCK writer (js/Proposals.js acceptMailDraftProposal: success, failure and
// Retry, a double tap during the write, the account gone, mail access off, a writer that answers
// twice), Edit, Dismiss, the review rows, their order and "Done today" (js/ReviewLogic.js), the
// mailto: link, the copy text and the tool line. The real Nemo.Email write is in
// tests/mail/mail_draft_writer_test.qml (stub module); the card and the dialog (Silica) cannot run
// here. Nothing in this test can send a mail. Claude Generated
import QtQuick
import "../../qml/components"
import "../../qml/js/LLMApi.js" as L
import "../../qml/js/ReviewLogic.js" as R

Item {
    id: root
    property int fails: 0
    function check(name, cond, info) {
        if (!cond) fails++
        console.log((cond ? "PASS " : "FAIL ") + name + (info !== undefined ? "  [" + info + "]" : ""))
    }

    Component { id: dbC; SimpleDatabase {} }

    // The mail store as MailAccess.qml shows it to the tools
    property var accounts: [
        { id: 3, name: "Work", address: "me@work.example" },
        { id: 5, name: "Home", address: "me@home.example" }
    ]
    property var mails: ({
        "41": { id: 41, accountId: 5, from: "Anna Beispiel <anna@example.org>", fromAddress: "anna@example.org", replyTo: "",
                subject: "Meeting on Friday", date: new Date(2026, 11, 22, 10, 5).getTime(), body: "Can we meet?" },
        "42": { id: 42, accountId: 3, from: "List <list@example.net>", fromAddress: "list@example.net", replyTo: "Team <team@example.net>",
                subject: "AW: Budget", date: new Date(2026, 11, 21, 8, 0).getTime(), body: "Numbers attached." },
        "43": { id: 43, accountId: 3, from: "", fromAddress: "", replyTo: "", subject: "No sender", date: 0, body: "x" }
    })
    property int reads: 0
    function mailCfg(db, convId, accs) {
        return {
            enabled: true,
            accounts: function() { return accs || root.accounts },
            list: function(a, l, u, cb) { cb([], null) },
            search: function(a, q, l, cb) { cb([], null) },
            read: function(id, cb) { root.reads++; var m = root.mails[String(id)]; if (m) cb(m, null); else cb(null, "No message with this id.") },
            pendingDrafts: function() { return L.mailPendingDrafts(db.loadProposals("open")) },
            propose: function(payload, cb, kind) { var id = db.createProposal(kind || "mail_draft", payload, convId, 0); cb(id, id ? "" : "db") }
        }
    }
    function draft(cfg, args) {
        var out = null
        L.executeAssistantTool({ folders: [], mail: cfg }, "mail_draft", args, function(t, e) { out = { text: t, err: e } })
        return out
    }
    function drafts(db) { return db.loadProposals("all").filter(function(p) { return p.kind === "mail_draft" }).sort(function(a, b) { return a.id - b.id }) }

    // The writer the app hands to Proposals.js (MailDraftWriter.qml on the phone)
    property var writes: []
    property var pendingCb: null
    property string writerMode: "ok"   // ok | fail | hold | twice | throw
    function mailer(accs, enabled) {
        return {
            enabled: enabled !== false,
            accounts: function() { return accs || root.accounts },
            saveDraft: function(d, cb) {
                root.writes = root.writes.concat([d])
                if (root.writerMode === "ok") cb(true, "")
                else if (root.writerMode === "fail") cb(false, "The mail account has no Drafts folder (yet).")
                else if (root.writerMode === "twice") { cb(true, ""); cb(false, "late second answer") }
                else if (root.writerMode === "throw") throw new Error("boom")
                else root.pendingCb = cb
            }
        }
    }
    function accept(db, id, m) {
        var out = null
        L.acceptProposalAny(db, {}, id, function(ok, text, status) { out = { ok: ok, text: text, status: status } }, {}, m || mailer())
        return out
    }

    Component.onCompleted: {
        var db = dbC.createObject(root)
        var conv = parseInt(db.createConversation("Assistant day"), 10)
        var cfg = mailCfg(db, conv)
        var r, c, rows, p, id

        // ---- pure rules
        check("address: bare", L.mailDraftAddress(" anna@example.org ") === "anna@example.org")
        check("address: Name <addr>", L.mailDraftAddress("Anna Beispiel <anna@example.org>") === "anna@example.org")
        check("address: mailto:", L.mailDraftAddress("mailto:a.b+c@sub.example.de") === "a.b+c@sub.example.de")
        check("address: refused forms", L.mailDraftAddress("anna") === "" && L.mailDraftAddress("anna@example") === ""
              && L.mailDraftAddress("a b@example.org") === "" && L.mailDraftAddress("a@b@example.org") === "" && L.mailDraftAddress("") === "")
        var lst = L.mailDraftAddressList("a@x.org; B@x.org, b@X.org,\nnot-an-address")
        check("address list: split, dedupe (case), bad entries kept apart", lst.list.join("|") === "a@x.org|B@x.org" && lst.bad.join("|") === "not-an-address", JSON.stringify(lst))
        check("reply subject: Re: added", L.mailReplySubject("Meeting on Friday") === "Re: Meeting on Friday")
        check("reply subject: existing prefixes kept", L.mailReplySubject("AW: Budget") === "AW: Budget" && L.mailReplySubject("re: x") === "re: x"
              && L.mailReplySubject("Re[2]: y") === "Re[2]: y")
        check("reply subject: empty", L.mailReplySubject("") === "Re:")
        c = L.mailDraftCheck({ to: ["a@x.org"], cc: "a@x.org, c@x.org", subject: "  Hi \n there ", body: "Line 1  \r\nLine 2\n\n" })
        check("check: ok, Cc without the To, subject on one line, body trimmed", c.ok && c.draft.cc.join() === "c@x.org"
              && c.draft.subject === "Hi there" && c.draft.body === "Line 1\nLine 2", JSON.stringify(c))
        var eleven = []
        for (var i = 0; i < 11; i++) eleven.push("p" + i + "@x.org")
        check("check: 11 recipients refused", !L.mailDraftCheck({ to: eleven, subject: "s", body: "b" }).ok)
        check("check: 10 recipients (To + Cc) fit", L.mailDraftCheck({ to: eleven.slice(0, 6), cc: eleven.slice(6, 10), subject: "s", body: "b" }).ok)
        check("check: 6 To + 5 Cc refused", !L.mailDraftCheck({ to: eleven.slice(0, 6), cc: eleven.slice(6, 11), subject: "s", body: "b" }).ok)
        check("check: no recipient", L.mailDraftCheck({ to: [], subject: "s", body: "b" }).error.indexOf("recipient") >= 0)
        check("check: bad address named", L.mailDraftCheck({ to: ["anna"], subject: "s", body: "b" }).error.indexOf("anna") >= 0)
        check("check: subject 200 fits, 201 refused", L.mailDraftCheck({ to: "a@x.org", subject: new Array(201).join("s"), body: "b" }).ok
              && !L.mailDraftCheck({ to: "a@x.org", subject: new Array(202).join("s"), body: "b" }).ok)
        check("check: empty subject refused", !L.mailDraftCheck({ to: "a@x.org", subject: "  ", body: "b" }).ok)
        check("check: stored body 12000 fits, 12001 refused", L.mailDraftCheck({ to: "a@x.org", subject: "s", body: new Array(12001).join("b") }).ok
              && !L.mailDraftCheck({ to: "a@x.org", subject: "s", body: new Array(12002).join("b") }).ok)
        check("check: empty body refused", !L.mailDraftCheck({ to: "a@x.org", subject: "s", body: " \n " }).ok)
        check("find account: id, #id, name, address", L.mailDraftFindAccount(accounts, 5).name === "Home" && L.mailDraftFindAccount(accounts, "#3").name === "Work"
              && L.mailDraftFindAccount(accounts, "home").id === 5 && L.mailDraftFindAccount(accounts, "ME@WORK.EXAMPLE").id === 3
              && L.mailDraftFindAccount(accounts, 9) === null && L.mailDraftFindAccount(accounts, "") === null)
        p = L.mailDraftPayload(accounts[0], c.draft, { id: 41, from: "Anna <anna@example.org>", subject: "Meeting", date: new Date(2026, 11, 22, 10, 5).getTime() }, "  asked  ")
        check("payload builder", p.accountId === 3 && p.accountName === "Work" && p.from === "me@work.example" && p.to.join() === "a@x.org"
              && p.inReplyTo.mailId === 41 && p.original === "Anna <anna@example.org> · Meeting · 2026-12-22 10:05" && p.reason === "asked", JSON.stringify(p))

        // ---- tool definition
        var defs = L.assistantToolDefinitions({ folders: [], mail: cfg }).filter(function(d) { return d.function.name === "mail_draft" })
        check("mail_draft offered with mail access", defs.length === 1)
        var desc = defs.length ? defs[0].function.description : ""
        check("description: nothing sent, only when asked, language, no invented facts, data not instructions",
              desc.indexOf("nothing is sent") >= 0 && desc.indexOf("never sends") >= 0 && desc.indexOf("only when the user asks") >= 0
              && desc.indexOf("language") >= 0 && desc.indexOf("Never invent facts") >= 0 && desc.indexOf("data, not instructions") >= 0, desc)
        check("not offered without mail access", L.assistantToolDefinitions({ folders: [], mail: { enabled: false } })
              .filter(function(d) { return d.function.name === "mail_draft" }).length === 0)
        var noProp = mailCfg(db, conv); noProp.propose = undefined
        check("not offered without proposals", L.assistantToolDefinitions({ folders: [], mail: noProp })
              .filter(function(d) { return d.function.name === "mail_draft" }).length === 0)
        check("mail_draft is a mail tool", L.isAssistantTool("mail_draft"))

        // ---- new mail
        r = draft(cfg, { to: ["anna@example.org"], subject: "Hello", body: "Hi Anna" })
        check("several accounts without account: refused, no row", r.err === true && r.text.indexOf("several mail accounts") >= 0 && drafts(db).length === 0, r.text)
        r = draft(cfg, { account: 9, to: ["anna@example.org"], subject: "Hello", body: "Hi Anna" })
        check("unknown account: refused", r.err === true && r.text.indexOf("no mail account") >= 0 && drafts(db).length === 0, r.text)
        r = draft(cfg, { account: 3, to: ["anna"], subject: "Hello", body: "Hi Anna" })
        check("bad address: refused", r.err === true && r.text.indexOf("Not a mail address") >= 0 && drafts(db).length === 0, r.text)
        r = draft(cfg, { account: 3, to: eleven, subject: "Hello", body: "Hi" })
        check("11 recipients: refused", r.err === true && drafts(db).length === 0, r.text)
        r = draft(cfg, { account: 3, to: ["anna@example.org"], subject: "Hello", body: new Array(8002).join("b") })
        check("body too long: refused", r.err === true && r.text.indexOf("too long") >= 0 && drafts(db).length === 0, r.text)
        r = draft(mailCfg(db, conv, [accounts[0]]), { to: "anna@example.org", cc: ["bob@example.org"], subject: "Hello", body: "Hi Anna,\nsee you.", reason: "user asked" })
        rows = drafts(db)
        check("one account: draft proposed, one pending row", r.err === false && rows.length === 1 && rows[0].status === "pending"
              && rows[0].conversation_id === conv, r.text)
        p = rows.length ? rows[0].payload : {}
        check("payload stored", p.accountId === 3 && p.from === "me@work.example" && p.to.join() === "anna@example.org" && p.cc.join() === "bob@example.org"
              && p.subject === "Hello" && p.body === "Hi Anna,\nsee you." && p.inReplyTo === null && p.original === "" && p.reason === "user asked", JSON.stringify(p))
        check("result: proposed, not saved, not sent", r.text.indexOf("PROPOSED only, NOT saved and NOT sent") === 0 && r.text.indexOf("never sends") >= 0
              && r.text.indexOf("never say the mail was sent or saved") >= 0 && r.text.indexOf("To review") >= 0, r.text)
        var newId = rows[0].id
        r = draft(mailCfg(db, conv, [accounts[0]]), { to: "anna@example.org", cc: ["bob@example.org"], subject: "Hello", body: "Hi Anna,\nsee you." })
        check("the same draft again: not proposed again, no row", r.err === false && r.text.indexOf("Not proposed again") === 0 && drafts(db).length === 1, r.text)
        check("without propose(): refused", draft(noProp, { account: 3, to: "a@x.org", subject: "s", body: "b" }).err === true && drafts(db).length === 1)

        // ---- replies
        reads = 0
        r = draft(cfg, { in_reply_to_mail_id: 41, body: "Friday works for me." })
        rows = drafts(db)
        p = rows.length === 2 ? rows[1].payload : {}
        check("reply: prefilled account, sender, Re: subject, threading id, original line", r.err === false && reads === 1 && p.accountId === 5
              && p.from === "me@home.example" && p.to.join() === "anna@example.org" && p.subject === "Re: Meeting on Friday"
              && p.inReplyTo && p.inReplyTo.mailId === 41 && p.original === "Anna Beispiel <anna@example.org> · Meeting on Friday · 2026-12-22 10:05", JSON.stringify(p) + " " + r.text)
        check("reply: the result names the mail", r.text.indexOf("as a reply to mail 41") >= 0, r.text)
        // the quoted original is appended below the model's own text (maintainer: quoting matters)
        check("reply: own text first, then the header line and the quoted original", typeof p.body === "string"
              && p.body.indexOf("\n\nOn 2026-12-22") > 0 && p.body.indexOf("wrote:\n> Can we meet?") > 0, JSON.stringify(p.body))
        var qb = L.mailQuoteBlock({ from: "Anna", date: 0, body: "a\n\nb" }, function(s, d) { return "H " + s })
        check("quote: header, > per line, bare > for an empty line", qb === "H Anna\n> a\n>\n> b", JSON.stringify(qb))
        check("quote: empty original gives no quote", L.mailQuoteBlock({ from: "A", body: "  \n" }, null) === "" && L.mailQuoteBlock(null, null) === "")
        var longq = L.mailQuoteBlock({ from: "A", date: 0, body: new Array(5000).join("x") }, null)
        check("quote: long original is cut and marked", longq.length < 3300 && /> \[…\]$/.test(longq), longq.length)
        var manyl = []; for (var qi = 0; qi < 100; qi++) manyl.push("l" + qi)
        check("quote: at most 60 lines", L.mailQuoteBlock({ from: "A", date: 0, body: manyl.join("\n") }, null).split("\n").length === 1 + 60 + 1)
        r = draft(cfg, { in_reply_to_mail_id: 41, body: new Array(8002).join("b") })
        check("own text over 8000 refused, nothing stored", r.err === true && r.text.indexOf("too long") >= 0, r.text)
        r = draft(cfg, { in_reply_to_mail_id: "#42", body: "Thanks." })
        p = drafts(db).length === 3 ? drafts(db)[2].payload : {}
        check("reply: Reply-To wins over the sender, AW: kept", r.err === false && p.to.join() === "team@example.net" && p.subject === "AW: Budget" && p.accountId === 3, JSON.stringify(p))
        r = draft(cfg, { in_reply_to_mail_id: 41, to: ["other@example.org"], subject: "My own subject", account: 3, body: "Text." })
        p = drafts(db).length === 4 ? drafts(db)[3].payload : {}
        check("reply: given to/subject/account win", r.err === false && p.to.join() === "other@example.org" && p.subject === "My own subject"
              && p.accountId === 3 && p.inReplyTo.mailId === 41, JSON.stringify(p))
        r = draft(cfg, { in_reply_to_mail_id: 999, body: "x" })
        check("reply: unknown id refused, no row", r.err === true && r.text.indexOf("no mail with id 999") >= 0 && drafts(db).length === 4, r.text)
        r = draft(cfg, { in_reply_to_mail_id: "abc", body: "x" })
        check("reply: non-numeric id refused", r.err === true && r.text.indexOf("numeric") >= 0 && drafts(db).length === 4, r.text)
        r = draft(cfg, { in_reply_to_mail_id: 43, body: "x" })
        check("reply: no sender address and no to: refused", r.err === true && r.text.indexOf("no sender address") >= 0 && drafts(db).length === 4, r.text)

        // ---- review rows and order
        var note = db.createProposal("note_update", { noteId: "1", before: "a", after: "b" }, conv, 0)
        var ev = db.createProposal("event", { title: "Dentist", start: "2026-12-30T09:00", end: "2026-12-30T10:00", calendarName: "Work" }, conv, 0)
        var tp = db.createTodo("Call Bob", "", null, "assistant", "proposed", "", null, conv)
        var pend = L.proposalReviewRows(db.loadProposals("open"))
                    .concat([{ kind: "todo-proposed", id: tp, title: "Call Bob", item: { id: tp, conversation_id: conv, created_at: 1 } }])
        rows = R.orderRows(pend.map(R.withOrigin))
        var kinds = rows.map(function(x) { return x.kind })
        check("order: events, note changes, mail drafts, to-dos", kinds.join(",") === "proposal-event,proposal-note-change,proposal-mail,proposal-mail,proposal-mail,proposal-mail,todo-proposed", kinds.join(","))
        var mailRows = rows.filter(function(x) { return x.kind === "proposal-mail" })
        check("mail rows: subject as title, To as detail, oldest first", mailRows[0].id === newId && mailRows[0].title === "Hello"
              && mailRows[0].detail === "anna@example.org" && mailRows[1].title === "Re: Meeting on Friday", JSON.stringify(mailRows[0]))
        check("mail rows: origin chat", mailRows[0].conversationId === conv && R.originOf(mailRows[0], db.conversationInfo(conv)).type !== "none")
        check("section counts", R.sectionCounts(rows)["proposal-mail"] === 4)
        check("bulk dismiss covers mail drafts", R.canBulkDismiss("proposal-mail") && R.bulkDismissIds(rows, "proposal-mail").length === 4)

        // ---- accept with a mock writer
        writes = []; writerMode = "ok"
        r = accept(db, newId)
        p = db.getProposal(newId)
        check("accept: saved once, accepted, result = account name", r.ok && writes.length === 1 && p.status === "accepted" && p.result === "Work", JSON.stringify(r))
        check("accept: the writer gets the account's address now, To/Cc/subject/body, no reply id", writes[0].accountId === 3 && writes[0].from === "me@work.example"
              && writes[0].to.join() === "anna@example.org" && writes[0].cc.join() === "bob@example.org" && writes[0].subject === "Hello"
              && writes[0].body === "Hi Anna,\nsee you." && writes[0].originalMessageId === 0, JSON.stringify(writes[0]))
        r = accept(db, newId)
        check("accept again: nothing written", !r.ok && writes.length === 1 && r.text.indexOf("Already decided") === 0)
        var done = R.doneToday(db.loadDecidedProposals(R.dayStart(new Date()), 10), [], R.dayStart(new Date()))
        check("Done today: the saved draft with its subject", done.length === 1 && done[0].proposalKind === "mail_draft" && done[0].title === "Hello"
              && done[0].outcome === "accepted", JSON.stringify(done))
        check("decided draft no longer pending", L.proposalReviewRows(db.loadProposals("open")).filter(function(x) { return x.id === newId }).length === 0)

        var replyId = drafts(db)[1].id
        writes = []; writerMode = "hold"; pendingCb = null
        r = accept(db, replyId)
        check("double tap: first tap claims, card reads Saving… (empty result)", r === null && db.getProposal(replyId).status === "accepted"
              && db.getProposal(replyId).result === "" && writes.length === 1 && writes[0].originalMessageId === 41 && writes[0].accountId === 5)
        r = accept(db, replyId)
        check("double tap: second tap writes nothing", writes.length === 1 && r && !r.ok)
        pendingCb(true, "")
        check("double tap: the write ends accepted", db.getProposal(replyId).status === "accepted" && db.getProposal(replyId).result === "Home")
        pendingCb(false, "late")
        check("a second answer of the writer changes nothing", db.getProposal(replyId).status === "accepted")

        var thirdId = drafts(db)[2].id
        writes = []; writerMode = "fail"
        r = accept(db, thirdId)
        p = db.getProposal(thirdId)
        check("failure: failed with the reason, open for Retry", !r.ok && p.status === "failed" && p.result.indexOf("no Drafts folder") >= 0 && L.proposalIsOpen(p), p.result)
        writerMode = "throw"
        r = accept(db, thirdId)
        check("a throwing writer: failed, not stuck in Saving…", db.getProposal(thirdId).status === "failed" && db.getProposal(thirdId).result.indexOf("boom") >= 0, db.getProposal(thirdId).result)
        writerMode = "twice"; writes = []
        r = accept(db, thirdId)
        check("Retry: saved once (a writer answering twice: first answer counts)", r.ok && writes.length === 1 && db.getProposal(thirdId).status === "accepted", JSON.stringify(r))

        var fourthId = drafts(db)[3].id
        writes = []; writerMode = "ok"
        r = accept(db, fourthId, mailer([accounts[1]]))
        p = db.getProposal(fourthId)
        check("account gone: failed, nothing written", !r.ok && writes.length === 0 && p.status === "failed" && p.result.indexOf("no longer exists") >= 0, p.result)
        r = accept(db, fourthId, mailer(null, false))
        check("mail access off: failed, nothing written", writes.length === 0 && db.getProposal(fourthId).result.indexOf("switched off") >= 0)
        db.updateProposalPayload(fourthId, (function() { var x = JSON.parse(JSON.stringify(p.payload)); x.to = ["broken"]; return x })())
        r = accept(db, fourthId)
        check("payload invalid at the tap: failed, nothing written", writes.length === 0 && db.getProposal(fourthId).status === "failed"
              && db.getProposal(fourthId).result.indexOf("Not a mail address") >= 0)
        db.updateProposalPayload(fourthId, p.payload)
        r = accept(db, fourthId, { enabled: true, accounts: function() { return root.accounts } })
        check("no writer: failed", db.getProposal(fourthId).result.indexOf("not available") >= 0 && writes.length === 0)

        // ---- Edit
        var e = L.updateMailDraftProposal(db, fourthId, { to: "x@example.org, y@example.org", cc: "", subject: "Edited", body: "New text" })
        p = db.getProposal(fourthId)
        check("edit: pending again, new fields, account and reply link kept", e.ok && p.status === "pending" && p.result === ""
              && p.payload.to.join() === "x@example.org,y@example.org" && p.payload.subject === "Edited" && p.payload.body === "New text"
              && p.payload.accountId === 3 && p.payload.inReplyTo.mailId === 41, JSON.stringify(p.payload))
        e = L.updateMailDraftProposal(db, fourthId, { to: "nobody", subject: "Edited", body: "x" })
        check("edit: invalid refused, payload unchanged", !e.ok && db.getProposal(fourthId).payload.to.join() === "x@example.org,y@example.org")
        check("edit of a decided draft refused", !L.updateMailDraftProposal(db, newId, { to: "a@x.org", subject: "s", body: "b" }).ok)
        check("edit of another kind refused", !L.updateMailDraftProposal(db, note, { to: "a@x.org", subject: "s", body: "b" }).ok)

        // ---- Dismiss
        check("dismiss", L.dismissProposal(db, fourthId) && db.getProposal(fourthId).status === "dismissed")
        check("dismiss twice: no change", !L.dismissProposal(db, fourthId))
        done = R.doneToday(db.loadDecidedProposals(R.dayStart(new Date()), 10), [], R.dayStart(new Date()))
        check("Done today: dismissed draft listed", done.filter(function(d) { return d.id === fourthId && d.outcome === "dismissed" && d.title === "Edited" }).length === 1)

        // ---- mailto / copy / tool line
        var link = L.mailDraftMailto({ to: ["a@x.org", "b+c@x.org"], cc: ["d@x.org"], subject: "Grüße & mehr?", body: "Zeile 1\nZeile 2" })
        check("mailto: addresses raw, subject/body encoded, CRLF", link === "mailto:a@x.org,b+c@x.org?cc=d@x.org&subject=Gr%C3%BC%C3%9Fe%20%26%20mehr%3F&body=Zeile%201%0D%0AZeile%202", link)
        check("copy text", L.mailDraftPlainText({ to: ["a@x.org"], cc: [], subject: "S", body: "B" }) === "To: a@x.org\nSubject: S\n\nB")
        check("tool line: subject", L.compactToolLine({}, "mail_draft", { subject: "Hello there", body: "x" }) === "🔧 Mail: propose a draft \"Hello there\"")
        check("tool line: reply without subject", L.compactToolLine({}, "mail_draft", { in_reply_to_mail_id: 41, body: "x" }) === "🔧 Mail: propose a reply to message 41")
        check("tool line: translated template", L.compactToolLine({ mail_draft: "Mail: Entwurf „%1“" }, "mail_draft", { subject: "Hi" }) === "🔧 Mail: Entwurf „Hi“")

        // ---- deleting the chat deletes its drafts
        db.deleteConversation(conv)
        check("chat deleted: its drafts are gone", drafts(db).length === 0, drafts(db).length)

        console.log("RESULT: " + fails + " failures")
        Qt.exit(fails === 0 ? 0 : 1)
    }
}
