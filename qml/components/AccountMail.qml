// Copyright (C) 2025 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// One mail account for MailAccess.qml: its inbox and an account-wide search model, with the
// rows exposed as plain arrays. (The "combined inbox" of the mail app lists unread mails only,
// so every account's own inbox is used instead.) Claude Generated.

import QtQuick 2.0
import Nemo.Email 0.1
import "../js/DebugLogger.js" as DebugLogger

Item {
    id: root

    property int accountId: -1
    property string accountName: ""
    property string accountAddress: ""

    // The newest `limit` inbox messages (all, or only unread ones); [] while the inbox folder is
    // not attached (MailAccess then reports "inbox not found" for this account). The account-wide
    // search for "@" that stood in for a missing inbox was removed on Dec 23, 2026: the folderType
    // lookup found the inbox of every account on the device since Dec 20 (log "inbox index=0").
    // Claude Generated
    function inboxRows(limit, unreadOnly) {
        if (!inboxAttached) return []
        return _rows(inboxRepeater, limit, unreadOnly)
    }
    // Matches of the last search() over all folders of the account
    function searchRows(limit) { return _rows(searchRepeater, limit, false) }
    function search(text) {
        if (!searchAttached && accountId >= 0) {
            searcher.folderAccessor = agent.accountWideSearchAccessor(accountId)
            searchAttached = true
        }
        searcher.setSearch(text)
    }
    property bool searchAttached: false
    // For the log (MailAccess.accountList): how far this account's models have loaded
    function diagnostics() {
        return "folders=" + folderRows.count + " inbox=" + (inboxAttached ? "attached" : (inboxMissing ? "not found" : "not found yet"))
               + " inboxMessages=" + inbox.count + " searchMessages=" + searcher.count
    }
    // EmailFolder.InboxFolder (the enum is not reachable by name from here: that gave an
    // undefined value and left the inbox unattached)
    readonly property int inboxFolderType: 2

    function _rows(repeater, limit, unreadOnly) {
        var out = []
        for (var i = 0; i < repeater.count && i < rowCount && out.length < limit; i++) {
            var r = repeater.itemAt(1, i * rowHeight + 1)
            if (!r) continue
            if (unreadOnly && r.isRead) continue
            out.push({ id: r.mid, from: r.senderName, address: r.senderAddress, subject: r.subjectText,
                       date: r.when ? r.when.getTime() : 0,
                       preview: r.previewText ? String(r.previewText).substring(0, 200) : "",
                       read: r.isRead, account: root.accountId })
        }
        return out
    }

    EmailAgent { id: agent }

    FolderListModel {
        id: folders
        accountKey: root.accountId
        onCountChanged: root._attachInbox()
    }

    property bool inboxAttached: false
    // The folder list had about 3 s and no folder has the inbox type. Claude Generated
    property bool inboxMissing: attachTries >= 6 && !inboxAttached
    property int attachTries: 0
    onInboxMissingChanged: {
        if (inboxMissing)
            DebugLogger.logNormal("AccountMail", "account " + accountId + ": inbox NOT found (folders=" + folderRows.count
                                  + "; no folder with folderType " + inboxFolderType + "); mail_list reports it, no search fallback")
    }

    // The folder list loads asynchronously and countChanged is not reliable here, so this is
    // also retried by a timer until the inbox folder is found
    Timer {
        interval: 500
        repeat: true
        running: root.accountId >= 0 && !root.inboxAttached && root.attachTries < 20
        onTriggered: { root.attachTries++; root._attachInbox() }
    }

    onAccountIdChanged: _attachInbox()

    // standardFolderIndex() cannot be called from QML on this device ("Unknown method parameter
    // type: EmailFolder::FolderType"), so the inbox is found through the folderType role.
    function _inboxIndex() {
        for (var i = 0; i < folderRows.count && i < folderCount; i++) {
            var f = folderRows.itemAt(1, i * rowHeight + 1)
            if (f && f.ftype === inboxFolderType) return i
        }
        return -1
    }

    function _attachInbox() {
        if (accountId < 0 || inboxAttached) return
        var idx = _inboxIndex()
        DebugLogger.logInfo("AccountMail", "account " + accountId + ": folders=" + folderRows.count + " inbox index=" + idx)
        if (idx >= 0) {
            inbox.folderAccessor = folders.folderAccessor(idx)
            inboxAttached = true
        }
    }

    EmailMessageListModel {
        id: inbox
        limit: 30
    }

    EmailMessageListModel {
        id: searcher
        searchSubject: true
        searchFrom: true
        searchRecipients: true
        searchBody: false
        searchLimit: 30
    }

    // Rows are read through two small ListViews: they only instantiate the first `rowCount`
    // delegates, so a huge mailbox (or an unfiltered account-wide search) cannot freeze the UI
    // the way a Repeater over the whole model would.
    readonly property int rowHeight: 20
    readonly property int rowCount: 30
    readonly property int folderCount: 40

    ListView {
        id: folderRows
        model: folders
        width: 20
        height: root.rowHeight * root.folderCount
        interactive: false
        cacheBuffer: 0
        opacity: 0
        delegate: Item {
            width: 20
            height: root.rowHeight
            property int ftype: model.folderType
            property string fname: model.folderName
        }
    }

    ListView {
        id: inboxRepeater
        model: inbox
        width: 20
        height: root.rowHeight * root.rowCount
        interactive: false
        cacheBuffer: 0
        opacity: 0
        delegate: Item {
            width: 20
            height: root.rowHeight
            property int mid: model.messageId
            property string senderName: model.senderDisplayName
            property string senderAddress: model.senderEmailAddress
            property string subjectText: model.subject
            property var when: model.qDateTime
            property string previewText: model.preview
            property bool isRead: model.readStatus
        }
    }

    ListView {
        id: searchRepeater
        model: searcher
        width: 20
        height: root.rowHeight * root.rowCount
        interactive: false
        cacheBuffer: 0
        opacity: 0
        delegate: Item {
            width: 20
            height: root.rowHeight
            property int mid: model.messageId
            property string senderName: model.senderDisplayName
            property string senderAddress: model.senderEmailAddress
            property string subjectText: model.subject
            property var when: model.qDateTime
            property string previewText: model.preview
            property bool isRead: model.readStatus
        }
    }
}
