// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Writes a mail draft into the Drafts folder of a mail account through Nemo.Email (the "Save draft"
// button of a mail draft card, docs/ASSISTANT.md "Mail drafts"). NEVER sends: EmailMessage.send()
// is not called anywhere in the app. One instance in harbour-sailorAI.qml (loaded only while mail
// access is on); js/Proposals.js acceptMailDraftProposal calls saveDraft() after its checks.
//
// What the API does (read on the phone, Dec 23, 2026: /usr/lib64/qt5/qml/Nemo/Email/plugins.qmltypes;
// behaviour from the public source of nemo-qml-plugin-email, src/emailmessage.cpp, Apache 2.0):
//   - EmailMessage.accountId is read-only; setting `from` to an address of an enabled account sets the
//     account (exact match of the address; no match: warning, account stays unset);
//   - saveDraft() stores synchronously (QMailStore add/update), into the account's Drafts folder, or,
//     when the account has none, into local storage (only a warning). So this writer refuses an account
//     without a Drafts folder (EmailAgent.draftsFolderId) and a `from` that did not select the account,
//     and checks messageId/folderId afterwards. Then the plugin exports the change to the server
//     (EmailAgent.exportUpdates), so an IMAP Drafts folder gets it at the next sync;
//   - a reply: originalMessageId = the mail's id and responseType = Reply (1) make buildMessage() call
//     setReplyReferences(original) (In-Reply-To / References headers). Not verified on the device.
// Claude Generated.

import QtQuick 2.0
import Nemo.Email 0.1
import "../js/DebugLogger.js" as DebugLogger

Item {
    id: root

    // [{ id, name, address }] of the mail accounts
    function accountList() {
        var out = []
        for (var i = 0; i < accounts.numberOfAccounts; i++)
            out.push({ id: accounts.accountId(i), name: accounts.displayName(i), address: accounts.emailAddress(i) })
        return out
    }

    // draft = { accountId, from, to[], cc[], subject, body, originalMessageId (0 = a new mail) };
    // callback(ok, message). Synchronous (the mail store writes at once), callback called once.
    function saveDraft(draft, callback) {
        var r
        try {
            r = _save(draft || {})
        } catch (e) {
            r = { ok: false, message: "The mail store call failed: " + e }
        }
        DebugLogger.logInfo("MailDraft", "saveDraft account=" + (draft ? draft.accountId : "?") + ": "
                            + (r.ok ? "saved" : "not saved: " + r.message))
        callback(r.ok, r.message)
    }

    function _save(d) {
        var accId = parseInt(d.accountId, 10)
        if (!(accId > 0) || !agent.isAccountValid(accId))
            return { ok: false, message: "The mail account no longer exists on this phone." }
        var drafts = agent.draftsFolderId(accId)
        if (!(drafts > 0))
            return { ok: false, message: "The mail account has no Drafts folder (yet). Open the account once in the Mail app and try again, or use Open in Mail." }
        var msg = messageComponent.createObject(root)
        if (!msg) return { ok: false, message: "The mail store is not available." }
        try {
            msg.from = String(d.from || "")
            // the account is selected by the sender address: another account with the same address,
            // or none, must not get the draft
            if (msg.accountId !== accId)
                return { ok: false, message: "The sender address " + d.from + " does not select this mail account." }
            msg.to = d.to || []
            msg.cc = d.cc || []
            msg.subject = String(d.subject || "")
            msg.body = String(d.body || "")
            var orig = parseInt(d.originalMessageId, 10)
            if (orig > 0) {
                msg.originalMessageId = orig
                msg.responseType = 1   // EmailMessage.Reply: In-Reply-To / References from the original
            }
            // The plugin's saveDraft() does NOT update the `messageId` property (it keeps the value 0:
            // m_id is only set by setMessageId(); the new id lives in the internal QMailMessage), so
            // `messageId > 0` can not tell a stored draft from a failed one (this made every save look
            // failed on Dec 29, 2026 although the draft was stored). saveDraft() calls emitSignals() only
            // after the store accepted the message, so a change signal means "stored". Claude Generated
            var stored = false
            msg.messageIdChanged.connect(function() { stored = true })
            msg.folderIdChanged.connect(function() { stored = true })
            msg.saveDraft()
            if (!stored)
                return { ok: false, message: "The mail store did not save the draft." }
            if (msg.folderId !== drafts)
                DebugLogger.logNormal("MailDraft", "draft stored in folder " + msg.folderId
                                      + ", expected Drafts " + drafts)
            return { ok: true, message: "" }
        } finally {
            msg.destroy()
        }
    }

    EmailAgent { id: agent }
    EmailAccountListModel { id: accounts }
    Component { id: messageComponent; EmailMessage {} }
}
