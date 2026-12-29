// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Test stub of Nemo.Email EmailAgent (only what MailDraftWriter.qml uses). Claude Generated
import QtQuick

QtObject {
    function isAccountValid(accountId) { return MailStore.account(accountId) !== null }
    function draftsFolderId(accountId) { var a = MailStore.account(accountId); return a ? a.drafts : 0 }
}
