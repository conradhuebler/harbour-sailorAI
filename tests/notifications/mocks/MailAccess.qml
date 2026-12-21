// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Claude Generated
// Mock of components/MailAccess.qml for notifications_test.qml (reads MockMail.js).
import QtQuick
import "../js/MockMail.js" as MockMail
Item {
    function accountList() { var out = []; for (var k in MockMail.rows) out.push({ id: Number(k), name: "acc" + k, address: "a@b" }); return out }
    function list(accountId, limit, unreadOnly, cb) { var r = (MockMail.rows[accountId] || []).slice(0, limit); Qt.callLater(function() { cb(r, null) }) }
}
