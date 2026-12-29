// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Test stub of Nemo.Email EmailAccountListModel (methods used by MailDraftWriter.qml). Claude Generated
import QtQuick

QtObject {
    readonly property int numberOfAccounts: MailStore.accounts.length
    function accountId(i) { return MailStore.accounts[i].id }
    function displayName(i) { return MailStore.accounts[i].name }
    function emailAddress(i) { return MailStore.accounts[i].address }
}
