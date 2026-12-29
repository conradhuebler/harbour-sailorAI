// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Test stub (desktop only) of the state behind Nemo.Email: the accounts and what was stored.
// The names of EmailMessage / EmailAgent / EmailAccountListModel follow the phone's
// plugins.qmltypes (read Dec 23, 2026); the behaviour follows the public source of
// nemo-qml-plugin-email (setFrom selects the account by its address; saveDraft stores at once,
// into the Drafts folder or local storage). It is NOT the real plugin. Claude Generated
pragma Singleton
import QtQuick

QtObject {
    // { id, name, address, drafts (folder id, 0 = none) }
    property var accounts: [
        { id: 3, name: "Work", address: "me@work.example", drafts: 31 },
        { id: 5, name: "Home", address: "me@home.example", drafts: 0 }
    ]
    property var saved: []        // { messageId, accountId, folderId, from, to, cc, subject, body, originalMessageId, responseType }
    property int sendCalls: 0     // EmailMessage.send(): must stay 0
    property bool failStore: false // saveDraft() stores nothing (QMailStore add fails)
    property int nextId: 1000
    readonly property int localStorageFolder: 1

    function account(id) {
        for (var i = 0; i < accounts.length; i++) if (accounts[i].id === id) return accounts[i]
        return null
    }
    function accountByAddress(address) {
        for (var i = 0; i < accounts.length; i++) if (accounts[i].address === address) return accounts[i]
        return null
    }
    function reset() { saved = []; sendCalls = 0; failStore = false }
}
