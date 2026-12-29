// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Test stub of Nemo.Email EmailMessage for a draft: setting `from` selects the account whose
// address matches exactly (else accountId stays 0), saveDraft() stores at once into the account's
// Drafts folder, or into local storage when it has none (as the plugin does, with a warning).
// send() only counts. Claude Generated
import QtQuick

QtObject {
    property string from: ""
    property int accountId: 0      // read-only in the real plugin; set here by `from`
    property var to: []
    property var cc: []
    property string subject: ""
    property string body: ""
    property int originalMessageId: 0
    property int responseType: 0
    property int messageId: 0
    property int folderId: 0

    onFromChanged: { var a = MailStore.accountByAddress(from); if (a) accountId = a.id }

    // Like the real plugin (nemo-qml-plugin-email, emailmessage.cpp): saveDraft() leaves the `messageId`
    // property at 0 (the id is only in the internal message) and emits messageIdChanged / folderIdChanged
    // (from emitSignals()) only after the store accepted the message; on a store failure nothing is emitted.
    function saveDraft() {
        if (MailStore.failStore) return
        var a = MailStore.account(accountId)
        var newId = MailStore.nextId++
        messageId = newId; messageId = 0   // the signal fires, the value stays 0 (as in the plugin)
        folderId = a && a.drafts > 0 ? a.drafts : MailStore.localStorageFolder
        MailStore.saved = MailStore.saved.concat([{ messageId: newId, accountId: accountId, folderId: folderId, from: from,
                                                    to: to, cc: cc, subject: subject, body: body,
                                                    originalMessageId: originalMessageId, responseType: responseType }])
    }
    function send() { MailStore.sendCalls++ }
}
